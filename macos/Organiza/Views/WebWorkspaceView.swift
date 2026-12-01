import SwiftUI
import WebKit
import AppKit

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

struct WebDownloadToast: Identifiable, Equatable {
    let id = UUID()
    let filename: String
    let destinationURL: URL
    var isCompleted: Bool
    var errorMessage: String?
}

final class OrganizaWKWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        if let window, window.isKeyWindow {
            let responderView = window.firstResponder as? NSView
            if responderView !== self && responderView?.isDescendant(of: self) != true {
                window.makeFirstResponder(self)
            }
        }
        super.mouseDown(with: event)
    }
}

@MainActor
final class IsolatedWebController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    let tab: SidebarTab
    let webView: WKWebView
    let dataStore: WKWebsiteDataStore

    @Published var isLoading = false
    @Published var estimatedProgress: Double = 0
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var currentURLString = ""
    @Published var unreadCount = 0
    @Published var loadErrorMessage: String? = nil
    @Published var downloadToast: WebDownloadToast?
    @Published var popupWebView: WKWebView? = nil
    @Published var pdfPreviewPayload: PDFPreviewPayload? = nil
    @Published private(set) var isLoadedInMemory = false
    @Published private(set) var isSuspended = false
    @Published private(set) var isPrivacyModeEnabled = false
    @Published private(set) var isDndEnabled = false
    @Published private(set) var isAutoTranscribeEnabled = false
    private(set) var lastAccessedAt: Date = Date()

    var onUnreadCountChange: ((SidebarTab, Int) -> Void)?
    var onWebNotification: ((SidebarTab, String, String) -> Void)?
    var onOpenExternalURL: ((URL) -> Void)?
    var onDownloadRecorded: ((SidebarTab, URL) -> Void)?
    var onVoiceAudioCaptured: ((SidebarTab, Data, String, String, Bool) -> Void)?

    private(set) var initialURLString: String
    private(set) var hasStartedInitialLoad = false

    private var titleObservation: NSKeyValueObservation?
    private var loadingObservation: NSKeyValueObservation?
    private var progressObservation: NSKeyValueObservation?
    private var canGoBackObservation: NSKeyValueObservation?
    private var canGoForwardObservation: NSKeyValueObservation?
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]
    private var pdfPreviewDownloadIDs: Set<ObjectIdentifier> = []
    private var pendingPdfPreviewUntil: Date? = nil
    private var hiddenDownloadPopups: [ObjectIdentifier: WKWebView] = [:]
    private var downloadToastDismissTask: Task<Void, Never>?

    private static let notificationBridgeScript = """
    (function() {
      try {
        window.__organizaDndMuted = window.__organizaDndMuted || false;
        const OriginalNotification = window.Notification;
        function OrganizaNotification(title, options) {
          const body = (options && options.body) ? String(options.body) : '';
          if (!window.__organizaDndMuted && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.organizaNotify) {
            window.webkit.messageHandlers.organizaNotify.postMessage({
              title: String(title || ''),
              body: body
            });
          }
          this.title = title;
          this.body = body;
          this.close = function() {};
        }
        OrganizaNotification.permission = 'granted';
        OrganizaNotification.requestPermission = function(cb) {
          if (typeof cb === 'function') cb('granted');
          return Promise.resolve('granted');
        };
        if (OriginalNotification) {
          OrganizaNotification.maxActions = OriginalNotification.maxActions || 2;
        }
        window.Notification = OrganizaNotification;

        if (!window.__organizaDndAudioHooked && window.HTMLMediaElement) {
          window.__organizaDndAudioHooked = true;
          const origPlay = HTMLMediaElement.prototype.play;
          HTMLMediaElement.prototype.play = function() {
            try {
              if (window.__organizaDndMuted) {
                const isExplicitPlayer = Boolean(this.controls || (this.closest && this.closest('[data-testid="audio-player"], [data-testid="ptt-player"], [data-testid="media-viewer"]')));
                if (!isExplicitPlayer) {
                  return Promise.resolve();
                }
              }
            } catch (e) {}
            return origPlay.apply(this, arguments);
          };
        }
      } catch (e) {}
    })();
    """

    private static let downloadBridgeScript = """
    (function() {
      if (window.__organizaDownloadBridgeInstalled) return;
      window.__organizaDownloadBridgeInstalled = true;

      try {
        if ('showSaveFilePicker' in window) {
          delete window.showSaveFilePicker;
        }
      } catch (e) {}

      try {
        Object.defineProperty(Navigator.prototype, 'pdfViewerEnabled', {
          get: function() { return true; },
          configurable: true
        });
      } catch (e) {}

      const blobMetaMap = new Map();
      const recentPdfBlobs = [];
      const recentAnyBlobs = [];
      const recentAudioBlobs = [];
      window.__organizaRecentAudioBlobs = recentAudioBlobs;
      window.__organizaBlobMetaMap = blobMetaMap;

      function isPdfBuffer(buf) {
        if (!buf || buf.byteLength < 5) return false;
        const head = new Uint8Array(buf, 0, 5);
        return head[0] === 0x25 && head[1] === 0x50 && head[2] === 0x44 && head[3] === 0x46 && head[4] === 0x2D;
      }

      if (window.URL && typeof URL.createObjectURL === 'function') {
        const origCreateObjectURL = URL.createObjectURL;
        URL.createObjectURL = function(obj) {
          const url = origCreateObjectURL.apply(URL, arguments);
          try {
            if (obj && typeof obj === 'object') {
              const meta = {
                type: String(obj.type || '').toLowerCase(),
                name: String(obj.name || ''),
                size: Number(obj.size || 0)
              };
              blobMetaMap.set(url, meta);
              if (blobMetaMap.size > 100) {
                const firstKey = blobMetaMap.keys().next().value;
                blobMetaMap.delete(firstKey);
              }
              if (typeof obj.slice === 'function' && obj.size >= 5 && obj.size <= 60 * 1024 * 1024) {
                recentAnyBlobs.push({ url: url, blob: obj, name: meta.name, type: meta.type, createdAt: Date.now() });
                if (recentAnyBlobs.length > 18) recentAnyBlobs.shift();

                if (meta.type.includes('audio') || meta.type.includes('ogg') || meta.type.includes('opus') || /\\.(ogg|opus|mp3|m4a|wav|webm)$/i.test(meta.name)) {
                  recentAudioBlobs.push({ url: url, blob: obj, type: meta.type || 'audio/ogg', createdAt: Date.now() });
                  if (recentAudioBlobs.length > 16) recentAudioBlobs.shift();
                }

                if (meta.type.includes('pdf') || meta.name.toLowerCase().endsWith('.pdf')) {
                  recentPdfBlobs.push({ url: url, blob: obj, name: meta.name, createdAt: Date.now() });
                  if (recentPdfBlobs.length > 12) recentPdfBlobs.shift();
                } else if (!meta.type || meta.type === 'application/octet-stream') {
                  obj.slice(0, 5).arrayBuffer().then(function(headBuf) {
                    if (isPdfBuffer(headBuf)) {
                      meta.type = 'application/pdf';
                      recentPdfBlobs.push({ url: url, blob: obj, name: meta.name, createdAt: Date.now() });
                      if (recentPdfBlobs.length > 12) recentPdfBlobs.shift();
                    }
                  }).catch(function() {});
                }
              }
            }
          } catch (e) {}
          return url;
        };
      }

      function arrayBufferToBase64(buffer) {
        const bytes = new Uint8Array(buffer);
        const chunkSize = 0x4000;
        let binary = '';
        for (let i = 0; i < bytes.length; i += chunkSize) {
          const chunk = bytes.subarray(i, i + chunkSize);
          binary += String.fromCharCode.apply(null, chunk);
        }
        return btoa(binary);
      }

      function inferExtension(mime) {
        if (!mime) return '';
        const m = mime.toLowerCase().split(';')[0].trim();
        const map = {
          'application/pdf': 'pdf',
          'image/jpeg': 'jpg',
          'image/png': 'png',
          'image/webp': 'webp',
          'image/gif': 'gif',
          'video/mp4': 'mp4',
          'audio/mpeg': 'mp3',
          'audio/ogg': 'ogg',
          'text/plain': 'txt',
          'text/csv': 'csv',
          'application/zip': 'zip',
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document': 'docx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
          'application/vnd.openxmlformats-officedocument.presentationml.presentation': 'pptx'
        };
        return map[m] || '';
      }

      function extractPdfNameFromText(text) {
        if (!text) return '';
        const quoted = text.match(/["“]([^"”]+?\\.pdf)["”]/i);
        if (quoted && quoted[1]) return quoted[1].trim();
        const plain = text.match(/([^\\s"“”]+?\\.pdf)\\b/i);
        if (plain && plain[1]) return plain[1].trim();
        return '';
      }

      function guessViewerPdfFilename(fallbackName) {
        try {
          const candidates = document.querySelectorAll(
            '[data-testid="media-viewer"] span[title], [data-testid="media-viewer"] header span, [role="dialog"] span[title], [role="dialog"] header span, span[title$=".pdf" i], span[title$=".PDF"]'
          );
          for (let i = 0; i < candidates.length; i++) {
            const txt = (candidates[i].getAttribute('title') || candidates[i].textContent || '').trim();
            if (txt && txt.toLowerCase().includes('.pdf')) {
              return txt;
            }
          }
          const headingText = (document.body ? document.body.innerText : '') || '';
          const fromHeading = extractPdfNameFromText(headingText.slice(0, 1200));
          if (fromHeading) return fromHeading;

          for (let i = 0; i < candidates.length; i++) {
            const txt = (candidates[i].getAttribute('title') || candidates[i].textContent || '').trim();
            if (txt && txt.length >= 3 && txt.length <= 160 && !/^(cerrar|close|descargar|download|editar pdf|edit pdf)$/i.test(txt)) {
              return txt.toLowerCase().endsWith('.pdf') ? txt : (txt + '.pdf');
            }
          }
        } catch (e) {}
        const fb = (fallbackName || '').trim();
        if (fb) return fb.toLowerCase().endsWith('.pdf') ? fb : (fb + '.pdf');
        return 'Documento.pdf';
      }

      function closeWebMediaViewerOverlay() {
        setTimeout(function() {
          try {
            const closeBtn = document.querySelector(
              '[data-testid="media-viewer"] [data-icon="x-viewer"], [data-testid="media-viewer"] [data-testid="x-viewer"], [data-testid="media-viewer"] button[aria-label*="Cerrar" i], [data-testid="media-viewer"] button[aria-label*="Close" i], [role="dialog"] [data-icon="x-viewer"], button[aria-label="Cerrar"], button[aria-label="Close"]'
            );
            if (closeBtn) {
              const clickable = closeBtn.closest('button, [role="button"]') || closeBtn;
              clickable.click();
              return;
            }
            const xIcon = document.querySelector('span[data-icon="x"], span[data-icon="x-viewer"]');
            if (xIcon && xIcon.closest('button, [role="button"]')) {
              xIcon.closest('button, [role="button"]').click();
              return;
            }
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, which: 27, bubbles: true }));
          } catch (e) {}
        }, 180);
      }

      const seenPdfPreviewUrls = new Set();

      function postNativePdfPreview(filename, buf) {
        if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaPdfPreview) {
          return false;
        }
        const safeName = (filename && filename.trim()) ? filename.trim() : 'Documento.pdf';
        const finalName = safeName.toLowerCase().endsWith('.pdf') ? safeName : (safeName + '.pdf');
        const base64 = arrayBufferToBase64(buf);
        window.webkit.messageHandlers.organizaPdfPreview.postMessage({
          filename: finalName,
          base64: base64
        });
        closeWebMediaViewerOverlay();
        return true;
      }

      async function tryPreviewPdfElement(el) {
        try {
          if (!el || !window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaPdfPreview) {
            return;
          }
          const rawUrl = el.tagName === 'OBJECT'
            ? (el.getAttribute('data') || el.data || '')
            : (el.getAttribute('src') || el.src || '');
          if (!rawUrl || (!rawUrl.startsWith('blob:') && !rawUrl.startsWith('data:'))) {
            return;
          }
          if (seenPdfPreviewUrls.has(rawUrl)) return;

          const meta = blobMetaMap.get(rawUrl);
          const declaredType = String(el.getAttribute('type') || '').toLowerCase();
          const looksPdf = (meta && meta.type.includes('pdf')) || declaredType.includes('pdf') || rawUrl.startsWith('data:application/pdf');

          const resp = await fetch(rawUrl);
          if (!resp.ok) return;
          const contentType = (resp.headers.get('content-type') || '').toLowerCase();
          const buf = await resp.arrayBuffer();
          if (buf.byteLength === 0 || buf.byteLength > 60 * 1024 * 1024) return;
          if (!looksPdf && !contentType.includes('pdf') && !isPdfBuffer(buf)) {
            return;
          }

          seenPdfPreviewUrls.add(rawUrl);
          if (seenPdfPreviewUrls.size > 40) {
            const first = seenPdfPreviewUrls.values().next().value;
            seenPdfPreviewUrls.delete(first);
          }

          const filename = guessViewerPdfFilename(meta ? meta.name : '');
          postNativePdfPreview(filename, buf);
        } catch (e) {}
      }

      const handledErrorButtons = new WeakSet();
      let errorScanTimer = null;

      function getErrorContextText(btn) {
        let node = btn;
        for (let k = 0; k < 4 && node && node.parentElement; k++) {
          node = node.parentElement;
        }
        return (node && (node.innerText || node.textContent)) || '';
      }

      function findPdfFallbackButton() {
        const buttons = document.querySelectorAll('button, [role="button"]');
        for (let i = 0; i < buttons.length; i++) {
          const btn = buttons[i];
          const label = (btn.innerText || btn.textContent || '').trim();
          if (!/^(descargar archivo|download file)$/i.test(label)) continue;
          const contextText = getErrorContextText(btn);
          if (/no se pudo abrir|no pudimos abrir|couldn't open|couldn’t open|we couldn't open|we couldn’t open/i.test(contextText)) {
            return { button: btn, text: contextText };
          }
        }
        return null;
      }

      async function recoverFailedPdfViewer() {
        try {
          const found = findPdfFallbackButton();
          if (!found) return;
          const btn = found.button;
          if (handledErrorButtons.has(btn)) return;
          handledErrorButtons.add(btn);

          const extractedName = extractPdfNameFromText(found.text) || guessViewerPdfFilename('');
          const isPdfContext =
            extractedName.toLowerCase().endsWith('.pdf') ||
            /\\.pdf/i.test(found.text) ||
            /\\.pdf/i.test((document.body && document.body.innerText ? document.body.innerText : '').slice(0, 1200));

          if (!isPdfContext) return;

          const now = Date.now();
          for (let i = recentPdfBlobs.length - 1; i >= 0; i--) {
            const entry = recentPdfBlobs[i];
            if (now - entry.createdAt <= 30000) {
              try {
                const buf = await entry.blob.arrayBuffer();
                if (buf.byteLength > 0 && (isPdfBuffer(buf) || (entry.name && entry.name.toLowerCase().endsWith('.pdf')))) {
                  postNativePdfPreview(extractedName || entry.name, buf);
                  return;
                }
              } catch (e) {}
            }
          }

          for (let i = recentAnyBlobs.length - 1; i >= 0; i--) {
            const entry = recentAnyBlobs[i];
            if (now - entry.createdAt <= 30000) {
              try {
                const headBuf = await entry.blob.slice(0, 5).arrayBuffer();
                if (isPdfBuffer(headBuf)) {
                  const fullBuf = await entry.blob.arrayBuffer();
                  if (fullBuf.byteLength > 0) {
                    postNativePdfPreview(extractedName || entry.name, fullBuf);
                    return;
                  }
                }
              } catch (e) {}
            }
          }

          window.__organizaPendingPdfPreview = {
            filename: extractedName,
            expiresAt: Date.now() + 12000
          };
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.organizaPendingPdf) {
            window.webkit.messageHandlers.organizaPendingPdf.postMessage({ filename: extractedName });
          }
          btn.click();
        } catch (e) {}
      }

      function schedulePdfFallbackScan() {
        if (errorScanTimer) return;
        errorScanTimer = setTimeout(function() {
          errorScanTimer = null;
          recoverFailedPdfViewer();
        }, 120);
      }

      function scanPdfEmbeds(root) {
        try {
          if (!root || root.nodeType !== 1) return;
          if (root.matches && root.matches('iframe, embed, object')) {
            tryPreviewPdfElement(root);
          }
          if (root.querySelectorAll) {
            const nodes = root.querySelectorAll('iframe, embed, object');
            for (let i = 0; i < nodes.length; i++) {
              tryPreviewPdfElement(nodes[i]);
            }
          }
          schedulePdfFallbackScan();
        } catch (e) {}
      }

      try {
        const pdfObserver = new MutationObserver(function(mutations) {
          let needsFallbackCheck = false;
          for (let i = 0; i < mutations.length; i++) {
            const m = mutations[i];
            if (m.type === 'attributes' && m.target) {
              scanPdfEmbeds(m.target);
            } else if (m.addedNodes && m.addedNodes.length) {
              needsFallbackCheck = true;
              for (let j = 0; j < m.addedNodes.length; j++) {
                scanPdfEmbeds(m.addedNodes[j]);
              }
            }
          }
          if (needsFallbackCheck) {
            schedulePdfFallbackScan();
          }
        });
        pdfObserver.observe(document, {
          childList: true,
          subtree: true,
          attributes: true,
          attributeFilter: ['src', 'data', 'type']
        });
      } catch (e) {}

      async function sendBlobOrData(href, suggestedName) {
        try {
          const resp = await fetch(href);
          if (!resp.ok) return false;
          const contentType = resp.headers.get('content-type') || '';
          const buf = await resp.arrayBuffer();
          if (buf.byteLength > 60 * 1024 * 1024) {
            return false;
          }
          const meta = blobMetaMap.get(href);
          let name = (suggestedName || (meta && meta.name) || '').trim();
          const detectedPdf = contentType.toLowerCase().includes('pdf') ||
            (meta && meta.type.includes('pdf')) ||
            name.toLowerCase().endsWith('.pdf') ||
            isPdfBuffer(buf);

          if (!name) {
            const ext = inferExtension(contentType || (meta && meta.type) || '') || (isPdfBuffer(buf) ? 'pdf' : '');
            name = ext ? ('archivo.' + ext) : 'archivo';
          } else if (!name.includes('.')) {
            const ext = inferExtension(contentType || (meta && meta.type) || '') || (isPdfBuffer(buf) ? 'pdf' : '');
            if (ext) name += '.' + ext;
          }

          const pendingPreview = window.__organizaPendingPdfPreview;
          if (detectedPdf && pendingPreview && Date.now() < pendingPreview.expiresAt) {
            window.__organizaPendingPdfPreview = null;
            const preferredName = (name && name !== 'archivo.pdf') ? name : (pendingPreview.filename || name);
            if (postNativePdfPreview(preferredName, buf)) {
              return true;
            }
          }

          if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaDownload) {
            return false;
          }
          const base64 = arrayBufferToBase64(buf);
          window.webkit.messageHandlers.organizaDownload.postMessage({
            filename: name,
            base64: base64
          });
          return true;
        } catch (e) {
          return false;
        }
      }

      window.__organizaDownloadBlobURL = function(href, filename) {
        return sendBlobOrData(href, filename);
      };

      if (window.URL && typeof URL.revokeObjectURL === 'function') {
        const origRevoke = URL.revokeObjectURL;
        URL.revokeObjectURL = function(url) {
          setTimeout(function() {
            try { origRevoke.call(URL, url); } catch (e) {}
          }, 3000);
        };
      }

      const originalWindowOpen = window.open;
      if (typeof originalWindowOpen === 'function') {
        window.open = function(url, target, features) {
          try {
            if (typeof url === 'string' && (url.startsWith('blob:') || url.startsWith('data:'))) {
              sendBlobOrData(url, '');
              return null;
            }
          } catch (e) {}
          return originalWindowOpen.apply(this, arguments);
        };
      }

      const originalAnchorClick = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function() {
        try {
          const href = this.getAttribute('href') || this.href || '';
          const hasDownload = this.hasAttribute('download') || href.startsWith('blob:') || href.startsWith('data:');
          if (hasDownload && (href.startsWith('blob:') || href.startsWith('data:'))) {
            const dlName = this.getAttribute('download') || '';
            sendBlobOrData(href, dlName).then((handled) => {
              if (!handled) {
                originalAnchorClick.call(this);
              }
            });
            return;
          }
        } catch (e) {}
        return originalAnchorClick.call(this);
      };

      const origDispatch = EventTarget.prototype.dispatchEvent;
      EventTarget.prototype.dispatchEvent = function(event) {
        try {
          if (this instanceof HTMLAnchorElement && event && event.type === 'click') {
            const href = this.getAttribute('href') || this.href || '';
            const hasDownload = this.hasAttribute('download') || href.startsWith('blob:') || href.startsWith('data:');
            if (hasDownload && (href.startsWith('blob:') || href.startsWith('data:'))) {
              const dlName = this.getAttribute('download') || '';
              sendBlobOrData(href, dlName);
              return true;
            }
          }
        } catch (e) {}
        return origDispatch.call(this, event);
      };

      document.addEventListener('click', function(ev) {
        try {
          const fallbackBtn = ev.target && ev.target.closest ? ev.target.closest('button, [role="button"]') : null;
          if (fallbackBtn) {
            const btnText = (fallbackBtn.innerText || fallbackBtn.textContent || '').trim();
            if (/^(descargar archivo|download file)$/i.test(btnText)) {
              const ctxText = getErrorContextText(fallbackBtn);
              if (/no se pudo abrir|no pudimos abrir|couldn't open|couldn’t open/i.test(ctxText)) {
                window.__organizaPendingPdfPreview = {
                  filename: extractPdfNameFromText(ctxText) || guessViewerPdfFilename(''),
                  expiresAt: Date.now() + 10000
                };
              }
            }
          }

          const target = ev.target && ev.target.closest ? ev.target.closest('a') : null;
          if (!target) return;
          const href = target.getAttribute('href') || target.href || '';
          if ((target.hasAttribute('download') || href.startsWith('blob:') || href.startsWith('data:')) &&
              (href.startsWith('blob:') || href.startsWith('data:'))) {
            ev.preventDefault();
            ev.stopPropagation();
            const dlName = target.getAttribute('download') || '';
            sendBlobOrData(href, dlName);
          }
        } catch (e) {}
      }, true);
    })();
    """

    init(tab: SidebarTab, sessionUUID: UUID, initialURL: String) {
        self.tab = tab
        self.initialURLString = initialURL
        self.dataStore = WKWebsiteDataStore(forIdentifier: sessionUUID)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let contentController = WKUserContentController()
        let userScript = WKUserScript(
            source: Self.notificationBridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(userScript)

        let downloadScript = WKUserScript(
            source: Self.downloadBridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(downloadScript)

        let waTicksScript = WKUserScript(
            source: Self.whatsappReadTicksBridgeScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        contentController.addUserScript(waTicksScript)

        let privacyScript = WKUserScript(
            source: Self.privacyBlurBridgeScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        contentController.addUserScript(privacyScript)

        let interactionScript = WKUserScript(
            source: Self.interactionAndVoiceBridgeScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        contentController.addUserScript(interactionScript)
        config.userContentController = contentController

        let webView = OrganizaWKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        self.webView = webView
        self.currentURLString = initialURL

        super.init()

        let weakHandler = WeakScriptMessageHandler(delegate: self)
        contentController.add(weakHandler, name: "organizaNotify")
        contentController.add(weakHandler, name: "organizaDownload")
        contentController.add(weakHandler, name: "organizaPdfPreview")
        contentController.add(weakHandler, name: "organizaPendingPdf")
        contentController.add(weakHandler, name: "organizaVoiceAudio")
        webView.navigationDelegate = self
        webView.uiDelegate = self

        self.titleObservation = webView.observe(\.title, options: [.new]) { [weak self] view, _ in
            let title = view.title ?? ""
            Task { @MainActor in
                self?.parseUnreadFromTitle(title)
            }
        }

        self.loadingObservation = webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
            let loading = view.isLoading
            Task { @MainActor in
                self?.isLoading = loading
            }
        }

        self.progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
            let progress = view.estimatedProgress
            Task { @MainActor in
                self?.estimatedProgress = progress
            }
        }

        self.canGoBackObservation = webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
            let back = view.canGoBack
            Task { @MainActor in
                self?.canGoBack = back
            }
        }

        self.canGoForwardObservation = webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
            let forward = view.canGoForward
            Task { @MainActor in
                self?.canGoForward = forward
            }
        }
    }

    func markAccessed() {
        lastAccessedAt = Date()
    }

    func setPrivacyMode(_ enabled: Bool) {
        isPrivacyModeEnabled = enabled
        applyPrivacyAndDndStateToPage()
    }

    func setDnd(_ enabled: Bool) {
        isDndEnabled = enabled
        applyPrivacyAndDndStateToPage()
    }

    func setAutoTranscribe(_ enabled: Bool) {
        isAutoTranscribeEnabled = enabled
        applyPrivacyAndDndStateToPage()
    }

    private func applyPrivacyAndDndStateToPage() {
        let privLiteral = isPrivacyModeEnabled ? "true" : "false"
        let dndLiteral = isDndEnabled ? "true" : "false"
        let autoVoiceLiteral = isAutoTranscribeEnabled ? "true" : "false"
        let js = """
        window.__organizaDndMuted = \(dndLiteral);
        window.__organizaAutoTranscribeEnabled = \(autoVoiceLiteral);
        if (window.__organizaSetPrivacyMode) {
          window.__organizaSetPrivacyMode(\(privLiteral));
        }
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func ensureLoaded() {
        lastAccessedAt = Date()
        guard !hasStartedInitialLoad else { return }
        let target = currentURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = (target.isEmpty || target == "about:blank") ? initialURLString : target
        load(urlString: resolved)
    }

    func suspend() {
        guard hasStartedInitialLoad || isLoadedInMemory else { return }
        if let activeURL = webView.url?.absoluteString,
           !activeURL.isEmpty,
           activeURL != "about:blank" {
            currentURLString = activeURL
        }
        webView.stopLoading()
        webView.loadHTMLString("", baseURL: nil)
        hasStartedInitialLoad = false
        isLoadedInMemory = false
        isSuspended = true
        isLoading = false
        estimatedProgress = 0
        loadErrorMessage = nil
        popupWebView = nil
    }

    func updateConfiguredURLIfNeeded(_ newURL: String) {
        let trimmed = newURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != initialURLString else { return }
        initialURLString = trimmed
        if hasStartedInitialLoad {
            load(urlString: trimmed)
        } else {
            currentURLString = trimmed
        }
    }

    func load(urlString: String) {
        var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") && !trimmed.hasPrefix("file://") {
            trimmed = "https://" + trimmed
        }
        guard let url = URL(string: trimmed) else { return }
        hasStartedInitialLoad = true
        isSuspended = false
        isLoadedInMemory = true
        lastAccessedAt = Date()
        loadErrorMessage = nil
        currentURLString = trimmed
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    func reload() {
        loadErrorMessage = nil
        hasStartedInitialLoad = true
        isSuspended = false
        isLoadedInMemory = true
        lastAccessedAt = Date()
        if let url = webView.url, url.absoluteString != "about:blank" {
            webView.reload()
        } else {
            let target = currentURLString.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = (target.isEmpty || target == "about:blank") ? initialURLString : target
            load(urlString: resolved)
        }
    }

    func goBack() {
        if webView.canGoBack {
            webView.goBack()
        }
    }

    func goForward() {
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func closePopup() {
        popupWebView = nil
    }

    func closePdfPreview() {
        pdfPreviewPayload = nil
    }

    func openChatWithPhone(_ rawPhone: String, initialText: String = "") {
        let digits = rawPhone.filter(\.isNumber)
        guard !digits.isEmpty else { return }
        var components = URLComponents(string: "https://web.whatsapp.com/send")!
        var items = [URLQueryItem(name: "phone", value: digits)]
        let trimmedText = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedText.isEmpty {
            items.append(URLQueryItem(name: "text", value: trimmedText))
        }
        components.queryItems = items
        if let urlString = components.url?.absoluteString {
            load(urlString: urlString)
        }
    }

    func insertTextIntoActiveChat(_ text: String, completion: ((Bool) -> Void)? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion?(false)
            return
        }
        ensureLoaded()
        let encodedText = Self.jsonLiteral(text)
        let js = """
        (function(text) {
          try {
            const selectors = [
              '#main footer [contenteditable="true"][data-tab]',
              '#main footer [contenteditable="true"]',
              '[data-testid="conversation-compose-box-input"]',
              'footer [contenteditable="true"]'
            ];
            let composer = null;
            for (let i = 0; i < selectors.length; i++) {
              composer = document.querySelector(selectors[i]);
              if (composer) break;
            }
            if (!composer) return false;
            composer.focus();
            const sel = window.getSelection();
            if (sel && (!sel.rangeCount || !composer.contains(sel.anchorNode))) {
              const range = document.createRange();
              range.selectNodeContents(composer);
              range.collapse(false);
              sel.removeAllRanges();
              sel.addRange(range);
            }
            let ok = false;
            try {
              ok = document.execCommand('insertText', false, text);
            } catch (e) {}
            if (!ok) {
              composer.dispatchEvent(new InputEvent('beforeinput', {
                bubbles: true,
                cancelable: true,
                inputType: 'insertText',
                data: text
              }));
              composer.textContent = (composer.textContent || '') + text;
              composer.dispatchEvent(new InputEvent('input', {
                bubbles: true,
                inputType: 'insertText',
                data: text
              }));
            }
            return true;
          } catch (e) {
            return false;
          }
        })(\(encodedText));
        """
        webView.evaluateJavaScript(js) { result, _ in
            let inserted = (result as? Bool) ?? false
            completion?(inserted)
        }
    }

    func focusChatByTitle(_ contactTitle: String) {
        let cleaned = contactTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        ensureLoaded()
        let encodedTitle = Self.jsonLiteral(cleaned)
        let js = """
        (function(rawTitle) {
          try {
            function normalize(str) {
              return String(str || '')
                .replace(/\\s*\\(\\d+\\s+(mensajes?|messages?)\\)\\s*$/i, '')
                .trim()
                .toLowerCase();
            }
            const target = normalize(rawTitle);
            if (!target) return false;
            const atParts = target.split(' @ ');
            const candidates = atParts.length > 1 ? [target, atParts[atParts.length - 1], atParts[0]] : [target];

            function findAndClickRow() {
              const pane = document.querySelector('#pane-side');
              if (!pane) return false;
              const rows = pane.querySelectorAll('[role="row"], [data-testid="cell-frame-container"], [role="listitem"]');
              let partialRow = null;
              for (let i = 0; i < rows.length; i++) {
                const row = rows[i];
                const titleNodes = row.querySelectorAll('span[title], [dir="auto"][title]');
                for (let j = 0; j < titleNodes.length; j++) {
                  const t = normalize(titleNodes[j].getAttribute('title') || titleNodes[j].textContent || '');
                  if (!t) continue;
                  for (let k = 0; k < candidates.length; k++) {
                    if (t === candidates[k]) {
                      row.scrollIntoView({ block: 'nearest' });
                      row.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true }));
                      row.click();
                      return true;
                    }
                    if (!partialRow && (t.includes(candidates[k]) || candidates[k].includes(t))) {
                      partialRow = row;
                    }
                  }
                }
              }
              if (partialRow) {
                partialRow.scrollIntoView({ block: 'nearest' });
                partialRow.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true }));
                partialRow.click();
                return true;
              }
              return false;
            }

            if (findAndClickRow()) return true;

            const searchBox = document.querySelector('#side [contenteditable="true"], [data-testid="chat-list-search"]');
            if (searchBox) {
              searchBox.focus();
              document.execCommand('selectAll', false);
              document.execCommand('insertText', false, candidates[0]);
              setTimeout(function() {
                findAndClickRow();
              }, 380);
              return true;
            }
            return false;
          } catch (e) {
            return false;
          }
        })(\(encodedTitle));
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func sendQuickReplyToContact(_ contactTitle: String, message: String) {
        let trimmedMsg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedMsg.isEmpty else { return }
        ensureLoaded()

        let cleanedTitle = contactTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let encodedTitle = Self.jsonLiteral(cleanedTitle)
        let encodedMsg = Self.jsonLiteral(trimmedMsg)
        let js = """
        (function(rawTitle, text) {
          try {
            function normalize(str) {
              return String(str || '')
                .replace(/\\s*\\(\\d+\\s+(mensajes?|messages?)\\)\\s*$/i, '')
                .trim()
                .toLowerCase();
            }

            function insertAndSend() {
              const composer = document.querySelector('#main footer [contenteditable="true"][data-tab], #main footer [contenteditable="true"], [data-testid="conversation-compose-box-input"]');
              if (!composer) return false;
              composer.focus();
              const sel = window.getSelection();
              if (sel) {
                const range = document.createRange();
                range.selectNodeContents(composer);
                range.collapse(false);
                sel.removeAllRanges();
                sel.addRange(range);
              }
              let ok = false;
              try { ok = document.execCommand('insertText', false, text); } catch (e) {}
              if (!ok) {
                composer.textContent = (composer.textContent || '') + text;
                composer.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: text }));
              }
              setTimeout(function() {
                const sendBtn = document.querySelector('#main footer button[data-testid="compose-btn-send"], #main footer [data-icon="send"], #main footer button[aria-label*="Enviar" i], #main footer button[aria-label*="Send" i]');
                if (sendBtn) {
                  const clickable = sendBtn.closest('button, [role="button"]') || sendBtn;
                  clickable.click();
                } else {
                  composer.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true }));
                }
              }, 140);
              return true;
            }

            const target = normalize(rawTitle);
            if (!target) {
              return insertAndSend();
            }

            const mainHeader = document.querySelector('#main header span[title], #main header [dir="auto"]');
            const currentChat = mainHeader ? normalize(mainHeader.getAttribute('title') || mainHeader.textContent || '') : '';
            if (currentChat && (currentChat === target || currentChat.includes(target) || target.includes(currentChat))) {
              return insertAndSend();
            }

            const pane = document.querySelector('#pane-side');
            if (pane) {
              const rows = pane.querySelectorAll('[role="row"], [data-testid="cell-frame-container"], [role="listitem"]');
              for (let i = 0; i < rows.length; i++) {
                const row = rows[i];
                const titleNode = row.querySelector('span[title], [dir="auto"][title]');
                if (!titleNode) continue;
                const t = normalize(titleNode.getAttribute('title') || titleNode.textContent || '');
                if (t === target || t.includes(target) || target.includes(t)) {
                  row.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true }));
                  row.click();
                  setTimeout(insertAndSend, 300);
                  return true;
                }
              }
            }
            return false;
          } catch (e) {
            return false;
          }
        })(\(encodedTitle), \(encodedMsg));
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func fetchActiveChatTitle(completion: @escaping (String) -> Void) {
        guard hasStartedInitialLoad else {
            completion("")
            return
        }
        let js = """
        (function() {
          try {
            const selectors = [
              '#main header span[title]',
              '#main header [dir="auto"]',
              '#main header h1, #main header h2'
            ];
            for (let i = 0; i < selectors.length; i++) {
              const node = document.querySelector(selectors[i]);
              if (!node) continue;
              const txt = (node.getAttribute('title') || node.textContent || '').trim();
              if (txt && txt.length <= 120) {
                return txt;
              }
            }
            return '';
          } catch (e) {
            return '';
          }
        })();
        """
        webView.evaluateJavaScript(js) { result, _ in
            let title = (result as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            completion(title)
        }
    }

    func fetchVisibleChats(completion: @escaping ([GlobalChatSearchHit]) -> Void) {
        guard hasStartedInitialLoad, !isSuspended else {
            completion([])
            return
        }
        let js = #"""
        (function() {
          try {
            const pane = document.querySelector('#pane-side');
            if (!pane) return [];
            const rows = pane.querySelectorAll('[role="row"], [data-testid="cell-frame-container"], [role="listitem"]');
            const seen = new Set();
            const hits = [];
            for (let i = 0; i < rows.length && hits.length < 45; i++) {
              const row = rows[i];
              const titleEl = row.querySelector('span[title], [dir="auto"][title]');
              const title = titleEl ? (titleEl.getAttribute('title') || titleEl.textContent || '').trim() : '';
              if (!title || seen.has(title)) continue;
              seen.add(title);

              let snippet = '';
              const secondarySpans = row.querySelectorAll('[data-testid="last-msg-status"] ~ span, span[dir="ltr"], span[dir="auto"]');
              for (let j = 0; j < secondarySpans.length; j++) {
                const candidate = (secondarySpans[j].textContent || '').trim();
                if (!candidate || candidate === title) continue;
                if (candidate.length >= 2) {
                  snippet = candidate;
                }
              }

              let timeLabel = '';
              const timeNode = row.querySelector('[data-testid="cell-frame-secondary"] div, [data-testid="cell-frame-primary-detail"]');
              if (timeNode) {
                timeLabel = (timeNode.textContent || '').trim().slice(0, 24);
              }

              let unreadCount = 0;
              const unreadNode = row.querySelector('[data-testid="icon-unread-count"], span[aria-label*="no leído" i], span[aria-label*="unread" i]');
              if (unreadNode) {
                const rawNum = parseInt((unreadNode.textContent || '').replace(/[^\d]/g, ''), 10);
                unreadCount = Number.isFinite(rawNum) && rawNum > 0 ? rawNum : 1;
              }

              hits.push({
                chatTitle: title.slice(0, 120),
                snippet: snippet.slice(0, 160),
                timeLabel: timeLabel,
                unreadCount: unreadCount
              });
            }
            return hits;
          } catch (e) {
            return [];
          }
        })();
        """#
        let currentTab = self.tab
        webView.evaluateJavaScript(js) { result, _ in
            guard let array = result as? [[String: Any]] else {
                completion([])
                return
            }
            let mapped: [GlobalChatSearchHit] = array.compactMap { dict in
                guard let chatTitle = (dict["chatTitle"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !chatTitle.isEmpty else { return nil }
                let snippet = (dict["snippet"] as? String) ?? ""
                let timeLabel = (dict["timeLabel"] as? String) ?? ""
                let unreadCount = (dict["unreadCount"] as? Int) ?? ((dict["unreadCount"] as? NSNumber)?.intValue ?? 0)
                return GlobalChatSearchHit(
                    id: "\(currentTab.rawValue)::\(chatTitle)",
                    tab: currentTab,
                    chatTitle: chatTitle,
                    snippet: snippet,
                    timeLabel: timeLabel,
                    unreadCount: unreadCount
                )
            }
            completion(mapped)
        }
    }

    func captureLastPlayedVoiceNote(completion: @escaping (Bool) -> Void) {
        guard hasStartedInitialLoad, !isSuspended else {
            completion(false)
            return
        }
        let js = """
        (function() {
          if (typeof window.__organizaCaptureLastVoiceNote === 'function') {
            return window.__organizaCaptureLastVoiceNote();
          }
          return false;
        })();
        """
        webView.evaluateJavaScript(js) { result, _ in
            completion((result as? Bool) ?? false)
        }
    }

    private static func jsonLiteral(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value]),
           let jsonArray = String(data: data, encoding: .utf8),
           jsonArray.count >= 2 {
            return String(jsonArray.dropFirst().dropLast())
        }
        return "\"\""
    }

    func savePdfToDownloads(filename: String, data: Data) -> URL? {
        let normalizedName = filename.lowercased().hasSuffix(".pdf") ? filename : "\(filename).pdf"
        let destination = Self.uniqueDownloadDestination(suggestedFilename: normalizedName)
        do {
            try data.write(to: destination, options: .atomic)
            recordCompletedDownload(url: destination)
            return destination
        } catch {
            showDownloadToast(
                WebDownloadToast(
                    filename: destination.lastPathComponent,
                    destinationURL: destination,
                    isCompleted: false,
                    errorMessage: error.localizedDescription
                )
            )
            return nil
        }
    }

    func clearSession(reloadURL: String) {
        initialURLString = reloadURL
        loadErrorMessage = nil
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        dataStore.removeData(ofTypes: types, modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor in
                self?.unreadCount = 0
                if let tab = self?.tab {
                    self?.onUnreadCountChange?(tab, 0)
                }
                self?.load(urlString: reloadURL)
            }
        }
    }

    private func parseUnreadFromTitle(_ title: String) {
        guard tab.supportsUnreadBadge, !isSuspended, hasStartedInitialLoad else { return }
        // Matches leading "(3) WhatsApp"
        let pattern = #"^\((\d+)\)"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
           let range = Range(match.range(at: 1), in: title),
           let count = Int(title[range]) {
            if unreadCount != count {
                unreadCount = count
                onUnreadCountChange?(tab, count)
            }
        } else if unreadCount != 0 {
            unreadCount = 0
            onUnreadCountChange?(tab, 0)
        }
    }

    private static let whatsappReadTicksBridgeScript = """
    (function() {
      if (window.__organizaWaTicksInstalled) return;
      window.__organizaWaTicksInstalled = true;

      const styleId = 'organiza-wa-read-ticks-style';
      function ensureStyle() {
        if (document.getElementById(styleId)) return;
        const style = document.createElement('style');
        style.id = styleId;
        style.textContent = `
          span[data-icon="msg-dblcheck-ack"],
          span[data-icon="msg-dblcheck-ack"] svg,
          span[data-icon="msg-dblcheck-ack"] svg path,
          span[data-icon="msg-dblcheck"].organiza-wa-read,
          span[data-icon="msg-dblcheck"].organiza-wa-read svg,
          span[data-icon="msg-dblcheck"].organiza-wa-read svg path,
          [data-testid="msg-dblcheck"].organiza-wa-read,
          [data-testid="msg-dblcheck"].organiza-wa-read svg,
          [data-testid="msg-dblcheck"].organiza-wa-read svg path {
            color: #53BDEB !important;
            fill: #53BDEB !important;
          }
        `;
        (document.head || document.documentElement).appendChild(style);
      }

      const readLabelRegex = /^(le[íi]do|read|seen|visto|lido|lu|gelesen|letto|gelezen)(\\b|$)/i;

      function updateReadTicks() {
        try {
          ensureStyle();
          const nodes = document.querySelectorAll('span[data-icon="msg-dblcheck"], [data-testid="msg-dblcheck"]');
          for (let i = 0; i < nodes.length; i++) {
            const el = nodes[i];
            const ownLabel = (el.getAttribute('aria-label') || '').trim();
            const childWithLabel = ownLabel ? null : el.querySelector('[aria-label]');
            const parentLabel = (ownLabel || childWithLabel || !el.parentElement) ? '' : (el.parentElement.getAttribute('aria-label') || '').trim();
            const label = ownLabel || (childWithLabel ? (childWithLabel.getAttribute('aria-label') || '').trim() : '') || parentLabel;
            if (label && readLabelRegex.test(label)) {
              if (!el.classList.contains('organiza-wa-read')) {
                el.classList.add('organiza-wa-read');
              }
            } else if (el.classList.contains('organiza-wa-read')) {
              el.classList.remove('organiza-wa-read');
            }
          }
        } catch (e) {}
      }

      let rafPending = false;
      function scheduleUpdate() {
        if (rafPending) return;
        rafPending = true;
        requestAnimationFrame(function() {
          rafPending = false;
          updateReadTicks();
        });
      }

      updateReadTicks();
      const observer = new MutationObserver(scheduleUpdate);
      observer.observe(document.documentElement, {
        childList: true,
        subtree: true,
        attributes: true,
        attributeFilter: ['aria-label', 'data-icon']
      });
    })();
    """

    private static let privacyBlurBridgeScript = """
    (function() {
      if (window.__organizaPrivacyInstalled) return;
      window.__organizaPrivacyInstalled = true;

      const styleId = 'organiza-privacy-blur-style';
      function ensureStyle() {
        if (document.getElementById(styleId)) return;
        const style = document.createElement('style');
        style.id = styleId;
        style.textContent = `
          html.organiza-privacy-mode #pane-side [role="row"],
          html.organiza-privacy-mode #pane-side [data-testid="cell-frame-container"],
          html.organiza-privacy-mode #main header,
          html.organiza-privacy-mode #main [data-id],
          html.organiza-privacy-mode #main [data-testid="msg-container"],
          html.organiza-privacy-mode #main .message-in,
          html.organiza-privacy-mode #main .message-out,
          html.organiza-privacy-mode #main img,
          html.organiza-privacy-mode #main video,
          html.organiza-privacy-mode #pane-side img {
            filter: blur(7px) !important;
            transition: filter 0.16s ease !important;
          }
          html.organiza-privacy-mode #pane-side [role="row"]:hover,
          html.organiza-privacy-mode #pane-side [data-testid="cell-frame-container"]:hover,
          html.organiza-privacy-mode #main header:hover,
          html.organiza-privacy-mode #main [data-id]:hover,
          html.organiza-privacy-mode #main [data-testid="msg-container"]:hover,
          html.organiza-privacy-mode #main .message-in:hover,
          html.organiza-privacy-mode #main .message-out:hover,
          html.organiza-privacy-mode #main img:hover,
          html.organiza-privacy-mode #main video:hover,
          html.organiza-privacy-mode #pane-side img:hover,
          html.organiza-privacy-mode #pane-side [role="row"]:hover img,
          html.organiza-privacy-mode #main header:hover img,
          html.organiza-privacy-mode #main [data-id]:hover img,
          html.organiza-privacy-mode #main [data-id]:hover video {
            filter: none !important;
          }
        `;
        (document.head || document.documentElement).appendChild(style);
      }

      window.__organizaSetPrivacyMode = function(enabled) {
        ensureStyle();
        document.documentElement.classList.toggle('organiza-privacy-mode', Boolean(enabled));
      };
      ensureStyle();
    })();
    """

    private static let interactionAndVoiceBridgeScript = #"""
    (function() {
      if (window.__organizaInteractionVoiceInstalled) return;
      window.__organizaInteractionVoiceInstalled = true;

      const styleId = 'organiza-interaction-voice-style';
      function ensureStyle() {
        if (document.getElementById(styleId)) return;
        const style = document.createElement('style');
        style.id = styleId;
        style.textContent = `
          .organiza-voice-btn {
            display: inline-flex;
            align-items: center;
            gap: 4px;
            margin-left: 6px;
            padding: 2px 7px;
            border-radius: 6px;
            border: 1px solid rgba(255, 255, 255, 0.14);
            background: rgba(24, 26, 30, 0.82);
            color: #d1d1d6;
            font-size: 10.5px;
            font-weight: 500;
            line-height: 15px;
            cursor: pointer;
            transition: background 0.14s ease, color 0.14s ease;
            vertical-align: middle;
          }
          .organiza-voice-btn:hover {
            background: rgba(48, 209, 88, 0.20);
            border-color: rgba(48, 209, 88, 0.45);
            color: #ffffff;
          }
        `;
        (document.head || document.documentElement).appendChild(style);
      }
      ensureStyle();

      // 1) Single-click chat switch normalizer
      let lastPointerRow = null;
      let lastPointerAt = 0;

      function currentActiveHeaderTitle() {
        const node = document.querySelector('#main header span[title], #main header [dir="auto"], #main header h1');
        return node ? (node.getAttribute('title') || node.textContent || '').trim().toLowerCase() : '';
      }

      function rowTitleText(row) {
        if (!row) return '';
        const node = row.querySelector('span[title], [dir="auto"][title]');
        return node ? (node.getAttribute('title') || node.textContent || '').trim().toLowerCase() : '';
      }

      document.addEventListener('pointerdown', function(ev) {
        try {
          if (ev.button !== 0) return;
          const row = ev.target && ev.target.closest
            ? ev.target.closest('#pane-side [role="row"], #pane-side [data-testid="cell-frame-container"], #pane-side [role="listitem"]')
            : null;
          if (!row) return;

          if (!document.hasFocus()) {
            try { window.focus(); } catch (e) {}
          }

          const targetTitle = rowTitleText(row);
          const beforeHeader = currentActiveHeaderTitle();
          if (!targetTitle || targetTitle === beforeHeader) return;

          const now = Date.now();
          if (lastPointerRow === row && now - lastPointerAt < 350) return;
          lastPointerRow = row;
          lastPointerAt = now;

          setTimeout(function() {
            try {
              const afterHeader = currentActiveHeaderTitle();
              if (afterHeader !== beforeHeader && afterHeader.includes(targetTitle)) return;
              if (afterHeader === targetTitle) return;
              const clickTarget = row.querySelector('[data-testid="cell-frame-container"], [role="gridcell"], [tabindex]') || row;
              clickTarget.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true, view: window }));
              clickTarget.dispatchEvent(new MouseEvent('mouseup', { bubbles: true, cancelable: true, view: window }));
              clickTarget.click();
            } catch (e) {}
          }, 115);
        } catch (e) {}
      }, true);

      // 2) Voice note capture & transcription bridge
      function arrayBufferToBase64(buffer) {
        const bytes = new Uint8Array(buffer);
        const chunkSize = 0x4000;
        let binary = '';
        for (let i = 0; i < bytes.length; i += chunkSize) {
          const chunk = bytes.subarray(i, i + chunkSize);
          binary += String.fromCharCode.apply(null, chunk);
        }
        return btoa(binary);
      }

      function getCurrentChatName() {
        const node = document.querySelector('#main header span[title], #main header [dir="auto"]');
        return node ? (node.getAttribute('title') || node.textContent || '').trim() : '';
      }

      async function sendAudioSourceForTranscription(src, mimeHint, isAuto) {
        try {
          if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaVoiceAudio) {
            return false;
          }
          let buf = null;
          let mimeType = mimeHint || 'audio/ogg';
          if (src && (src.startsWith('blob:') || src.startsWith('data:') || src.startsWith('https:'))) {
            const resp = await fetch(src);
            if (resp.ok) {
              const ct = resp.headers.get('content-type') || '';
              if (ct) mimeType = ct;
              buf = await resp.arrayBuffer();
            }
          }
          if ((!buf || buf.byteLength === 0) && Array.isArray(window.__organizaRecentAudioBlobs) && window.__organizaRecentAudioBlobs.length > 0) {
            const latest = window.__organizaRecentAudioBlobs[window.__organizaRecentAudioBlobs.length - 1];
            buf = await latest.blob.arrayBuffer();
            mimeType = latest.type || mimeType;
          }
          if (!buf || buf.byteLength < 64 || buf.byteLength > 20 * 1024 * 1024) {
            return false;
          }
          const base64 = arrayBufferToBase64(buf);
          window.webkit.messageHandlers.organizaVoiceAudio.postMessage({
            base64: base64,
            mimeType: mimeType,
            chatTitle: getCurrentChatName(),
            auto: Boolean(isAuto)
          });
          return true;
        } catch (e) {
          return false;
        }
      }

      const autoTranscribedUrls = new Set();

      document.addEventListener('play', function(ev) {
        try {
          const media = ev.target;
          if (!media || (media.tagName !== 'AUDIO' && media.tagName !== 'VIDEO')) return;
          const src = media.currentSrc || media.src || '';
          if (!src) return;
          const metaMap = window.__organizaBlobMetaMap;
          const meta = metaMap && metaMap.get ? metaMap.get(src) : null;
          const mime = (meta && meta.type) || (media.tagName === 'AUDIO' ? 'audio/ogg' : '');
          const isVoiceElement = media.tagName === 'AUDIO' ||
            Boolean(media.closest && media.closest('[data-testid="ptt-player"], [data-testid="audio-player"]')) ||
            (mime && mime.includes('audio'));
          if (!isVoiceElement) return;

          window.__organizaLastVoiceNote = {
            src: src,
            mimeType: mime || 'audio/ogg',
            capturedAt: Date.now()
          };

          if (window.__organizaAutoTranscribeEnabled && !autoTranscribedUrls.has(src)) {
            autoTranscribedUrls.add(src);
            if (autoTranscribedUrls.size > 40) {
              autoTranscribedUrls.delete(autoTranscribedUrls.values().next().value);
            }
            sendAudioSourceForTranscription(src, mime || 'audio/ogg', true);
          }
        } catch (e) {}
      }, true);

      window.__organizaCaptureLastVoiceNote = function() {
        const last = window.__organizaLastVoiceNote;
        if (last && last.src) {
          sendAudioSourceForTranscription(last.src, last.mimeType, false);
          return true;
        }
        const audios = document.querySelectorAll('audio[src]');
        if (audios.length > 0) {
          const el = audios[audios.length - 1];
          const src = el.currentSrc || el.src || '';
          if (src) {
            sendAudioSourceForTranscription(src, 'audio/ogg', false);
            return true;
          }
        }
        if (Array.isArray(window.__organizaRecentAudioBlobs) && window.__organizaRecentAudioBlobs.length > 0) {
          const latest = window.__organizaRecentAudioBlobs[window.__organizaRecentAudioBlobs.length - 1];
          sendAudioSourceForTranscription(latest.url, latest.type, false);
          return true;
        }
        return false;
      };

      function findVoicePlayButton(container) {
        return container.querySelector(
          'button[aria-label*="Reproducir" i], button[aria-label*="Play" i], span[data-icon="audio-play"], span[data-icon="ptt-play"], [data-testid="audio-play"], [data-testid="ptt-play"], button'
        );
      }

      function isVoiceBubble(bubble) {
        if (!bubble || bubble.querySelector('video')) return false;
        if (bubble.querySelector('[data-testid="ptt-player"], [data-testid="audio-player"], audio')) return true;
        if (bubble.querySelector('span[data-icon="audio-play"], span[data-icon="ptt-play"], span[data-icon="audio-pause"], span[data-icon="ptt-pause"], [data-testid="audio-play"], [data-testid="ptt-play"]')) return true;
        if (bubble.querySelector('button[aria-label*="mensaje de voz" i], button[aria-label*="voice message" i], button[aria-label*="audio" i]')) return true;
        if (bubble.querySelector('[role="slider"][aria-label*="audio" i], [role="slider"][aria-label*="voz" i], [role="slider"][aria-label*="voice" i], [role="slider"][aria-label*="reproducci" i], [role="slider"][aria-label*="playback" i]')) return true;
        return false;
      }

      function injectVoiceButtons() {
        try {
          ensureStyle();
          const bubbles = document.querySelectorAll('#main [data-id], #main [data-testid="msg-container"], #main .message-in, #main .message-out');
          for (let i = 0; i < bubbles.length; i++) {
            const bubble = bubbles[i];
            if (!isVoiceBubble(bubble)) continue;
            if (bubble.querySelector('.organiza-voice-btn')) continue;

            const hostTarget =
              bubble.querySelector('[data-testid="ptt-player"], [data-testid="audio-player"]') ||
              (bubble.querySelector('[role="slider"]') && bubble.querySelector('[role="slider"]').parentElement && bubble.querySelector('[role="slider"]').parentElement.parentElement) ||
              bubble.querySelector('.copyable-text') ||
              bubble.firstElementChild ||
              bubble;

            if (!hostTarget || hostTarget.querySelector('.organiza-voice-btn')) continue;

            const btn = document.createElement('button');
            btn.type = 'button';
            btn.className = 'organiza-voice-btn';
            btn.textContent = 'Transcribir';
            btn.title = 'Transcribir nota de voz';
            btn.addEventListener('click', function(e) {
              e.preventDefault();
              e.stopPropagation();
              const audioEl = bubble.querySelector('audio');
              const src = audioEl ? (audioEl.currentSrc || audioEl.src || '') : '';
              if (src) {
                sendAudioSourceForTranscription(src, 'audio/ogg', false);
                return;
              }
              const playBtn = findVoicePlayButton(bubble);
              if (playBtn) {
                const clickable = playBtn.closest('button, [role="button"]') || playBtn;
                clickable.click();
                setTimeout(function() {
                  const el = bubble.querySelector('audio') || document.querySelector('audio[src^="blob:"]');
                  if (el && (el.currentSrc || el.src)) {
                    try { el.pause(); } catch (err) {}
                    sendAudioSourceForTranscription(el.currentSrc || el.src, 'audio/ogg', false);
                  } else {
                    window.__organizaCaptureLastVoiceNote();
                  }
                }, 360);
              } else {
                window.__organizaCaptureLastVoiceNote();
              }
            });
            hostTarget.appendChild(btn);
          }
        } catch (e) {}
      }

      let voiceScanPending = false;
      const voiceObserver = new MutationObserver(function() {
        if (voiceScanPending) return;
        voiceScanPending = true;
        requestAnimationFrame(function() {
          voiceScanPending = false;
          injectVoiceButtons();
        });
      });
      voiceObserver.observe(document.documentElement, { childList: true, subtree: true });
      injectVoiceButtons();
    })();
    """#

    // MARK: - WKScriptMessageHandler

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated {
            guard let dict = message.body as? [String: Any] else { return }
            if message.name == "organizaNotify" {
                let title = (dict["title"] as? String) ?? ""
                let body = (dict["body"] as? String) ?? ""
                self.onWebNotification?(self.tab, title, body)
            } else if message.name == "organizaDownload" {
                let rawFilename = (dict["filename"] as? String) ?? "archivo"
                let base64 = (dict["base64"] as? String) ?? ""
                self.saveInlineDownload(suggestedFilename: rawFilename, base64: base64)
            } else if message.name == "organizaPendingPdf" {
                self.pendingPdfPreviewUntil = Date().addingTimeInterval(15)
            } else if message.name == "organizaPdfPreview" {
                self.pendingPdfPreviewUntil = nil
                let rawFilename = ((dict["filename"] as? String) ?? "Documento.pdf").trimmingCharacters(in: .whitespacesAndNewlines)
                let base64 = (dict["base64"] as? String) ?? ""
                if let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters), !data.isEmpty {
                    let safeName = rawFilename.isEmpty ? "Documento.pdf" : (rawFilename.lowercased().hasSuffix(".pdf") ? rawFilename : "\(rawFilename).pdf")
                    self.pdfPreviewPayload = PDFPreviewPayload(filename: safeName, data: data)
                }
            } else if message.name == "organizaVoiceAudio" {
                let base64 = (dict["base64"] as? String) ?? ""
                let mimeType = (dict["mimeType"] as? String) ?? "audio/ogg"
                let chatTitle = (dict["chatTitle"] as? String) ?? ""
                let isAuto = (dict["auto"] as? Bool) ?? false
                if let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters), !data.isEmpty {
                    self.onVoiceAudioCaptured?(self.tab, data, mimeType, chatTitle, isAuto)
                }
            }
        }
    }

    private func saveInlineDownload(suggestedFilename: String, base64: String) {
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters), !data.isEmpty else {
            return
        }
        let destination = Self.uniqueDownloadDestination(suggestedFilename: suggestedFilename)
        do {
            try data.write(to: destination, options: .atomic)
            recordCompletedDownload(url: destination)
        } catch {
            showDownloadToast(
                WebDownloadToast(
                    filename: destination.lastPathComponent,
                    destinationURL: destination,
                    isCompleted: false,
                    errorMessage: error.localizedDescription
                )
            )
        }
    }

    private func recordCompletedDownload(url: URL) {
        onDownloadRecorded?(tab, url)
        showDownloadToast(
            WebDownloadToast(
                filename: url.lastPathComponent,
                destinationURL: url,
                isCompleted: true,
                errorMessage: nil
            )
        )
    }

    private func showDownloadToast(_ toast: WebDownloadToast) {
        downloadToast = toast
        downloadToastDismissTask?.cancel()
        downloadToastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard !Task.isCancelled else { return }
            self?.downloadToast = nil
        }
    }

    func dismissDownloadToast() {
        downloadToastDismissTask?.cancel()
        downloadToast = nil
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        if let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(),
           scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" && scheme != "file" && scheme != "javascript" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        let mime = navigationResponse.response.mimeType?.lowercased() ?? ""
        if !navigationResponse.isForMainFrame && mime == "application/pdf" {
            decisionHandler(.download)
            return
        }
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
        if webView === self.popupWebView {
            self.popupWebView = nil
        }
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
        let mime = navigationResponse.response.mimeType?.lowercased() ?? ""
        if !navigationResponse.isForMainFrame && mime == "application/pdf" {
            pdfPreviewDownloadIDs.insert(ObjectIdentifier(download))
        }
        if webView === self.popupWebView {
            self.popupWebView = nil
        }
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loadErrorMessage = nil
        isLoading = true
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let key = ObjectIdentifier(webView)
        if hiddenDownloadPopups[key] != nil {
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 800_000_000)
                guard let self else { return }
                if let hidden = self.hiddenDownloadPopups.removeValue(forKey: key),
                   let url = hidden.url,
                   url.absoluteString != "about:blank" {
                    self.popupWebView = hidden
                }
            }
            return
        }
        guard webView === self.webView else { return }
        isLoading = false
        loadErrorMessage = nil
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        if let url = webView.url?.absoluteString, url != "about:blank" {
            currentURLString = url
        }
        parseUnreadFromTitle(webView.title ?? "")
        applyPrivacyAndDndStateToPage()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        guard webView === self.webView else { return }
        isLoading = false
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        if webView.url == nil || webView.url?.absoluteString == "about:blank" {
            loadErrorMessage = error.localizedDescription
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        guard webView === self.webView else { return }
        isLoading = false
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        loadErrorMessage = error.localizedDescription
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        if webView === self.webView {
            if hasStartedInitialLoad {
                reload()
            }
        } else if webView === self.popupWebView {
            popupWebView = nil
        }
    }

    // MARK: - WKDownloadDelegate

    nonisolated func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let destination = Self.uniqueDownloadDestination(suggestedFilename: suggestedFilename)
        let key = ObjectIdentifier(download)
        let toast = WebDownloadToast(
            filename: destination.lastPathComponent,
            destinationURL: destination,
            isCompleted: false,
            errorMessage: nil
        )
        Task { @MainActor in
            self.downloadDestinations[key] = destination
            self.showDownloadToast(toast)
        }
        completionHandler(destination)
    }

    nonisolated func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        Task { @MainActor in
            if let url = self.downloadDestinations.removeValue(forKey: key) {
                let isSubframePdfPreview = self.pdfPreviewDownloadIDs.remove(key) != nil
                let isPendingFallbackPdf = (self.pendingPdfPreviewUntil.map { Date() < $0 } ?? false) && url.pathExtension.lowercased() == "pdf"
                if (isSubframePdfPreview || isPendingFallbackPdf), let data = try? Data(contentsOf: url), !data.isEmpty {
                    self.pendingPdfPreviewUntil = nil
                    self.pdfPreviewPayload = PDFPreviewPayload(filename: url.lastPathComponent, data: data)
                }
                self.recordCompletedDownload(url: url)
            }
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let message = error.localizedDescription
        let key = ObjectIdentifier(download)
        Task { @MainActor in
            self.pdfPreviewDownloadIDs.remove(key)
            if let url = self.downloadDestinations.removeValue(forKey: key) {
                self.showDownloadToast(
                    WebDownloadToast(
                        filename: url.lastPathComponent,
                        destinationURL: url,
                        isCompleted: false,
                        errorMessage: message
                    )
                )
            }
        }
    }

    nonisolated static func uniqueDownloadDestination(suggestedFilename: String) -> URL {
        let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)
        let rawName = suggestedFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitized = rawName.replacingOccurrences(of: "/", with: "-")
        let safeName = sanitized.isEmpty ? "archivo" : sanitized
        var destination = downloadsDir.appendingPathComponent(safeName)
        let ext = destination.pathExtension
        let stem = destination.deletingPathExtension().lastPathComponent
        var counter = 1
        while FileManager.default.fileExists(atPath: destination.path) {
            let numbered = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
            destination = downloadsDir.appendingPathComponent(numbered)
            counter += 1
        }
        return destination
    }

    // MARK: - WKUIDelegate

    private func isLikelyDownloadURL(_ url: URL) -> Bool {
        let lower = url.absoluteString.lowercased()
        let pathLower = url.path.lowercased()
        if lower.contains("download.aspx") ||
            lower.contains("export=download") ||
            lower.contains("response-content-disposition") ||
            lower.contains("content-disposition=attachment") ||
            lower.contains("/download") ||
            lower.contains("download=1") ||
            lower.contains("download=true") {
            return true
        }
        let downloadExtensions = [
            ".pdf", ".xlsx", ".xls", ".csv", ".docx", ".doc", ".pptx", ".ppt",
            ".zip", ".rar", ".7z", ".dmg", ".pkg", ".txt", ".json", ".xml"
        ]
        return downloadExtensions.contains { pathLower.hasSuffix($0) }
    }

    private func shouldKeepPopupInApp(url: URL?) -> Bool {
        guard let url else { return true }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "about" || scheme == "javascript" || scheme.isEmpty {
            return true
        }
        if isLikelyDownloadURL(url) {
            return true
        }
        let host = url.host?.lowercased() ?? ""
        let initialHost = URL(string: initialURLString)?.host?.lowercased() ?? ""
        if !initialHost.isEmpty && (host == initialHost || host.hasSuffix("." + initialHost)) {
            return true
        }
        return
            host.contains("whatsapp.com") ||
            host.contains("whatsapp.net") ||
            host.contains("fbcdn.net") ||
            host.contains("accounts.google.com") ||
            host.contains("googleusercontent.com") ||
            host.contains("appleid.apple.com") ||
            host.contains("idmsa.apple.com") ||
            host.contains("s3.amazonaws.com")
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.shouldPerformDownload {
            webView.startDownload(using: navigationAction.request) { [weak self] download in
                guard let self else { return }
                download.delegate = self
            }
            return nil
        }

        if let url = navigationAction.request.url {
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "blob" || scheme == "data" {
                let escaped = url.absoluteString
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                webView.evaluateJavaScript("window.__organizaDownloadBlobURL && window.__organizaDownloadBlobURL(\"\(escaped)\", \"archivo\");")
                return nil
            }

            if !shouldKeepPopupInApp(url: url) {
                if (scheme == "http" || scheme == "https"), let onOpenExternalURL {
                    onOpenExternalURL(url)
                } else {
                    NSWorkspace.shared.open(url)
                }
                return nil
            }
        }

        let popup = OrganizaWKWebView(frame: .zero, configuration: configuration)
        popup.customUserAgent = webView.customUserAgent
        popup.allowsBackForwardNavigationGestures = true
        popup.navigationDelegate = self
        popup.uiDelegate = self
        if let url = navigationAction.request.url, isLikelyDownloadURL(url) {
            hiddenDownloadPopups[ObjectIdentifier(popup)] = popup
        } else {
            self.popupWebView = popup
        }
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        if webView === popupWebView {
            popupWebView = nil
        }
    }

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping ([URL]?) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        panel.begin { response in
            completionHandler(response == .OK ? panel.urls : nil)
        }
    }

    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.grant)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? tab.defaultTitle : frame.securityOrigin.host
        alert.informativeText = message
        alert.addButton(withTitle: "Aceptar")
        alert.runModal()
        completionHandler()
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? tab.defaultTitle : frame.securityOrigin.host
        alert.informativeText = message
        alert.addButton(withTitle: "Aceptar")
        alert.addButton(withTitle: "Cancelar")
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? tab.defaultTitle : frame.securityOrigin.host
        alert.informativeText = prompt
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        input.stringValue = defaultText ?? ""
        alert.accessoryView = input
        alert.addButton(withTitle: "Aceptar")
        alert.addButton(withTitle: "Cancelar")
        if alert.runModal() == .alertFirstButtonReturn {
            completionHandler(input.stringValue)
        } else {
            completionHandler(nil)
        }
    }
}

final class WebViewHostContainerView: NSView {
    weak var hostedWebView: WKWebView?
    var shouldShowWebView: Bool = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func attach(_ webView: WKWebView, isVisible: Bool) {
        hostedWebView = webView
        shouldShowWebView = isVisible

        if webView.superview !== self {
            webView.removeFromSuperview()
            webView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(webView)
            NSLayoutConstraint.activate([
                webView.leadingAnchor.constraint(equalTo: leadingAnchor),
                webView.trailingAnchor.constraint(equalTo: trailingAnchor),
                webView.topAnchor.constraint(equalTo: topAnchor),
                webView.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
        }

        if webView.isHidden == isVisible {
            webView.isHidden = !isVisible
        }

        if isVisible && window != nil {
            needsLayout = true
            layoutSubtreeIfNeeded()
            ensureWebViewFirstResponder(webView)
        }
    }

    private func ensureWebViewFirstResponder(_ webView: WKWebView) {
        if let window = self.window,
           shouldShowWebView,
           window.isKeyWindow,
           window.attachedSheet == nil {
            let responderView = window.firstResponder as? NSView
            let alreadyFocused = responderView === webView || (responderView?.isDescendant(of: webView) == true)
            if !alreadyFocused {
                window.makeFirstResponder(webView)
            }
        }
        DispatchQueue.main.async { [weak self, weak webView] in
            guard let self, let webView,
                  self.shouldShowWebView,
                  let window = self.window,
                  window.isKeyWindow,
                  window.attachedSheet == nil else { return }
            let responderView = window.firstResponder as? NSView
            let alreadyFocused = responderView === webView || (responderView?.isDescendant(of: webView) == true)
            if !alreadyFocused {
                window.makeFirstResponder(webView)
                webView.evaluateJavaScript("window.focus && window.focus();", completionHandler: nil)
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, let webView = hostedWebView {
            attach(webView, isVisible: shouldShowWebView)
        }
    }
}

struct IsolatedWKWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView
    var isVisible: Bool = true
    var refreshNonce: Int = 0

    func makeNSView(context: Context) -> WebViewHostContainerView {
        let container = WebViewHostContainerView()
        container.attach(webView, isVisible: isVisible)
        return container
    }

    func updateNSView(_ nsView: WebViewHostContainerView, context: Context) {
        _ = refreshNonce
        nsView.attach(webView, isVisible: isVisible)
    }

    static func dismantleNSView(_ nsView: WebViewHostContainerView, coordinator: ()) {
        if let webView = nsView.hostedWebView, webView.superview === nsView {
            webView.removeFromSuperview()
        }
    }
}

struct WebPopupSheetView: View {
    let popupWebView: WKWebView
    let title: String
    let onOpenInBrowser: (URL) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                if let host = popupWebView.url?.host, !host.isEmpty {
                    Text(host)
                        .font(.system(size: 11))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                if let url = popupWebView.url,
                   let scheme = url.scheme?.lowercased(),
                   scheme == "http" || scheme == "https" {
                    Button {
                        onOpenInBrowser(url)
                        onClose()
                    } label: {
                        Text("Abrir en navegador externo")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button {
                    popupWebView.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Recargar ventana")

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Cerrar ventana")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            IsolatedWKWebViewRepresentable(webView: popupWebView, isVisible: true)
        }
        .frame(minWidth: 780, minHeight: 580)
        .background(OrganizaTheme.canvasBg)
    }
}

struct WebWorkspaceContainer: View {
    @ObservedObject var controller: IsolatedWebController
    let title: String
    let configuredURL: String
    let sessionUUID: UUID
    let isConfigurableURL: Bool
    let isActive: Bool
    let refreshNonce: Int
    let onUpdateConfiguredURL: (String) -> Void

    init(
        controller: IsolatedWebController,
        title: String,
        configuredURL: String,
        sessionUUID: UUID,
        isConfigurableURL: Bool,
        isActive: Bool = true,
        refreshNonce: Int = 0,
        onUpdateConfiguredURL: @escaping (String) -> Void
    ) {
        self.controller = controller
        self.title = title
        self.configuredURL = configuredURL
        self.sessionUUID = sessionUUID
        self.isConfigurableURL = isConfigurableURL
        self.isActive = isActive
        self.refreshNonce = refreshNonce
        self.onUpdateConfiguredURL = onUpdateConfiguredURL
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack(alignment: .top) {
                IsolatedWKWebViewRepresentable(
                    webView: controller.webView,
                    isVisible: isActive,
                    refreshNonce: refreshNonce
                )
                    .onAppear {
                        if isActive {
                            controller.ensureLoaded()
                        }
                    }
                    .onChange(of: isActive) { _, active in
                        if active {
                            controller.ensureLoaded()
                        }
                    }
                    .onChange(of: configuredURL) { _, newValue in
                        if isConfigurableURL {
                            controller.updateConfiguredURLIfNeeded(newValue)
                        }
                    }

                if controller.isLoading && controller.estimatedProgress < 1.0 {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(OrganizaTheme.primaryBlue)
                            .frame(width: max(24, geo.size.width * controller.estimatedProgress), height: 2.5)
                            .animation(.easeOut(duration: 0.16), value: controller.estimatedProgress)
                    }
                    .frame(height: 2.5)
                    .allowsHitTesting(false)
                }

                if let errorMsg = controller.loadErrorMessage {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 28))
                            .foregroundStyle(OrganizaTheme.textSecondary)

                        Text("No se pudo cargar \(title)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        Text(errorMsg)
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)

                        HStack(spacing: 10) {
                            Button("Reintentar") {
                                controller.reload()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(OrganizaTheme.primaryBlue)

                            if let url = URL(string: controller.currentURLString),
                               let scheme = url.scheme?.lowercased(),
                               scheme == "http" || scheme == "https" {
                                Button("Abrir en navegador externo") {
                                    controller.onOpenExternalURL?(url)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(OrganizaTheme.canvasBg.opacity(0.96))
                }
            }

            if let toast = controller.downloadToast {
                HStack(spacing: 10) {
                    Image(systemName: toast.errorMessage != nil ? "exclamationmark.triangle.fill" : (toast.isCompleted ? "checkmark.circle.fill" : "arrow.down.circle.fill"))
                        .font(.system(size: 15))
                        .foregroundStyle(toast.errorMessage != nil ? Color.red : (toast.isCompleted ? Color.green : Color.blue))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(toast.filename)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .lineLimit(1)

                        Text(toast.errorMessage ?? (toast.isCompleted ? "Guardado en Descargas" : "Descargando archivo…"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(toast.errorMessage != nil ? Color.red : OrganizaTheme.textSecondary)
                            .lineLimit(1)
                    }

                    if toast.isCompleted {
                        Button("Abrir") {
                            NSWorkspace.shared.open(toast.destinationURL)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OrganizaTheme.primaryBlue)
                        .controlSize(.small)

                        Button("Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([toast.destinationURL])
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        controller.dismissDownloadToast()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(OrganizaTheme.borderStrong, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.45), radius: 16, y: 6)
                .padding(16)
            }
        }
        .sheet(
            isPresented: Binding(
                get: { isActive && controller.popupWebView != nil },
                set: { presented in
                    if !presented {
                        controller.closePopup()
                    }
                }
            )
        ) {
            if let popup = controller.popupWebView {
                WebPopupSheetView(
                    popupWebView: popup,
                    title: title,
                    onOpenInBrowser: { url in
                        controller.onOpenExternalURL?(url)
                    },
                    onClose: {
                        controller.closePopup()
                    }
                )
            }
        }
        .sheet(
            item: Binding(
                get: { isActive ? controller.pdfPreviewPayload : nil },
                set: { payload in
                    if payload == nil {
                        controller.closePdfPreview()
                    }
                }
            )
        ) { payload in
            PDFPreviewSheet(
                payload: payload,
                onSaveToDownloads: { filename, data in
                    controller.savePdfToDownloads(filename: filename, data: data)
                },
                onClose: {
                    controller.closePdfPreview()
                }
            )
        }
    }
}

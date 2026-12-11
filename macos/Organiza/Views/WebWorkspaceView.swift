import SwiftUI
import WebKit
import AppKit
import UniformTypeIdentifiers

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

struct PreparedDropFile: Sendable {
    let filename: String
    let mimeType: String
    let data: Data
}

struct PreparedDropPayload: Sendable {
    let files: [PreparedDropFile]
    let fileURLs: [URL]
    let tempDir: URL?
}

final class OrganizaWKWebView: WKWebView {
    var onFileDragStateChanged: (@MainActor (Bool, [String]) -> Void)?
    var onPreparedFilesDropped: (@MainActor (PreparedDropPayload, String?) -> Void)?
    var onDragInteractionFocus: (@MainActor () -> Void)?

    private var isHandlingFileDrag = false
    private var didInterceptCurrentDrag = false
    private static let maxTotalDropBytes = 80 * 1024 * 1024

    private static let requiredFileDragTypes: [NSPasteboard.PasteboardType] = {
        var types: [NSPasteboard.PasteboardType] = [
            .fileURL,
            NSPasteboard.PasteboardType("NSFilenamesPboardType")
        ]
        for promised in NSFilePromiseReceiver.readableDraggedTypes {
            let type = NSPasteboard.PasteboardType(promised)
            if !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }()

    override func registerForDraggedTypes(_ newTypes: [NSPasteboard.PasteboardType]) {
        var merged = newTypes
        for required in Self.requiredFileDragTypes where !merged.contains(required) {
            merged.append(required)
        }
        super.registerForDraggedTypes(merged)
    }

    override func unregisterDraggedTypes() {
        super.unregisterDraggedTypes()
        super.registerForDraggedTypes(Self.requiredFileDragTypes)
    }

    func ensureFileDragTypesRegistered() {
        registerForDraggedTypes(registeredDraggedTypes)
        stripFileDragTypesFromSubviews()
    }

    private func stripFileDragTypesFromSubviews() {
        let forbidden = Set(Self.requiredFileDragTypes)
        func walk(_ view: NSView, depth: Int) {
            guard depth <= 5 else { return }
            for subview in view.subviews {
                let current = subview.registeredDraggedTypes
                if current.contains(where: { forbidden.contains($0) }) {
                    let filtered = current.filter { !forbidden.contains($0) }
                    if filtered.isEmpty {
                        subview.unregisterDraggedTypes()
                    } else {
                        subview.registerForDraggedTypes(filtered)
                    }
                }
                walk(subview, depth: depth + 1)
            }
        }
        walk(self, depth: 0)
    }

    override func layout() {
        super.layout()
        stripFileDragTypesFromSubviews()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            ensureFileDragTypesRegistered()
        }
    }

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

    private static func containsDraggedFiles(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        if pb.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
            return true
        }
        if pb.types?.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType")) == true {
            return true
        }
        if pb.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil) {
            return true
        }
        return false
    }

    private static func previewFileNames(from sender: NSDraggingInfo) -> [String] {
        let pb = sender.draggingPasteboard
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return urls.map { $0.lastPathComponent }.filter { !$0.isEmpty }
        }
        if let paths = pb.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String],
           !paths.isEmpty {
            return paths.map { URL(fileURLWithPath: $0).lastPathComponent }.filter { !$0.isEmpty }
        }
        if pb.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil) {
            return ["Archivo"]
        }
        return []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isHidden else { return [] }
        if Self.containsDraggedFiles(sender) {
            isHandlingFileDrag = true
            didInterceptCurrentDrag = true
            onFileDragStateChanged?(true, Self.previewFileNames(from: sender))
            return .copy
        }
        isHandlingFileDrag = false
        didInterceptCurrentDrag = false
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isHidden else { return [] }
        if isHandlingFileDrag || Self.containsDraggedFiles(sender) {
            if !isHandlingFileDrag {
                isHandlingFileDrag = true
                didInterceptCurrentDrag = true
                onFileDragStateChanged?(true, Self.previewFileNames(from: sender))
            }
            return .copy
        }
        return super.draggingUpdated(sender)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        if isHandlingFileDrag || didInterceptCurrentDrag {
            if let sender {
                let loc = convert(sender.draggingLocation, from: nil)
                if bounds.insetBy(dx: 2, dy: 2).contains(loc) {
                    return
                }
            }
            isHandlingFileDrag = false
            onFileDragStateChanged?(false, [])
            return
        }
        super.draggingExited(sender)
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        if didInterceptCurrentDrag || isHandlingFileDrag {
            isHandlingFileDrag = false
            didInterceptCurrentDrag = false
            onFileDragStateChanged?(false, [])
            ensureFileDragTypesRegistered()
            return
        }
        super.draggingEnded(sender)
        ensureFileDragTypesRegistered()
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if isHandlingFileDrag || didInterceptCurrentDrag || Self.containsDraggedFiles(sender) {
            isHandlingFileDrag = true
            didInterceptCurrentDrag = true
            return true
        }
        return super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard isHandlingFileDrag || didInterceptCurrentDrag || Self.containsDraggedFiles(sender) else {
            didInterceptCurrentDrag = false
            return super.performDragOperation(sender)
        }

        isHandlingFileDrag = false
        didInterceptCurrentDrag = true
        onFileDragStateChanged?(false, [])
        onDragInteractionFocus?()

        let pb = sender.draggingPasteboard
        var fileURLs: [URL] = []
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            fileURLs.append(contentsOf: urls)
        }
        if fileURLs.isEmpty,
           let paths = pb.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            fileURLs.append(contentsOf: paths.map { URL(fileURLWithPath: $0) })
        }

        var deduplicatedURLs: [URL] = []
        var seenPaths: Set<String> = []
        for url in fileURLs {
            let standardized = url.standardizedFileURL
            if seenPaths.insert(standardized.path).inserted {
                deduplicatedURLs.append(standardized)
            }
        }

        if !deduplicatedURLs.isEmpty {
            let callback = onPreparedFilesDropped
            DispatchQueue.global(qos: .userInitiated).async {
                let (files, validURLs, errMsg) = Self.readDropFiles(from: deduplicatedURLs)
                let payload = PreparedDropPayload(files: files, fileURLs: validURLs, tempDir: nil)
                Task { @MainActor in
                    callback?(payload, errMsg)
                }
            }
            return true
        }

        if let receivers = pb.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver],
           !receivers.isEmpty {
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("OrganizaDrop-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            } catch {
                let emptyPayload = PreparedDropPayload(files: [], fileURLs: [], tempDir: nil)
                onPreparedFilesDropped?(emptyPayload, "No se pudo preparar el archivo arrastrado.")
                return false
            }

            let opQueue = OperationQueue()
            opQueue.qualityOfService = .userInitiated
            let group = DispatchGroup()
            let lock = NSLock()
            var promisedURLs: [URL] = []
            var promiseErrors: [String] = []

            for receiver in receivers {
                group.enter()
                receiver.receivePromisedFiles(atDestination: tempDir, options: [:], operationQueue: opQueue) { url, error in
                    lock.lock()
                    if let error {
                        promiseErrors.append(error.localizedDescription)
                    } else {
                        promisedURLs.append(url)
                    }
                    lock.unlock()
                    group.leave()
                }
            }

            let callback = onPreparedFilesDropped
            group.notify(queue: DispatchQueue.global(qos: .userInitiated)) {
                let (files, validURLs, readErr) = Self.readDropFiles(from: promisedURLs)
                let finalError = readErr ?? (files.isEmpty ? (promiseErrors.first ?? "No se pudo leer el archivo arrastrado.") : nil)
                let payload = PreparedDropPayload(files: files, fileURLs: validURLs, tempDir: tempDir)
                Task { @MainActor in
                    callback?(payload, finalError)
                }
            }
            return true
        }

        return false
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        if didInterceptCurrentDrag || isHandlingFileDrag {
            isHandlingFileDrag = false
            onFileDragStateChanged?(false, [])
            return
        }
        super.concludeDragOperation(sender)
    }

    nonisolated private static func readDropFiles(from urls: [URL]) -> ([PreparedDropFile], [URL], String?) {
        var prepared: [PreparedDropFile] = []
        var validURLs: [URL] = []
        var totalBytes = 0
        var sawDirectoryOnly = false
        var lastReadError: String?

        for rawURL in urls {
            let url = rawURL.resolvingSymlinksInPath()
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey])
            if values?.isDirectory == true && values?.isPackage != true {
                sawDirectoryOnly = true
                continue
            }

            if let size = values?.fileSize, size > maxTotalDropBytes {
                return ([], [], "El archivo \"\(url.lastPathComponent)\" supera 80 MB; adjúntalo usando el botón + del chat.")
            }

            var loadedData: Data?
            var coordinationError: NSError?
            var readFailure: Error?
            let coordinator = NSFileCoordinator(filePresenter: nil)
            coordinator.coordinate(readingItemAt: url, options: [.withoutChanges], error: &coordinationError) { safeURL in
                do {
                    loadedData = try Data(contentsOf: safeURL, options: .mappedIfSafe)
                } catch {
                    readFailure = error
                }
            }

            if loadedData == nil {
                loadedData = try? Data(contentsOf: url, options: .mappedIfSafe)
            }

            guard let data = loadedData else {
                lastReadError = (readFailure ?? coordinationError)?.localizedDescription
                    ?? "No se pudo leer \"\(url.lastPathComponent)\"."
                continue
            }

            if data.isEmpty {
                lastReadError = "El archivo \"\(url.lastPathComponent)\" está vacío."
                continue
            }

            totalBytes += data.count
            if totalBytes > maxTotalDropBytes {
                return ([], [], "Los archivos superan 80 MB en total; adjúntalos desde el botón + del chat.")
            }

            let ext = url.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
            let mimeType = (!ext.isEmpty ? UTType(filenameExtension: ext)?.preferredMIMEType : nil) ?? "application/octet-stream"
            let filename = url.lastPathComponent.isEmpty ? "archivo" : url.lastPathComponent

            prepared.append(PreparedDropFile(filename: filename, mimeType: mimeType, data: data))
            validURLs.append(url)
        }

        if prepared.isEmpty {
            if sawDirectoryOnly && lastReadError == nil {
                return ([], [], "No se pueden enviar carpetas directamente; comprímela en .zip primero.")
            }
            return ([], [], lastReadError ?? "No se pudo cargar el archivo arrastrado.")
        }

        return (prepared, validURLs, nil)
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
    @Published var isFileDragHovering = false
    @Published var draggedFileNames: [String] = []
    @Published var isPreparingDroppedFiles = false
    @Published var fileDropErrorMessage: String? = nil
    @Published private(set) var isLoadedInMemory = false
    @Published private(set) var isSuspended = false
    @Published private(set) var isPrivacyModeEnabled = false
    @Published private(set) var isDndEnabled = false
    private(set) var lastAccessedAt: Date = Date()

    var onUnreadCountChange: ((SidebarTab, Int) -> Void)?
    var onWebNotification: ((SidebarTab, String, String) -> Void)?
    var onOpenExternalURL: ((URL) -> Void)?
    var onWhatsAppLinkClicked: ((SidebarTab, WhatsAppDeepLink) -> Void)?
    var onDownloadRecorded: ((SidebarTab, URL) -> Void)?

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
    private var fileDropErrorDismissTask: Task<Void, Never>?
    private var pendingDroppedFileURLs: [URL]? = nil
    private var pendingDroppedTempDir: URL? = nil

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
            source: Self.chatInteractionBridgeScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        contentController.addUserScript(interactionScript)
        config.userContentController = contentController

        let webView = OrganizaWKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        webView.ensureFileDragTypesRegistered()
        self.webView = webView
        self.currentURLString = initialURL

        super.init()

        webView.onFileDragStateChanged = { [weak self] hovering, names in
            guard let self else { return }
            self.isFileDragHovering = hovering
            self.draggedFileNames = names
        }
        webView.onPreparedFilesDropped = { [weak self] payload, errorMsg in
            guard let self else { return }
            self.handlePreparedFilesDropped(payload, errorMessage: errorMsg)
        }

        let weakHandler = WeakScriptMessageHandler(delegate: self)
        contentController.add(weakHandler, name: "organizaNotify")
        contentController.add(weakHandler, name: "organizaDownload")
        contentController.add(weakHandler, name: "organizaPdfPreview")
        contentController.add(weakHandler, name: "organizaPendingPdf")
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

    private func applyPrivacyAndDndStateToPage() {
        let privLiteral = isPrivacyModeEnabled ? "true" : "false"
        let dndLiteral = isDndEnabled ? "true" : "false"
        let js = """
        window.__organizaDndMuted = \(dndLiteral);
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
        let link = WhatsAppDeepLink(rawURL: "", phone: digits, text: initialText, directWebURL: nil)
        openDeepLink(link)
    }

    func openDeepLink(_ link: WhatsAppDeepLink) {
        load(urlString: link.targetWebURL)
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

    private static let chatInteractionBridgeScript = #"""
    (function() {
      if (window.__organizaChatInteractionInstalled) return;
      window.__organizaChatInteractionInstalled = true;

      const ROW_SELECTOR = '#pane-side [role="row"], #pane-side [role="listitem"], #pane-side [data-testid="cell-frame-container"]';
      let pendingInteraction = null;
      let suppressCaptureUntil = 0;

      function findChatRow(el) {
        if (!el || !el.closest) return null;
        return (
          el.closest('#pane-side [role="row"]') ||
          el.closest('#pane-side [role="listitem"]') ||
          el.closest('#pane-side [data-testid="cell-frame-container"]')
        );
      }

      function isNestedActionControl(target, row) {
        if (!target || !target.closest || !row) return false;
        const control = target.closest(
          'button, [aria-haspopup="menu"], [data-testid="chat-menu"], [data-icon="down"], [data-icon="chevron"], [data-icon="ic-chevron-down-menu"]'
        );
        return Boolean(control && row.contains(control) && control !== row);
      }

      function chatHeaderSignature() {
        const header = document.querySelector('#main header');
        if (!header) return '';
        return (header.innerText || header.textContent || '')
          .replace(/\s+/g, ' ')
          .trim()
          .slice(0, 140)
          .toLowerCase();
      }

      function isRowSelected(row) {
        if (!row || !row.isConnected) return false;
        if (row.getAttribute('aria-selected') === 'true') return true;
        return Boolean(row.querySelector('[aria-selected="true"]'));
      }

      function rowTitleText(row) {
        if (!row) return '';
        const titleNode = row.querySelector('span[title], [dir="auto"][title]');
        if (titleNode) {
          const txt = (titleNode.getAttribute('title') || titleNode.textContent || '').trim();
          if (txt) return txt.toLowerCase();
        }
        const fallback = row.querySelector('span[dir="auto"], div[dir="auto"]');
        return fallback ? (fallback.textContent || '').trim().toLowerCase() : '';
      }

      function resolveLiveRow(originalRow, originalTitle, x, y) {
        if (originalRow && originalRow.isConnected) return originalRow;
        try {
          const hit = document.elementFromPoint(x, y);
          const fromPoint = findChatRow(hit);
          if (fromPoint) return fromPoint;
        } catch (e) {}
        if (originalTitle) {
          const rows = document.querySelectorAll(ROW_SELECTOR);
          for (let i = 0; i < rows.length; i++) {
            if (rowTitleText(rows[i]) === originalTitle) {
              return rows[i];
            }
          }
        }
        return null;
      }

      function findBestClickTarget(row, originalTarget, x, y) {
        if (!row || !row.isConnected) return null;
        const inner =
          row.querySelector('[data-testid="cell-frame-container"]') ||
          row.querySelector('[role="gridcell"] [tabindex]') ||
          row.querySelector('[role="gridcell"]') ||
          row.querySelector('[tabindex]');
        if (inner && inner.isConnected) return inner;
        if (originalTarget && originalTarget.isConnected && row.contains(originalTarget)) {
          return originalTarget;
        }
        try {
          const atPoint = document.elementFromPoint(x, y);
          if (atPoint && row.contains(atPoint)) return atPoint;
        } catch (e) {}
        return row;
      }

      function hasChatSwitched(interaction) {
        const liveRow = resolveLiveRow(interaction.row, interaction.title, interaction.x, interaction.y);
        if (liveRow && isRowSelected(liveRow)) return true;
        const afterSelected = document.querySelector('#pane-side [aria-selected="true"]');
        if (afterSelected && afterSelected !== interaction.beforeSelected) return true;
        const afterHeader = chatHeaderSignature();
        if (afterHeader && afterHeader !== interaction.beforeHeader) return true;
        return false;
      }

      function dispatchFullClick(target, x, y) {
        if (!target || !target.isConnected) return;
        suppressCaptureUntil = Date.now() + 90;
        const base = {
          bubbles: true,
          cancelable: true,
          composed: true,
          view: window,
          clientX: x,
          clientY: y,
          button: 0,
          detail: 1
        };
        try {
          if (typeof PointerEvent === 'function') {
            target.dispatchEvent(new PointerEvent('pointerdown', Object.assign({ pointerId: 1, pointerType: 'mouse', isPrimary: true, buttons: 1 }, base)));
          }
          target.dispatchEvent(new MouseEvent('mousedown', Object.assign({ buttons: 1 }, base)));
          if (typeof PointerEvent === 'function') {
            target.dispatchEvent(new PointerEvent('pointerup', Object.assign({ pointerId: 1, pointerType: 'mouse', isPrimary: true, buttons: 0 }, base)));
          }
          target.dispatchEvent(new MouseEvent('mouseup', Object.assign({ buttons: 0 }, base)));
          target.dispatchEvent(new MouseEvent('click', Object.assign({ buttons: 0 }, base)));
        } catch (e) {
          try { target.click(); } catch (err) {}
        }
      }

      document.addEventListener('pointerdown', function(ev) {
        try {
          if (!ev.isTrusted || ev.button !== 0) return;
          if (Date.now() < suppressCaptureUntil) return;
          const row = findChatRow(ev.target);
          if (!row || isNestedActionControl(ev.target, row)) return;

          if (!document.hasFocus()) {
            try { window.focus(); } catch (e) {}
          }

          pendingInteraction = {
            row: row,
            title: rowTitleText(row),
            target: ev.target,
            x: ev.clientX,
            y: ev.clientY,
            beforeHeader: chatHeaderSignature(),
            beforeSelected: document.querySelector('#pane-side [aria-selected="true"]'),
            wasAlreadySelected: isRowSelected(row),
            sawClick: false,
            downAt: Date.now()
          };
        } catch (e) {}
      }, true);

      document.addEventListener('click', function(ev) {
        try {
          if (!ev.isTrusted || !pendingInteraction) return;
          if (Date.now() - pendingInteraction.downAt > 1400) return;
          const row = findChatRow(ev.target);
          if (row && (row === pendingInteraction.row || rowTitleText(row) === pendingInteraction.title)) {
            pendingInteraction.sawClick = true;
          }
        } catch (e) {}
      }, true);

      document.addEventListener('pointerup', function(ev) {
        try {
          if (!ev.isTrusted || ev.button !== 0 || !pendingInteraction) return;
          const interaction = pendingInteraction;
          pendingInteraction = null;

          if (Date.now() - interaction.downAt > 1400) return;
          if (Math.hypot(ev.clientX - interaction.x, ev.clientY - interaction.y) > 22) return;
          if (interaction.wasAlreadySelected) return;

          const firstDelay = interaction.sawClick ? 85 : 28;
          setTimeout(function() {
            try {
              if (hasChatSwitched(interaction)) return;
              const liveRow = resolveLiveRow(interaction.row, interaction.title, interaction.x, interaction.y);
              if (!liveRow) return;
              const target = findBestClickTarget(liveRow, interaction.target, interaction.x, interaction.y);
              dispatchFullClick(target || liveRow, interaction.x, interaction.y);

              setTimeout(function() {
                try {
                  if (hasChatSwitched(interaction)) return;
                  const retryRow = resolveLiveRow(liveRow, interaction.title, interaction.x, interaction.y);
                  if (!retryRow) return;
                  dispatchFullClick(retryRow, interaction.x, interaction.y);
                } catch (e) {}
              }, 110);
            } catch (e) {}
          }, firstDelay);
        } catch (e) {}
      }, true);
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

    func dismissFileDropError() {
        fileDropErrorDismissTask?.cancel()
        fileDropErrorMessage = nil
    }

    private func showFileDropError(_ message: String) {
        fileDropErrorMessage = message
        fileDropErrorDismissTask?.cancel()
        fileDropErrorDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            self?.fileDropErrorMessage = nil
        }
    }

    private func clearPendingDropResources() {
        pendingDroppedFileURLs = nil
        if let tempDir = pendingDroppedTempDir {
            pendingDroppedTempDir = nil
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    private func handlePreparedFilesDropped(_ payload: PreparedDropPayload, errorMessage: String?) {
        let cleanupTempDir = {
            if let tempDir = payload.tempDir {
                try? FileManager.default.removeItem(at: tempDir)
            }
        }

        if let errorMessage, payload.files.isEmpty {
            cleanupTempDir()
            showFileDropError(errorMessage)
            return
        }
        guard !payload.files.isEmpty, hasStartedInitialLoad, !isSuspended else {
            cleanupTempDir()
            return
        }

        dismissFileDropError()
        isPreparingDroppedFiles = true
        clearPendingDropResources()
        pendingDroppedFileURLs = payload.fileURLs
        pendingDroppedTempDir = payload.tempDir

        let totalBytes = payload.files.reduce(0) { $0 + $1.data.count }
        let includeFileBytesInJS = totalBytes <= 35 * 1024 * 1024
        let mediaExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "mp4", "mov", "3gp", "m4v"]
        let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "gif", "webp"]
        let allMediaHint = payload.files.allSatisfy { file in
            let ext = (file.filename as NSString).pathExtension.lowercased()
            return mediaExtensions.contains(ext)
        }
        let allImagesHint = payload.files.allSatisfy { file in
            let ext = (file.filename as NSString).pathExtension.lowercased()
            return imageExtensions.contains(ext)
        }

        let encodedPayloads: [[String: String]] = includeFileBytesInJS
            ? payload.files.map { file in
                [
                    "name": file.filename,
                    "mimeType": file.mimeType,
                    "base64": file.data.base64EncodedString()
                ]
            }
            : []

        let script = #"""
        if (!files || files.length === 0) {
          return { ok: false, message: 'El archivo supera 35 MB para arrastrar; adjúntalo usando el botón + del chat.' };
        }

        const mainEl = document.querySelector('#main');
        if (!mainEl) {
          return { ok: false, message: 'Abre un chat primero para enviar el archivo.' };
        }

        function isVisibleEl(el) {
          if (!el || !el.isConnected) return false;
          const style = window.getComputedStyle(el);
          if (style.display === 'none' || style.visibility === 'hidden' || Number(style.opacity) === 0) {
            return false;
          }
          const rect = el.getBoundingClientRect();
          return rect.width > 6 && rect.height > 6;
        }

        function isAttachmentComposerOpen() {
          const explicitRoots = document.querySelectorAll(
            '[data-testid="media-editor-root"], [data-testid="media-preview"], [data-testid="document-preview"], [data-testid="media-caption-input-container"], span[data-icon="x-viewer"]'
          );
          for (let i = 0; i < explicitRoots.length; i++) {
            if (isVisibleEl(explicitRoots[i])) return true;
          }

          const captionNodes = document.querySelectorAll(
            '[aria-label*="comentario" i], [aria-label*="caption" i], [data-placeholder*="comentario" i], [data-placeholder*="caption" i]'
          );
          for (let i = 0; i < captionNodes.length; i++) {
            const node = captionNodes[i];
            if (!node.closest('#main footer') && !node.closest('#pane-side') && isVisibleEl(node)) {
              return true;
            }
          }

          const sendNodes = document.querySelectorAll(
            'span[data-icon="send"], span[data-icon="wds-ic-send-filled"], [data-testid="send"], button[aria-label*="Enviar" i], button[aria-label*="Send" i], [role="button"][aria-label*="Enviar" i], [role="button"][aria-label*="Send" i]'
          );
          for (let i = 0; i < sendNodes.length; i++) {
            const node = sendNodes[i];
            if (!node.closest('#main footer') && !node.closest('#pane-side') && isVisibleEl(node)) {
              return true;
            }
          }
          return false;
        }

        async function waitForPreview(maxMs) {
          const step = 75;
          const checks = Math.max(1, Math.ceil(maxMs / step));
          for (let i = 0; i < checks; i++) {
            await new Promise((resolve) => setTimeout(resolve, step));
            if (isAttachmentComposerOpen()) return true;
          }
          return false;
        }

        function decodeBase64ToBytes(b64) {
          const bin = atob(b64);
          const len = bin.length;
          const bytes = new Uint8Array(len);
          for (let i = 0; i < len; i++) {
            bytes[i] = bin.charCodeAt(i);
          }
          return bytes;
        }

        const builtFiles = [];
        for (let i = 0; i < files.length; i++) {
          const item = files[i];
          const bytes = decodeBase64ToBytes(item.base64);
          builtFiles.push(new File([bytes], item.name, {
            type: item.mimeType || 'application/octet-stream',
            lastModified: Date.now()
          }));
        }

        function triggerUIAction(target) {
          if (!target) return;
          const rect = target.getBoundingClientRect();
          const x = rect.left + rect.width * 0.5;
          const y = rect.top + rect.height * 0.5;
          const base = {
            bubbles: true,
            cancelable: true,
            composed: true,
            view: window,
            clientX: x,
            clientY: y,
            button: 0,
            detail: 1
          };
          try {
            if (typeof PointerEvent === 'function') {
              target.dispatchEvent(new PointerEvent('pointerdown', Object.assign({ pointerId: 1, pointerType: 'mouse', isPrimary: true, buttons: 1 }, base)));
            }
            target.dispatchEvent(new MouseEvent('mousedown', Object.assign({ buttons: 1 }, base)));
            if (typeof PointerEvent === 'function') {
              target.dispatchEvent(new PointerEvent('pointerup', Object.assign({ pointerId: 1, pointerType: 'mouse', isPrimary: true, buttons: 0 }, base)));
            }
            target.dispatchEvent(new MouseEvent('mouseup', Object.assign({ buttons: 0 }, base)));
            target.dispatchEvent(new MouseEvent('click', Object.assign({ buttons: 0 }, base)));
          } catch (e) {
            try { target.click(); } catch (err) {}
          }
        }

        function findAttachButton() {
          const selectors = [
            '#main footer button[aria-label*="Adjuntar" i]',
            '#main footer [role="button"][aria-label*="Adjuntar" i]',
            '#main footer button[title*="Adjuntar" i]',
            '#main footer button[aria-label*="Attach" i]',
            '#main footer [role="button"][aria-label*="Attach" i]',
            '#main footer button[title*="Attach" i]',
            '#main footer [data-testid="attach-menu-plus"]',
            '#main footer [data-testid="clip"]',
            '#main footer span[data-icon="plus-rounded"]',
            '#main footer span[data-icon="plus"]',
            '#main footer span[data-icon="clip"]'
          ];
          for (let i = 0; i < selectors.length; i++) {
            const nodes = document.querySelectorAll(selectors[i]);
            for (let j = 0; j < nodes.length; j++) {
              const candidate = nodes[j].closest('button, [role="button"]') || nodes[j];
              if (isVisibleEl(candidate)) return candidate;
            }
          }
          return null;
        }

        function findInputNearMenuItem(el) {
          if (!el) return null;
          const direct = el.querySelector('input[type="file"]');
          if (direct) return direct;
          const row = el.closest('li, [role="menuitem"], [role="option"]');
          if (row) {
            const inRow = row.querySelector('input[type="file"]');
            if (inRow) return inRow;
          }
          return null;
        }

        function isDocAccept(acc) {
          const normalized = (acc || '').trim().toLowerCase();
          return normalized === '*' || normalized === '*/*';
        }

        function isMediaAccept(acc) {
          const normalized = (acc || '').trim().toLowerCase();
          return normalized.includes('image') && normalized.includes('video');
        }

        function findMenuChoice(preferMedia, newlyAddedInputs) {
          const mediaRegex = /^(fotos\s*(y|&|e)\s*v[ií]deos|photos\s*(&|and)\s*videos)$/i;
          const docRegex = /^(documento|document|documents|archivo)$/i;

          const menuCandidates = document.querySelectorAll('li, [role="menuitem"], [role="option"], [role="button"], button');
          let docMenuItem = null;
          let mediaMenuItem = null;

          for (let i = 0; i < menuCandidates.length; i++) {
            const el = menuCandidates[i];
            if (!isVisibleEl(el) || el.closest('#pane-side') || el.closest('#main header') || el.closest('#main footer') || el.closest('[data-id]')) {
              continue;
            }
            const rawText = (el.innerText || el.textContent || el.getAttribute('aria-label') || '').replace(/\s+/g, ' ').trim();
            if (!rawText || rawText.length > 36) continue;
            if (mediaRegex.test(rawText) && !mediaMenuItem) {
              mediaMenuItem = { button: el, input: findInputNearMenuItem(el) };
            } else if (docRegex.test(rawText) && !docMenuItem) {
              docMenuItem = { button: el, input: findInputNearMenuItem(el) };
            }
          }

          const strictMediaInput = newlyAddedInputs.find((inp) => isMediaAccept(inp.getAttribute('accept')));
          const strictDocInput = newlyAddedInputs.find((inp) => isDocAccept(inp.getAttribute('accept')));

          if (preferMedia) {
            const mediaInput = (mediaMenuItem && mediaMenuItem.input) || strictMediaInput || null;
            const mediaButton = (mediaMenuItem && mediaMenuItem.button) || (mediaInput ? mediaInput.closest('li, [role="menuitem"], [role="button"]') : null);
            if (mediaInput || mediaButton) {
              return { input: mediaInput, button: mediaButton };
            }
          }

          const docInput = (docMenuItem && docMenuItem.input) || strictDocInput || null;
          const docButton = (docMenuItem && docMenuItem.button) || (docInput ? docInput.closest('li, [role="menuitem"], [role="button"]') : null);
          if (docInput || docButton) {
            return { input: docInput, button: docButton };
          }

          return { input: null, button: null };
        }

        function dismissAttachMenuIfOpen() {
          try {
            const attachBtn = findAttachButton();
            if (attachBtn && attachBtn.getAttribute('aria-expanded') === 'true') {
              triggerUIAction(attachBtn);
              return;
            }
            document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, which: 27, bubbles: true }));
          } catch (e) {}
        }

        function assignFilesToInput(input, fileList) {
          if (!input) return false;
          const targetFiles = (!input.multiple && fileList.length > 1) ? [fileList[0]] : fileList;
          const dt = new DataTransfer();
          for (let i = 0; i < targetFiles.length; i++) {
            dt.items.add(targetFiles[i]);
          }
          let appendedTemporarily = false;
          try {
            if (!input.isConnected && document.body) {
              input.style.display = 'none';
              document.body.appendChild(input);
              appendedTemporarily = true;
            }
            try { input.value = ''; } catch (e) {}
            const descriptor = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'files');
            if (descriptor && typeof descriptor.set === 'function') {
              descriptor.set.call(input, dt.files);
            } else {
              input.files = dt.files;
            }
            if (!input.files || input.files.length === 0) {
              return false;
            }
            input.dispatchEvent(new Event('input', { bubbles: true }));
            input.dispatchEvent(new Event('change', { bubbles: true }));
            return true;
          } catch (e) {
            return false;
          } finally {
            if (appendedTemporarily && input.parentNode) {
              try { input.parentNode.removeChild(input); } catch (e) {}
            }
          }
        }

        // Tier 1: Open + Attach menu and drive the exact Documento / Fotos y videos input
        const existingInputs = new Set(document.querySelectorAll('input[type="file"]'));
        const attachBtn = findAttachButton();
        let openedMenu = false;
        if (attachBtn) {
          if (attachBtn.getAttribute('aria-expanded') !== 'true') {
            openedMenu = true;
            triggerUIAction(attachBtn);
          }
        }

        let newlyAddedInputs = [];
        let attachChoice = { input: null, button: null };
        for (let attempt = 0; attempt < 14; attempt++) {
          await new Promise((resolve) => setTimeout(resolve, 50));
          const allInputsNow = Array.from(document.querySelectorAll('input[type="file"]'));
          newlyAddedInputs = allInputsNow.filter((inp) => !existingInputs.has(inp));
          attachChoice = findMenuChoice(allMedia, newlyAddedInputs);
          if (attachChoice.input || attachChoice.button) {
            break;
          }
        }

        if (attachChoice.input && assignFilesToInput(attachChoice.input, builtFiles)) {
          if (await waitForPreview(1200)) {
            return { ok: true, method: 'input' };
          }
        }

        // Dynamic input interception if clicking the menu item creates/triggers a detached <input type="file">
        if (attachChoice.button) {
          let interceptedInput = null;
          const origInputClick = HTMLInputElement.prototype.click;
          HTMLInputElement.prototype.click = function() {
            try {
              if (this && String(this.type || '').toLowerCase() === 'file') {
                interceptedInput = this;
                return;
              }
            } catch (e) {}
            return origInputClick.apply(this, arguments);
          };
          try {
            triggerUIAction(attachChoice.button);
            for (let tick = 0; tick < 5 && !interceptedInput; tick++) {
              await new Promise((resolve) => setTimeout(resolve, 40));
            }
          } finally {
            HTMLInputElement.prototype.click = origInputClick;
          }

          if (interceptedInput && assignFilesToInput(interceptedInput, builtFiles)) {
            if (await waitForPreview(1200)) {
              return { ok: true, method: 'dynamicInput' };
            }
          }
        }

        if (openedMenu || attachChoice.button || attachChoice.input) {
          dismissAttachMenuIfOpen();
          await new Promise((resolve) => setTimeout(resolve, 90));
        }

        // Tier 2: Clipboard paste ONLY for standard images (never PDFs/documents, which cause WhatsApp to reject)
        if (allImages && builtFiles.length > 0) {
          const composer = document.querySelector(
            '#main footer [contenteditable="true"][data-tab], #main footer [contenteditable="true"], [data-testid="conversation-compose-box-input"]'
          );
          if (composer) {
            composer.focus();
            const pasteDt = new DataTransfer();
            for (let i = 0; i < builtFiles.length; i++) {
              pasteDt.items.add(builtFiles[i]);
            }
            const pasteEvent = new ClipboardEvent('paste', {
              bubbles: true,
              cancelable: true,
              composed: true,
              clipboardData: pasteDt
            });
            try {
              if (!pasteEvent.clipboardData || !pasteEvent.clipboardData.files || pasteEvent.clipboardData.files.length !== builtFiles.length) {
                Object.defineProperty(pasteEvent, 'clipboardData', { get: () => pasteDt });
              }
            } catch (e) {}
            composer.dispatchEvent(pasteEvent);
            if (await waitForPreview(900)) {
              return { ok: true, method: 'paste' };
            }
          }
        }

        return { ok: false, message: 'No se pudo cargar el archivo automáticamente; adjúntalo usando el botón + del chat.' };
        """#

        webView.callAsyncJavaScript(
            script,
            arguments: [
                "files": encodedPayloads,
                "allMedia": allMediaHint,
                "allImages": allImagesHint
            ],
            in: nil,
            in: .page
        ) { [weak self] result in
            guard let self else { return }
            self.isPreparingDroppedFiles = false
            self.clearPendingDropResources()
            switch result {
            case .success(let value):
                if let dict = value as? [String: Any],
                   let ok = dict["ok"] as? Bool,
                   !ok {
                    let msg = (dict["message"] as? String) ?? "No se pudo cargar el archivo en el chat."
                    self.showFileDropError(msg)
                } else if let errorMessage {
                    self.showFileDropError(errorMessage)
                }
            case .failure(let error):
                self.showFileDropError("No se pudo enviar el archivo al chat: \(error.localizedDescription)")
            }
        }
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
        if let url = navigationAction.request.url {
            let scheme = url.scheme?.lowercased() ?? ""
            let host = url.host?.lowercased() ?? ""
            let isWhatsAppExternalLink =
                scheme == "whatsapp" ||
                scheme == "whatsappplus" ||
                scheme == "organiza" ||
                host == "wa.me" ||
                host == "www.wa.me" ||
                host == "api.whatsapp.com"
            if isWhatsAppExternalLink, let link = WhatsAppDeepLink.parse(url) {
                onWhatsAppLinkClicked?(tab, link)
                decisionHandler(.cancel)
                return
            }
            if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" && scheme != "file" && scheme != "javascript" {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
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
        (webView as? OrganizaWKWebView)?.ensureFileDragTypesRegistered()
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

            if let deepLink = WhatsAppDeepLink.parse(url) {
                onWhatsAppLinkClicked?(tab, deepLink)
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
        if let droppedURLs = pendingDroppedFileURLs, !droppedURLs.isEmpty {
            pendingDroppedFileURLs = nil
            let selected = parameters.allowsMultipleSelection ? droppedURLs : [droppedURLs[0]]
            completionHandler(selected)
            return
        }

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
    var allowsAutoFirstResponder: Bool = true
    var onFocusInteraction: (() -> Void)?
    private var localMouseMonitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    private func installMouseMonitorIfNeeded() {
        guard localMouseMonitor == nil, window != nil else { return }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self,
                  self.shouldShowWebView,
                  let webView = self.hostedWebView,
                  !webView.isHidden,
                  let window = self.window,
                  event.window === window,
                  window.attachedSheet == nil,
                  let hitView = window.contentView?.hitTest(event.locationInWindow),
                  (hitView === webView || hitView.isDescendant(of: webView)) else {
                return event
            }
            self.onFocusInteraction?()
            let responderView = window.firstResponder as? NSView
            let alreadyFocused = responderView === webView || (responderView?.isDescendant(of: webView) == true)
            if !alreadyFocused {
                window.makeFirstResponder(webView)
            }
            return event
        }
    }

    private func removeMouseMonitor() {
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
        }
    }

    func attach(_ webView: WKWebView, isVisible: Bool, allowsAutoFirstResponder: Bool = true, onFocusInteraction: (() -> Void)? = nil) {
        let visibilityChanged = (hostedWebView !== webView) || (shouldShowWebView != isVisible) || (webView.isHidden == isVisible)
        hostedWebView = webView
        shouldShowWebView = isVisible
        self.allowsAutoFirstResponder = allowsAutoFirstResponder
        self.onFocusInteraction = onFocusInteraction

        if let organizaWebView = webView as? OrganizaWKWebView {
            organizaWebView.onDragInteractionFocus = onFocusInteraction
        }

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
            installMouseMonitorIfNeeded()
            if let organizaWebView = webView as? OrganizaWKWebView {
                organizaWebView.ensureFileDragTypesRegistered()
            }
            if visibilityChanged {
                needsLayout = true
                layoutSubtreeIfNeeded()
            }
            if allowsAutoFirstResponder {
                ensureWebViewFirstResponder(webView)
            }
        }
    }

    private func ensureWebViewFirstResponder(_ webView: WKWebView) {
        if let window = self.window,
           shouldShowWebView,
           allowsAutoFirstResponder,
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
                  self.allowsAutoFirstResponder,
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
        if window != nil {
            installMouseMonitorIfNeeded()
            if let webView = hostedWebView {
                attach(
                    webView,
                    isVisible: shouldShowWebView,
                    allowsAutoFirstResponder: allowsAutoFirstResponder,
                    onFocusInteraction: onFocusInteraction
                )
            }
        } else {
            removeMouseMonitor()
        }
    }
}

struct IsolatedWKWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView
    var isVisible: Bool = true
    var allowsAutoFirstResponder: Bool = true
    var refreshNonce: Int = 0
    var onFocusInteraction: (() -> Void)? = nil

    func makeNSView(context: Context) -> WebViewHostContainerView {
        let container = WebViewHostContainerView()
        container.attach(
            webView,
            isVisible: isVisible,
            allowsAutoFirstResponder: allowsAutoFirstResponder,
            onFocusInteraction: onFocusInteraction
        )
        return container
    }

    func updateNSView(_ nsView: WebViewHostContainerView, context: Context) {
        _ = refreshNonce
        nsView.attach(
            webView,
            isVisible: isVisible,
            allowsAutoFirstResponder: allowsAutoFirstResponder,
            onFocusInteraction: onFocusInteraction
        )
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
    let allowsAutoFirstResponder: Bool
    let refreshNonce: Int
    let onFocusInteraction: (() -> Void)?
    let onUpdateConfiguredURL: (String) -> Void

    init(
        controller: IsolatedWebController,
        title: String,
        configuredURL: String,
        sessionUUID: UUID,
        isConfigurableURL: Bool,
        isActive: Bool = true,
        allowsAutoFirstResponder: Bool = true,
        refreshNonce: Int = 0,
        onFocusInteraction: (() -> Void)? = nil,
        onUpdateConfiguredURL: @escaping (String) -> Void
    ) {
        self.controller = controller
        self.title = title
        self.configuredURL = configuredURL
        self.sessionUUID = sessionUUID
        self.isConfigurableURL = isConfigurableURL
        self.isActive = isActive
        self.allowsAutoFirstResponder = allowsAutoFirstResponder
        self.refreshNonce = refreshNonce
        self.onFocusInteraction = onFocusInteraction
        self.onUpdateConfiguredURL = onUpdateConfiguredURL
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack(alignment: .top) {
                IsolatedWKWebViewRepresentable(
                    webView: controller.webView,
                    isVisible: isActive,
                    allowsAutoFirstResponder: allowsAutoFirstResponder,
                    refreshNonce: refreshNonce,
                    onFocusInteraction: onFocusInteraction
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

                if controller.isFileDragHovering {
                    ZStack {
                        Color.black.opacity(0.42)

                        VStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(OrganizaTheme.whatsappGreen.opacity(0.18))
                                    .frame(width: 78, height: 78)
                                Image(systemName: "arrow.down.doc.fill")
                                    .font(.system(size: 36, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.whatsappGreen)
                            }

                            VStack(spacing: 5) {
                                Text("Suelta aquí para enviar en \(title)")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                    .multilineTextAlignment(.center)

                                Text("Imágenes, videos, PDFs y documentos se cargarán listos para enviar")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .multilineTextAlignment(.center)
                            }

                            if !controller.draggedFileNames.isEmpty {
                                VStack(spacing: 4) {
                                    ForEach(Array(controller.draggedFileNames.prefix(3).enumerated()), id: \.offset) { _, name in
                                        Text(name)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                            .lineLimit(1)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 5)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .fill(Color.white.opacity(0.08))
                                            )
                                    }
                                    if controller.draggedFileNames.count > 3 {
                                        Text("y \(controller.draggedFileNames.count - 3) más…")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding(32)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(style: StrokeStyle(lineWidth: 2.5, dash: [10, 7]))
                                .foregroundStyle(OrganizaTheme.whatsappGreen.opacity(0.9))
                        )
                        .shadow(color: Color.black.opacity(0.45), radius: 24, y: 10)
                        .padding(28)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                }

                if controller.isPreparingDroppedFiles {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Preparando archivo…")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(OrganizaTheme.borderStrong, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
                    .padding(.top, 14)
                    .allowsHitTesting(false)
                }
            }

            if let dropError = controller.fileDropErrorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(Color.orange)

                    Text(dropError)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .lineLimit(2)

                    Button {
                        controller.dismissFileDropError()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
            } else if let toast = controller.downloadToast {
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

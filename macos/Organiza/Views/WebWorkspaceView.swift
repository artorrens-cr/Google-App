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

@MainActor
final class IsolatedWebController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    let tab: SidebarTab
    let webView: WKWebView
    let dataStore: WKWebsiteDataStore

    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var currentURLString = ""
    @Published var unreadCount = 0
    @Published var downloadToast: WebDownloadToast?

    var onUnreadCountChange: ((SidebarTab, Int) -> Void)?
    var onWebNotification: ((SidebarTab, String, String) -> Void)?
    var onMusicStateChange: ((YouTubeMusicState) -> Void)?
    var onOpenExternalURL: ((URL) -> Void)?
    var onDownloadRecorded: ((BrowserDownloadItem) -> Void)?
    var onOpenFileInBrowser: ((URL) -> Void)?

    private var titleObservation: NSKeyValueObservation?
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]
    private var downloadToastDismissTask: Task<Void, Never>?

    private static let notificationBridgeScript = """
    (function() {
      try {
        const OriginalNotification = window.Notification;
        function OrganizaNotification(title, options) {
          const body = (options && options.body) ? String(options.body) : '';
          if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.organizaNotify) {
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
      } catch (e) {}
    })();
    """

    private static let downloadBridgeScript = """
    (function() {
      if (window.__organizaDownloadBridgeInstalled) return;
      window.__organizaDownloadBridgeInstalled = true;

      function arrayBufferToBase64(buffer) {
        const bytes = new Uint8Array(buffer);
        const chunkSize = 0x8000;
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

      async function sendBlobOrData(href, suggestedName) {
        try {
          if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaDownload) {
            return false;
          }
          const resp = await fetch(href);
          if (!resp.ok) return false;
          const contentType = resp.headers.get('content-type') || '';
          const buf = await resp.arrayBuffer();
          if (buf.byteLength > 35 * 1024 * 1024) {
            return false;
          }
          let name = (suggestedName || '').trim();
          if (!name) {
            const ext = inferExtension(contentType);
            name = ext ? ('archivo.' + ext) : 'archivo';
          } else if (!name.includes('.')) {
            const ext = inferExtension(contentType);
            if (ext) name += '.' + ext;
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
          }, 1500);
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
        self.dataStore = WKWebsiteDataStore(forIdentifier: sessionUUID)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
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

        if tab == .youtubeMusic {
            let musicScript = WKUserScript(
                source: Self.musicStateBridgeScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
            contentController.addUserScript(musicScript)
        }
        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        self.webView = webView
        self.currentURLString = initialURL

        super.init()

        let weakHandler = WeakScriptMessageHandler(delegate: self)
        contentController.add(weakHandler, name: "organizaNotify")
        contentController.add(weakHandler, name: "organizaDownload")
        if tab == .youtubeMusic {
            contentController.add(weakHandler, name: "organizaMusic")
        }
        webView.navigationDelegate = self
        webView.uiDelegate = self

        self.titleObservation = webView.observe(\.title, options: [.new]) { [weak self] view, _ in
            let title = view.title ?? ""
            Task { @MainActor in
                self?.parseUnreadFromTitle(title)
            }
        }

        load(urlString: initialURL)
    }

    func load(urlString: String) {
        var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
            trimmed = "https://" + trimmed
        }
        guard let url = URL(string: trimmed) else { return }
        currentURLString = trimmed
        webView.load(URLRequest(url: url))
    }

    func reload() {
        webView.reload()
    }

    func goBack() {
        webView.goBack()
    }

    func goForward() {
        webView.goForward()
    }

    func clearSession(reloadURL: String) {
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

    // YouTube Music quick transport helpers
    func toggleYouTubeMusicPlayPause() {
        webView.evaluateJavaScript("document.querySelector('#play-pause-button, .play-pause-button')?.click();")
    }

    func nextYouTubeMusicTrack() {
        webView.evaluateJavaScript("document.querySelector('.next-button')?.click();")
    }

    func previousYouTubeMusicTrack() {
        webView.evaluateJavaScript("document.querySelector('.previous-button')?.click();")
    }

    private func parseUnreadFromTitle(_ title: String) {
        guard tab.supportsUnreadBadge else { return }
        // Matches leading "(3) WhatsApp" or "(12) Chat | Microsoft Teams"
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

    private static let musicStateBridgeScript = """
    (function() {
      if (window.__organizaMusicInstalled) return;
      window.__organizaMusicInstalled = true;
      let lastKey = '';
      function pollMusic() {
        try {
          const meta = (navigator.mediaSession && navigator.mediaSession.metadata) ? navigator.mediaSession.metadata : null;
          const titleEl = document.querySelector('ytmusic-player-bar .title');
          const bylineEl = document.querySelector('ytmusic-player-bar .byline');
          const imgEl = document.querySelector('ytmusic-player-bar img.image');
          const video = document.querySelector('video');

          const title = (meta && meta.title) || (titleEl ? titleEl.textContent.trim() : '') || '';
          const artist = (meta && meta.artist) || (bylineEl ? bylineEl.textContent.trim() : '') || '';
          const artwork = (meta && meta.artwork && meta.artwork.length > 0 ? meta.artwork[meta.artwork.length - 1].src : '') || (imgEl ? imgEl.src : '') || '';
          const isPlaying = video ? (!video.paused && !video.ended) : false;
          const elapsed = video && Number.isFinite(video.currentTime) ? Math.floor(video.currentTime) : 0;
          const duration = video && Number.isFinite(video.duration) ? Math.floor(video.duration) : 0;
          const hasTrack = title.length > 0;

          const key = title + '|' + artist + '|' + artwork + '|' + isPlaying + '|' + elapsed + '|' + duration;
          if (key !== lastKey) {
            lastKey = key;
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.organizaMusic) {
              window.webkit.messageHandlers.organizaMusic.postMessage({
                title: title,
                artist: artist,
                artworkURL: artwork,
                isPlaying: isPlaying,
                elapsedSeconds: elapsed,
                durationSeconds: duration,
                hasTrack: hasTrack
              });
            }
          }
        } catch (e) {}
      }
      setInterval(pollMusic, 1000);
    })();
    """

    // MARK: - WKScriptMessageHandler

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated {
            guard let dict = message.body as? [String: Any] else { return }
            if message.name == "organizaNotify" {
                let title = (dict["title"] as? String) ?? ""
                let body = (dict["body"] as? String) ?? ""
                self.onWebNotification?(self.tab, title, body)
            } else if message.name == "organizaMusic" {
                let title = (dict["title"] as? String) ?? ""
                let artist = (dict["artist"] as? String) ?? ""
                let artworkURL = (dict["artworkURL"] as? String) ?? ""
                let isPlaying = (dict["isPlaying"] as? Bool) ?? false
                let elapsed = (dict["elapsedSeconds"] as? Double) ?? 0
                let duration = (dict["durationSeconds"] as? Double) ?? 0
                let hasTrack = (dict["hasTrack"] as? Bool) ?? false
                let state = YouTubeMusicState(
                    title: title.isEmpty ? "YouTube Music" : title,
                    artist: artist.isEmpty ? (hasTrack ? "YouTube Music" : "Listo para reproducir") : artist,
                    artworkURL: artworkURL,
                    isPlaying: isPlaying,
                    elapsedSeconds: elapsed,
                    durationSeconds: duration,
                    hasTrack: hasTrack
                )
                self.onMusicStateChange?(state)
            } else if message.name == "organizaDownload" {
                let rawFilename = (dict["filename"] as? String) ?? "archivo"
                let base64 = (dict["base64"] as? String) ?? ""
                self.saveInlineDownload(suggestedFilename: rawFilename, base64: base64)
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
        let item = BrowserDownloadItem(
            filename: url.lastPathComponent,
            destinationURL: url,
            fractionCompleted: 1.0,
            isCompleted: true,
            errorMessage: nil
        )
        onDownloadRecorded?(item)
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
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        if let url = webView.url?.absoluteString {
            currentURLString = url
        }
        parseUnreadFromTitle(webView.title ?? "")
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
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
                self.recordCompletedDownload(url: url)
            }
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let message = error.localizedDescription
        let key = ObjectIdentifier(download)
        Task { @MainActor in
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

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "blob" || scheme == "data" {
                let escaped = url.absoluteString
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                webView.evaluateJavaScript("window.__organizaDownloadBlobURL && window.__organizaDownloadBlobURL(\"\(escaped)\", \"archivo\");")
                return nil
            }

            let host = url.host?.lowercased() ?? ""
            let allowedInApp =
                host.contains("login.microsoftonline.com") ||
                host.contains("login.live.com") ||
                host.contains("teams.microsoft.com") ||
                host.contains("outlook.live.com") ||
                host.contains("outlook.office.com") ||
                host.contains("outlook.office365.com") ||
                host.contains("accounts.google.com") ||
                host.contains("mail.google.com") ||
                host.contains("icloud.com") ||
                host.contains("appleid.apple.com") ||
                host.contains("idmsa.apple.com") ||
                host.contains("hostinger.com") ||
                host.contains("youtube.com") ||
                host.contains("odoo") ||
                tab == .mail
            if allowedInApp {
                webView.load(navigationAction.request)
            } else {
                if (scheme == "http" || scheme == "https"), let onOpenExternalURL {
                    onOpenExternalURL(url)
                } else {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        return nil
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
}

struct IsolatedWKWebViewRepresentable: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct WebWorkspaceContainer: View {
    @ObservedObject var controller: IsolatedWebController
    let title: String
    let configuredURL: String
    let sessionUUID: UUID
    let isConfigurableURL: Bool
    let onUpdateConfiguredURL: (String) -> Void

    init(
        controller: IsolatedWebController,
        title: String,
        configuredURL: String,
        sessionUUID: UUID,
        isConfigurableURL: Bool,
        onUpdateConfiguredURL: @escaping (String) -> Void
    ) {
        self.controller = controller
        self.title = title
        self.configuredURL = configuredURL
        self.sessionUUID = sessionUUID
        self.isConfigurableURL = isConfigurableURL
        self.onUpdateConfiguredURL = onUpdateConfiguredURL
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            IsolatedWKWebViewRepresentable(webView: controller.webView)
                .onChange(of: configuredURL) { _, newValue in
                    if isConfigurableURL {
                        controller.load(urlString: newValue)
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
                        .controlSize(.small)

                        Button("Ver aquí") {
                            controller.onOpenFileInBrowser?(toast.destinationURL)
                        }
                        .buttonStyle(.bordered)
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
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 2)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(OrganizaTheme.surfaceBg.opacity(0.96))
                        .shadow(color: Color.black.opacity(0.45), radius: 14, y: 6)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(OrganizaTheme.borderStrong, lineWidth: 1)
                )
                .padding(16)
            }
        }
    }
}

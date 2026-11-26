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

@MainActor
final class IsolatedWebController: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let tab: SidebarTab
    let webView: WKWebView
    let dataStore: WKWebsiteDataStore

    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var currentURLString = ""
    @Published var unreadCount = 0

    var onUnreadCountChange: ((SidebarTab, Int) -> Void)?
    var onWebNotification: ((SidebarTab, String, String) -> Void)?
    var onMusicStateChange: ((YouTubeMusicState) -> Void)?

    private var titleObservation: NSKeyValueObservation?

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
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        self.webView = webView
        self.currentURLString = initialURL

        super.init()

        let weakHandler = WeakScriptMessageHandler(delegate: self)
        contentController.add(weakHandler, name: "organizaNotify")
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
        guard let dict = message.body as? [String: Any] else { return }
        if message.name == "organizaNotify" {
            let title = (dict["title"] as? String) ?? ""
            let body = (dict["body"] as? String) ?? ""
            Task { @MainActor in
                self.onWebNotification?(self.tab, title, body)
            }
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
            Task { @MainActor in
                self.onMusicStateChange?(state)
            }
        }
    }

    // MARK: - WKNavigationDelegate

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

    // MARK: - WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            if url.host?.contains("login.microsoftonline.com") == true ||
                url.host?.contains("teams.microsoft.com") == true ||
                url.host?.contains("accounts.google.com") == true ||
                url.host?.contains("youtube.com") == true ||
                url.host?.contains("odoo") == true {
                webView.load(navigationAction.request)
            } else {
                NSWorkspace.shared.open(url)
            }
        }
        return nil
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

    @State private var editableURL: String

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
        _editableURL = State(initialValue: configuredURL)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    controller.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!controller.canGoBack)
                .buttonStyle(.borderless)

                Button {
                    controller.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!controller.canGoForward)
                .buttonStyle(.borderless)

                Button {
                    controller.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)

                Text(title)
                    .font(.headline)
                    .padding(.leading, 4)

                if isConfigurableURL {
                    TextField("URL del servidor", text: $editableURL)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 420)
                        .onSubmit {
                            onUpdateConfiguredURL(editableURL)
                            controller.load(urlString: editableURL)
                        }

                    Button("Ir") {
                        onUpdateConfiguredURL(editableURL)
                        controller.load(urlString: editableURL)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Text("Sesión aislada · \(sessionUUID.uuidString.prefix(8))")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if controller.isLoading {
                    ProgressView()
                        .controlSize(.small)
                }

                Button("Reiniciar sesión") {
                    controller.clearSession(reloadURL: configuredURL)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            IsolatedWKWebViewRepresentable(webView: controller.webView)
        }
        .onChange(of: configuredURL) { _, newValue in
            editableURL = newValue
            if isConfigurableURL {
                controller.load(urlString: newValue)
            }
        }
    }
}

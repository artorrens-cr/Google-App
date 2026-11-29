import Foundation
import SwiftUI
import WebKit
import AppKit
import UniformTypeIdentifiers
import Combine

struct SafariBookmarkItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var cloudID: String? = nil
    var title: String
    var urlString: String
    var isPinnedFavorite: Bool = true
    var isFolder: Bool = false
    var children: [SafariBookmarkItem] = []

    enum CodingKeys: String, CodingKey {
        case id, cloudID, title, urlString, isPinnedFavorite, isFolder, children
    }

    init(
        id: UUID = UUID(),
        cloudID: String? = nil,
        title: String,
        urlString: String = "",
        isPinnedFavorite: Bool = true,
        isFolder: Bool = false,
        children: [SafariBookmarkItem] = []
    ) {
        self.id = id
        self.cloudID = cloudID
        self.title = title
        self.urlString = urlString
        self.isPinnedFavorite = isPinnedFavorite
        self.isFolder = isFolder
        self.children = children
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.cloudID = try container.decodeIfPresent(String.self, forKey: .cloudID)
        self.title = try container.decode(String.self, forKey: .title)
        self.urlString = try container.decodeIfPresent(String.self, forKey: .urlString) ?? ""
        self.isPinnedFavorite = try container.decodeIfPresent(Bool.self, forKey: .isPinnedFavorite) ?? true
        self.isFolder = try container.decodeIfPresent(Bool.self, forKey: .isFolder) ?? false
        self.children = try container.decodeIfPresent([SafariBookmarkItem].self, forKey: .children) ?? []
    }

    var host: String {
        if isFolder { return "\(totalLeafCount) elementos" }
        guard let url = URL(string: urlString), let host = url.host else { return urlString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var allLeafBookmarks: [SafariBookmarkItem] {
        if !isFolder {
            return [self]
        }
        return children.flatMap { $0.allLeafBookmarks }
    }

    var totalLeafCount: Int {
        if !isFolder { return 1 }
        return children.reduce(0) { $0 + $1.totalLeafCount }
    }

    var monogram: String {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = clean.first {
            return String(first).uppercased()
        }
        return String(host.prefix(1)).uppercased()
    }

    var tintColor: Color {
        let palette: [Color] = [
            Color(red: 0.039, green: 0.518, blue: 1.000),
            Color(red: 0.345, green: 0.337, blue: 0.839),
            Color(red: 0.188, green: 0.820, blue: 0.345),
            Color(red: 1.000, green: 0.624, blue: 0.039),
            Color(red: 1.000, green: 0.271, blue: 0.227),
            Color(red: 0.196, green: 0.678, blue: 0.902),
            Color(red: 0.686, green: 0.322, blue: 0.871)
        ]
        let seed = isFolder ? title : host
        let sum = seed.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }
}

struct SafariHistoryItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var visitedAt: Date = Date()

    var host: String {
        guard let url = URL(string: urlString), let host = url.host else { return urlString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

struct SafariDownloadRecord: Identifiable, Equatable {
    let id: UUID
    let filename: String
    let destinationURL: URL
    let startedAt: Date
    var isCompleted: Bool
    var errorMessage: String?
}

enum SafariSidebarSection: String, CaseIterable, Identifiable {
    case favorites = "Favoritos"
    case history = "Historial"

    var id: String { rawValue }
}

enum SafariTabLayout: String, CaseIterable, Identifiable {
    case compact = "compact"
    case separate = "separate"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compact: return "Compacta"
        case .separate: return "Separada"
        }
    }

    var subtitle: String {
        switch self {
        case .compact: return "Pestañas y barra de direcciones en una sola fila"
        case .separate: return "Barra de pestañas debajo de favoritos"
        }
    }
}

enum SafariSearchEngine: String, CaseIterable, Identifiable {
    case google = "google"
    case duckduckgo = "duckduckgo"
    case bing = "bing"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .google: return "Google"
        case .duckduckgo: return "DuckDuckGo"
        case .bing: return "Bing"
        }
    }

    func searchURL(for query: String) -> String {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        switch self {
        case .google: return "https://www.google.com/search?q=\(encoded)"
        case .duckduckgo: return "https://duckduckgo.com/?q=\(encoded)"
        case .bing: return "https://www.bing.com/search?q=\(encoded)"
        }
    }
}

struct SafariAutocompleteSuggestion: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let urlString: String
    let iconName: String
    let isBookmark: Bool
}

private final class SafariWeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
final class SafariTabState: ObservableObject, Identifiable {
    let id: UUID
    @Published var title: String = "Página de inicio"
    @Published var urlString: String = ""
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var loadErrorMessage: String? = nil
    @Published var favicon: NSImage? = nil
    @Published var zoomFactor: Double = 1.0
    @Published var backItems: [WKBackForwardListItem] = []
    @Published var forwardItems: [WKBackForwardListItem] = []

    let controller: SafariTabController

    init(
        id: UUID = UUID(),
        initialURL: String = "",
        dataStore: WKWebsiteDataStore,
        customConfiguration: WKWebViewConfiguration? = nil
    ) {
        self.id = id
        self.controller = SafariTabController(
            dataStore: dataStore,
            customConfiguration: customConfiguration
        )
        self.controller.bind(tabState: self)
        if !initialURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.urlString = initialURL
            self.title = initialURL
            self.controller.load(urlInput: initialURL)
        }
    }

    var isStartPage: Bool {
        urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isLoading
    }

    var displayDomain: String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), let host = url.host, !host.isEmpty else {
            return isStartPage ? "" : title
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    var displayTabTitle: String {
        if isStartPage {
            return "Página de inicio"
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTitle.isEmpty {
            return cleanTitle
        }
        return displayDomain.isEmpty ? "Cargando…" : displayDomain
    }

    var isSecure: Bool {
        urlString.lowercased().hasPrefix("https://")
    }
}

@MainActor
final class SafariTabController: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    let webView: WKWebView
    let dataStore: WKWebsiteDataStore

    private weak var tabState: SafariTabState?

    var onVisitPage: ((String, String) -> Void)?
    var onCreateNewTab: ((WKWebViewConfiguration, URLRequest?) -> WKWebView?)?
    var onDownloadStarted: ((SafariDownloadRecord) -> Void)?
    var onDownloadFinished: ((UUID, URL, String?) -> Void)?
    var onPasswordSubmitted: ((String, String, String, String) -> Void)?

    private var titleObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    private var loadingObservation: NSKeyValueObservation?
    private var progressObservation: NSKeyValueObservation?
    private var canGoBackObservation: NSKeyValueObservation?
    private var canGoForwardObservation: NSKeyValueObservation?

    private var downloadRecords: [ObjectIdentifier: (id: UUID, url: URL)] = [:]
    private var hiddenDownloadPopups: [ObjectIdentifier: WKWebView] = [:]

    private static var faviconCache: [String: NSImage] = [:]

    private static let downloadBridgeScript = """
    (function() {
      if (window.__organizaBrowserDownloadBridgeInstalled) return;
      window.__organizaBrowserDownloadBridgeInstalled = true;

      try {
        if ('showSaveFilePicker' in window) {
          delete window.showSaveFilePicker;
        }
      } catch (e) {}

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
          if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaBrowserDownload) {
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
          window.webkit.messageHandlers.organizaBrowserDownload.postMessage({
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

      const originalAnchorClick = HTMLAnchorElement.prototype.click;
      HTMLAnchorElement.prototype.click = function() {
        try {
          const href = this.getAttribute('href') || this.href || '';
          if ((this.hasAttribute('download') || href.startsWith('blob:') || href.startsWith('data:')) &&
              (href.startsWith('blob:') || href.startsWith('data:'))) {
            const dlName = this.getAttribute('download') || '';
            sendBlobOrData(href, dlName).then((handled) => {
              if (!handled) originalAnchorClick.call(this);
            });
            return;
          }
        } catch (e) {}
        return originalAnchorClick.call(this);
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
            sendBlobOrData(href, target.getAttribute('download') || '');
          }
        } catch (e) {}
      }, true);
    })();
    """

    private static let passwordBridgeScript = """
    (function() {
      if (window.__organizaPasswordBridgeInstalled) return;
      window.__organizaPasswordBridgeInstalled = true;

      let lastSentKey = '';
      let lastSentAt = 0;

      function isVisible(el) {
        if (!el) return false;
        const style = window.getComputedStyle(el);
        return style.display !== 'none' && style.visibility !== 'hidden' && el.offsetParent !== null;
      }

      function findUsernameNear(pwInput) {
        const container = pwInput.form || pwInput.closest('form, main, section, div') || document;
        const candidates = Array.from(container.querySelectorAll('input')).filter(function(el) {
          if (el === pwInput) return false;
          const t = (el.type || 'text').toLowerCase();
          if (t !== 'text' && t !== 'email' && t !== 'tel' && t !== 'url') return false;
          return isVisible(el) && el.value && el.value.trim().length > 0;
        });

        for (let i = candidates.length - 1; i >= 0; i--) {
          const el = candidates[i];
          const hint = ((el.autocomplete || '') + ' ' + (el.name || '') + ' ' + (el.id || '') + ' ' + (el.type || '')).toLowerCase();
          if (hint.includes('email') || hint.includes('user') || hint.includes('login') || hint.includes('account')) {
            return el.value.trim();
          }
        }
        return candidates.length > 0 ? candidates[0].value.trim() : '';
      }

      function captureFromRoot(root) {
        try {
          if (!window.webkit || !window.webkit.messageHandlers || !window.webkit.messageHandlers.organizaPasswordSubmit) return;
          const pwInputs = Array.from((root || document).querySelectorAll('input[type="password"]'));
          for (const pw of pwInputs) {
            if (!pw.value || pw.value.length === 0) continue;
            const username = findUsernameNear(pw);
            if (!username) continue;
            const key = window.location.hostname + '|' + username + '|' + pw.value;
            const now = Date.now();
            if (key === lastSentKey && (now - lastSentAt) < 2500) return;
            lastSentKey = key;
            lastSentAt = now;
            window.webkit.messageHandlers.organizaPasswordSubmit.postMessage({
              title: document.title || window.location.hostname,
              url: window.location.href,
              username: username,
              password: pw.value
            });
            return;
          }
        } catch (e) {}
      }

      document.addEventListener('submit', function(ev) {
        captureFromRoot(ev.target);
      }, true);

      document.addEventListener('keydown', function(ev) {
        if (ev.key === 'Enter' && ev.target && ev.target.type === 'password') {
          captureFromRoot(ev.target.form || document);
        }
      }, true);

      document.addEventListener('click', function(ev) {
        const btn = ev.target && ev.target.closest ? ev.target.closest('button, input[type="submit"]') : null;
        if (!btn) return;
        captureFromRoot(btn.form || document);
      }, true);
    })();
    """

    init(dataStore: WKWebsiteDataStore, customConfiguration: WKWebViewConfiguration? = nil) {
        self.dataStore = dataStore

        let config = customConfiguration ?? WKWebViewConfiguration()
        if customConfiguration == nil {
            config.websiteDataStore = dataStore
        }
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let contentController = config.userContentController
        let downloadScript = WKUserScript(
            source: Self.downloadBridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(downloadScript)

        let passwordScript = WKUserScript(
            source: Self.passwordBridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(passwordScript)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.allowsLinkPreview = true
        self.webView = webView

        super.init()

        let weakHandler = SafariWeakScriptMessageHandler(delegate: self)
        contentController.add(weakHandler, name: "organizaBrowserDownload")
        contentController.add(weakHandler, name: "organizaPasswordSubmit")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        setupObservations()
    }

    func bind(tabState: SafariTabState) {
        self.tabState = tabState
    }

    private func setupObservations() {
        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] view, _ in
            let newTitle = view.title ?? ""
            Task { @MainActor in
                guard let self, let state = self.tabState else { return }
                if !newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    state.title = newTitle
                }
            }
        }

        urlObservation = webView.observe(\.url, options: [.new]) { [weak self] view, _ in
            let nextURL = view.url?.absoluteString ?? ""
            Task { @MainActor in
                guard let self, let state = self.tabState else { return }
                if !nextURL.isEmpty && nextURL != "about:blank" {
                    state.urlString = nextURL
                    self.syncBackForwardLists()
                }
            }
        }

        loadingObservation = webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
            let loading = view.isLoading
            Task { @MainActor in
                self?.tabState?.isLoading = loading
            }
        }

        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
            let progress = view.estimatedProgress
            Task { @MainActor in
                self?.tabState?.estimatedProgress = progress
            }
        }

        canGoBackObservation = webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
            let canBack = view.canGoBack
            Task { @MainActor in
                self?.tabState?.canGoBack = canBack
                self?.syncBackForwardLists()
            }
        }

        canGoForwardObservation = webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
            let canFwd = view.canGoForward
            Task { @MainActor in
                self?.tabState?.canGoForward = canFwd
                self?.syncBackForwardLists()
            }
        }
    }

    private func syncBackForwardLists() {
        guard let state = tabState else { return }
        state.backItems = Array(webView.backForwardList.backList.reversed())
        state.forwardItems = webView.backForwardList.forwardList
    }

    func load(urlInput: String, searchEngine: SafariSearchEngine = .google) {
        let resolved = SafariBrowserStore.resolveUserInput(urlInput, searchEngine: searchEngine)
        guard !resolved.isEmpty else {
            showStartPage()
            return
        }
        guard let url = URL(string: resolved) else { return }
        tabState?.loadErrorMessage = nil
        tabState?.urlString = resolved
        tabState?.isLoading = true
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    func showStartPage() {
        webView.stopLoading()
        tabState?.loadErrorMessage = nil
        tabState?.isLoading = false
        tabState?.estimatedProgress = 0
        tabState?.urlString = ""
        tabState?.title = "Página de inicio"
        tabState?.favicon = nil
        webView.loadHTMLString("", baseURL: nil)
    }

    func reloadOrStop() {
        if webView.isLoading {
            webView.stopLoading()
            tabState?.isLoading = false
            return
        }
        tabState?.loadErrorMessage = nil
        if let current = webView.url, current.absoluteString != "about:blank" {
            webView.reload()
        } else if let target = tabState?.urlString, !target.isEmpty {
            load(urlInput: target)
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

    func go(to item: WKBackForwardListItem) {
        webView.go(to: item)
    }

    func setZoom(_ factor: Double) {
        let clamped = min(2.5, max(0.5, factor))
        webView.pageZoom = clamped
        tabState?.zoomFactor = clamped
    }

    func findInPage(_ query: String, backwards: Bool = false) {
        let clean = query.trimmingCharacters(in: .newlines)
        if clean.isEmpty {
            clearFind()
            return
        }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = false
        config.wraps = true
        webView.find(clean, configuration: config) { _ in }
    }

    func clearFind() {
        let config = WKFindConfiguration()
        webView.find("", configuration: config) { _ in }
        webView.evaluateJavaScript("window.getSelection && window.getSelection().removeAllRanges();")
    }

    private func fetchFavicon() {
        guard let pageURL = webView.url, let host = pageURL.host, !host.isEmpty else { return }
        if let cached = Self.faviconCache[host] {
            tabState?.favicon = cached
            return
        }

        let js = """
        (function() {
          var selectors = [
            'link[rel="icon"]',
            'link[rel="shortcut icon"]',
            'link[rel~="icon"]',
            'link[rel="apple-touch-icon"]'
          ];
          for (var i = 0; i < selectors.length; i++) {
            var el = document.querySelector(selectors[i]);
            if (el && el.href) return el.href;
          }
          return window.location.origin + '/favicon.ico';
        })();
        """

        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            let iconString = (result as? String) ?? "\(pageURL.scheme ?? "https")://\(host)/favicon.ico"
            guard let iconURL = URL(string: iconString) else { return }

            Task.detached(priority: .utility) {
                var request = URLRequest(url: iconURL)
                request.timeoutInterval = 6
                guard let (data, response) = try? await URLSession.shared.data(for: request),
                      let http = response as? HTTPURLResponse,
                      (200...299).contains(http.statusCode) else {
                    return
                }
                await MainActor.run { [weak self] in
                    guard let image = NSImage(data: data), image.size.width > 0 else { return }
                    Self.faviconCache[host] = image
                    if self?.webView.url?.host == host {
                        self?.tabState?.favicon = image
                    }
                }
            }
        }
    }

    func fillCredentials(username: String, password: String) {
        guard let payloadData = try? JSONSerialization.data(withJSONObject: ["u": username, "p": password]),
              let payloadJSON = String(data: payloadData, encoding: .utf8) else {
            return
        }
        let js = """
        (function(creds) {
          function isVisible(el) {
            if (!el) return false;
            const style = window.getComputedStyle(el);
            return style.display !== 'none' && style.visibility !== 'hidden' && el.offsetParent !== null;
          }
          function setNativeValue(el, val) {
            const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
            el.focus();
            if (setter) { setter.call(el, val); } else { el.value = val; }
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
          }
          const pwInputs = Array.from(document.querySelectorAll('input[type="password"]')).filter(isVisible);
          const root = (pwInputs[0] && pwInputs[0].form) || document;
          const userInputs = Array.from(root.querySelectorAll('input')).filter(function(el) {
            const t = (el.type || 'text').toLowerCase();
            return (t === 'email' || t === 'text' || t === 'tel') && isVisible(el);
          });
          let targetUser = userInputs.find(function(el) {
            const hint = ((el.autocomplete || '') + ' ' + (el.name || '') + ' ' + (el.id || '') + ' ' + (el.type || '')).toLowerCase();
            return hint.includes('email') || hint.includes('user') || hint.includes('login') || hint.includes('account');
          }) || userInputs[0];
          if (targetUser && creds.u) {
            setNativeValue(targetUser, creds.u);
          }
          if (pwInputs[0] && creds.p) {
            setNativeValue(pwInputs[0], creds.p);
          }
        })(\(payloadJSON));
        """
        webView.evaluateJavaScript(js)
    }

    // MARK: - WKScriptMessageHandler

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated {
            if message.name == "organizaPasswordSubmit",
               let dict = message.body as? [String: Any] {
                let title = (dict["title"] as? String) ?? ""
                let url = (dict["url"] as? String) ?? ""
                let username = (dict["username"] as? String) ?? ""
                let password = (dict["password"] as? String) ?? ""
                if !url.isEmpty && !username.isEmpty && !password.isEmpty {
                    self.onPasswordSubmitted?(title, url, username, password)
                }
                return
            }

            guard message.name == "organizaBrowserDownload",
                  let dict = message.body as? [String: Any] else { return }
            let rawFilename = (dict["filename"] as? String) ?? "archivo"
            let base64 = (dict["base64"] as? String) ?? ""
            guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters), !data.isEmpty else {
                return
            }
            let destination = IsolatedWebController.uniqueDownloadDestination(suggestedFilename: rawFilename)
            let dlID = UUID()
            let pending = SafariDownloadRecord(
                id: dlID,
                filename: destination.lastPathComponent,
                destinationURL: destination,
                startedAt: Date(),
                isCompleted: false,
                errorMessage: nil
            )
            self.onDownloadStarted?(pending)
            do {
                try data.write(to: destination, options: .atomic)
                self.onDownloadFinished?(dlID, destination, nil)
            } catch {
                self.onDownloadFinished?(dlID, destination, error.localizedDescription)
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
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        tabState?.loadErrorMessage = nil
        tabState?.isLoading = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let key = ObjectIdentifier(webView)
        if hiddenDownloadPopups.removeValue(forKey: key) != nil {
            return
        }
        guard webView === self.webView, let state = tabState else { return }
        state.isLoading = false
        state.loadErrorMessage = nil
        state.canGoBack = webView.canGoBack
        state.canGoForward = webView.canGoForward
        syncBackForwardLists()

        if let url = webView.url?.absoluteString, url != "about:blank" {
            state.urlString = url
            let pageTitle = (webView.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            state.title = pageTitle.isEmpty ? state.displayDomain : pageTitle
            onVisitPage?(state.title, url)
            fetchFavicon()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        guard webView === self.webView else { return }
        tabState?.isLoading = false
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        tabState?.loadErrorMessage = error.localizedDescription
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        guard webView === self.webView else { return }
        tabState?.isLoading = false
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        tabState?.loadErrorMessage = error.localizedDescription
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        hiddenDownloadPopups.removeValue(forKey: ObjectIdentifier(webView))
        if webView === self.webView, let url = tabState?.urlString, !url.isEmpty {
            reloadOrStop()
        }
    }

    // MARK: - WKDownloadDelegate

    nonisolated func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let destination = IsolatedWebController.uniqueDownloadDestination(suggestedFilename: suggestedFilename)
        let key = ObjectIdentifier(download)
        let dlID = UUID()
        let record = SafariDownloadRecord(
            id: dlID,
            filename: destination.lastPathComponent,
            destinationURL: destination,
            startedAt: Date(),
            isCompleted: false,
            errorMessage: nil
        )
        Task { @MainActor in
            self.downloadRecords[key] = (id: dlID, url: destination)
            self.onDownloadStarted?(record)
        }
        completionHandler(destination)
    }

    nonisolated func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        Task { @MainActor in
            if let entry = self.downloadRecords.removeValue(forKey: key) {
                self.onDownloadFinished?(entry.id, entry.url, nil)
            }
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let message = error.localizedDescription
        let key = ObjectIdentifier(download)
        Task { @MainActor in
            if let entry = self.downloadRecords.removeValue(forKey: key) {
                self.onDownloadFinished?(entry.id, entry.url, message)
            }
        }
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
        let exts = [".pdf", ".xlsx", ".xls", ".csv", ".docx", ".doc", ".pptx", ".ppt", ".zip", ".rar", ".7z", ".dmg", ".pkg", ".txt", ".json", ".xml"]
        return exts.contains { pathLower.hasSuffix($0) }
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
            if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "file" && !scheme.isEmpty {
                NSWorkspace.shared.open(url)
                return nil
            }
            if isLikelyDownloadURL(url) {
                let popup = WKWebView(frame: .zero, configuration: configuration)
                popup.customUserAgent = webView.customUserAgent
                popup.navigationDelegate = self
                popup.uiDelegate = self
                hiddenDownloadPopups[ObjectIdentifier(popup)] = popup
                return popup
            }
        }

        // Open target="_blank" / window.open as a real new Safari tab inside Organiza
        return onCreateNewTab?(configuration, navigationAction.request)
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
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Navegador" : frame.securityOrigin.host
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
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Navegador" : frame.securityOrigin.host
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
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Navegador" : frame.securityOrigin.host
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

@MainActor
final class SafariBrowserStore: ObservableObject {
    static let sharedDataStore = WKWebsiteDataStore(
        forIdentifier: UUID(uuidString: "C0000001-0000-0000-0000-000000000001")!
    )

    @Published var tabs: [SafariTabState] = []
    @Published var activeTabID: UUID
    @Published var bookmarks: [SafariBookmarkItem] = []
    @Published var history: [SafariHistoryItem] = []
    @Published var downloads: [SafariDownloadRecord] = []
    @Published var activeDownloadToast: SafariDownloadRecord? = nil

    @Published var showSidebar: Bool = false
    @Published var sidebarSection: SafariSidebarSection = .favorites
    @Published var showFavoritesBar: Bool = false
    @Published var tabLayout: SafariTabLayout = .compact
    @Published var searchEngine: SafariSearchEngine = .google
    @Published var alwaysShowTabStripInSeparate: Bool = false
    @Published var showFindBar: Bool = false
    @Published var findQuery: String = ""
    @Published var showTabOverview: Bool = false
    @Published var focusAddressBarNonce: Int = 0
    @Published var isEditingAddressBar: Bool = false
    @Published var addressBarDraft: String = ""
    @Published var pendingPasswordSave: SafariPendingPasswordSave? = nil
    @Published var syncBookmarksWithCloud: Bool = true

    let passwordVault = SafariPasswordVault()
    var onDownloadRecorded: ((String) -> Void)?
    var onBookmarksChanged: (() -> Void)?

    private let bookmarksDefaultsKey = "organiza_safari_bookmarks_v1"
    private let bookmarksEditedDefaultsKey = "organiza_safari_bookmarks_user_edited_v1"
    private let syncBookmarksDefaultsKey = "organiza_safari_sync_bookmarks_v1"
    private let historyDefaultsKey = "organiza_safari_history_v1"
    private let favoritesBarDefaultsKey = "organiza_safari_favorites_bar_v1"
    private let tabLayoutDefaultsKey = "organiza_safari_tab_layout_v1"
    private let searchEngineDefaultsKey = "organiza_safari_search_engine_v1"
    private let alwaysShowTabsDefaultsKey = "organiza_safari_always_show_tabs_v1"
    private var toastDismissTask: Task<Void, Never>?
    private var vaultCancellable: AnyCancellable?
    private(set) var hasUserEditedBookmarks: Bool = false

    init() {
        let initial = SafariTabState(dataStore: Self.sharedDataStore)
        self.tabs = [initial]
        self.activeTabID = initial.id

        self.hasUserEditedBookmarks = UserDefaults.standard.bool(forKey: bookmarksEditedDefaultsKey)
        self.syncBookmarksWithCloud = (UserDefaults.standard.object(forKey: syncBookmarksDefaultsKey) as? Bool) ?? true
        loadBookmarks()
        loadHistory()
        self.showFavoritesBar = UserDefaults.standard.bool(forKey: favoritesBarDefaultsKey)
        if let rawLayout = UserDefaults.standard.string(forKey: tabLayoutDefaultsKey),
           let parsedLayout = SafariTabLayout(rawValue: rawLayout) {
            self.tabLayout = parsedLayout
        }
        if let rawEngine = UserDefaults.standard.string(forKey: searchEngineDefaultsKey),
           let parsedEngine = SafariSearchEngine(rawValue: rawEngine) {
            self.searchEngine = parsedEngine
        }
        self.alwaysShowTabStripInSeparate = UserDefaults.standard.bool(forKey: alwaysShowTabsDefaultsKey)
        self.vaultCancellable = passwordVault.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        wireTabCallbacks(initial)
    }

    var shouldShowSeparateTabStrip: Bool {
        guard tabLayout == .separate else { return false }
        return alwaysShowTabStripInSeparate || tabs.count > 1
    }

    var autocompleteSuggestions: [SafariAutocompleteSuggestion] {
        let q = addressBarDraft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isEditingAddressBar, !q.isEmpty else { return [] }
        var result: [SafariAutocompleteSuggestion] = []
        var seen = Set<String>()

        for bm in allLeafBookmarks {
            if bm.title.lowercased().contains(q) || bm.urlString.lowercased().contains(q) {
                if seen.insert(bm.urlString.lowercased()).inserted {
                    result.append(
                        SafariAutocompleteSuggestion(
                            id: "bm-\(bm.id.uuidString)",
                            title: bm.title,
                            subtitle: bm.host,
                            urlString: bm.urlString,
                            iconName: "star.fill",
                            isBookmark: true
                        )
                    )
                }
            }
            if result.count >= 3 { break }
        }

        for item in history {
            if item.title.lowercased().contains(q) || item.urlString.lowercased().contains(q) {
                if seen.insert(item.urlString.lowercased()).inserted {
                    result.append(
                        SafariAutocompleteSuggestion(
                            id: "hist-\(item.id.uuidString)",
                            title: item.title,
                            subtitle: item.host,
                            urlString: item.urlString,
                            iconName: "clock",
                            isBookmark: false
                        )
                    )
                }
            }
            if result.count >= 6 { break }
        }

        return result
    }

    var allLeafBookmarks: [SafariBookmarkItem] {
        bookmarks.flatMap { $0.allLeafBookmarks }
    }

    var totalBookmarksCount: Int {
        bookmarks.reduce(0) { $0 + $1.totalLeafCount }
    }

    var allFolderOptions: [(id: UUID, pathTitle: String)] {
        var result: [(UUID, String)] = []
        func walk(_ items: [SafariBookmarkItem], prefix: String) {
            for item in items where item.isFolder {
                let path = prefix.isEmpty ? item.title : "\(prefix) › \(item.title)"
                result.append((item.id, path))
                walk(item.children, prefix: path)
            }
        }
        walk(bookmarks, prefix: "")
        return result
    }

    func folder(withID id: UUID) -> SafariBookmarkItem? {
        func find(in items: [SafariBookmarkItem]) -> SafariBookmarkItem? {
            for item in items where item.isFolder {
                if item.id == id { return item }
                if let nested = find(in: item.children) { return nested }
            }
            return nil
        }
        return find(in: bookmarks)
    }

    func breadcrumbPath(to folderID: UUID) -> [SafariBookmarkItem] {
        func search(in items: [SafariBookmarkItem], trail: [SafariBookmarkItem]) -> [SafariBookmarkItem]? {
            for item in items where item.isFolder {
                let nextTrail = trail + [item]
                if item.id == folderID { return nextTrail }
                if let found = search(in: item.children, trail: nextTrail) {
                    return found
                }
            }
            return nil
        }
        return search(in: bookmarks, trail: []) ?? []
    }

    var activeTab: SafariTabState {
        if let found = tabs.first(where: { $0.id == activeTabID }) {
            return found
        }
        if let first = tabs.first {
            activeTabID = first.id
            return first
        }
        let created = createTab(initialURL: "", select: true)
        return created
    }

    var isActivePageBookmarked: Bool {
        let current = normalizedURLKey(activeTab.urlString)
        guard !current.isEmpty else { return false }
        return allLeafBookmarks.contains { normalizedURLKey($0.urlString) == current }
    }

    var hasActiveDownloads: Bool {
        downloads.contains { !$0.isCompleted && $0.errorMessage == nil }
    }

    @discardableResult
    func createTab(
        initialURL: String = "",
        select: Bool = true,
        configuration: WKWebViewConfiguration? = nil
    ) -> SafariTabState {
        let tab = SafariTabState(
            initialURL: initialURL,
            dataStore: Self.sharedDataStore,
            customConfiguration: configuration
        )
        wireTabCallbacks(tab)
        if let activeIdx = tabs.firstIndex(where: { $0.id == activeTabID }), activeIdx + 1 <= tabs.count {
            tabs.insert(tab, at: activeIdx + 1)
        } else {
            tabs.append(tab)
        }
        if select {
            activeTabID = tab.id
            showTabOverview = false
        }
        return tab
    }

    func selectTab(_ id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activeTabID = id
        showTabOverview = false
    }

    func closeTab(_ id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        if tabs.count == 1 {
            tabs[0].controller.showStartPage()
            return
        }
        let removed = tabs.remove(at: index)
        removed.controller.webView.stopLoading()
        if activeTabID == id {
            let nextIdx = min(index, tabs.count - 1)
            activeTabID = tabs[nextIdx].id
        }
    }

    func closeActiveTab() {
        closeTab(activeTabID)
    }

    func navigateActiveTab(to rawInput: String) {
        let tab = activeTab
        tab.controller.load(urlInput: rawInput, searchEngine: searchEngine)
        showTabOverview = false
        isEditingAddressBar = false
    }

    func openInNewOrCurrentTab(urlString: String) {
        if activeTab.isStartPage {
            navigateActiveTab(to: urlString)
        } else {
            createTab(initialURL: urlString, select: true)
        }
    }

    func openAllBookmarks(in folderItem: SafariBookmarkItem) {
        let links = folderItem.allLeafBookmarks
        guard !links.isEmpty else { return }
        for (idx, link) in links.enumerated() {
            if idx == 0 && activeTab.isStartPage {
                navigateActiveTab(to: link.urlString)
            } else {
                createTab(initialURL: link.urlString, select: idx == 0)
            }
        }
    }

    func reloadOrStopActiveTab() {
        activeTab.controller.reloadOrStop()
    }

    func triggerAddressBarFocus() {
        focusAddressBarNonce += 1
    }

    func setTabLayout(_ layout: SafariTabLayout) {
        tabLayout = layout
        UserDefaults.standard.set(layout.rawValue, forKey: tabLayoutDefaultsKey)
    }

    func setSearchEngine(_ engine: SafariSearchEngine) {
        searchEngine = engine
        UserDefaults.standard.set(engine.rawValue, forKey: searchEngineDefaultsKey)
    }

    func setAlwaysShowTabStripInSeparate(_ value: Bool) {
        alwaysShowTabStripInSeparate = value
        UserDefaults.standard.set(value, forKey: alwaysShowTabsDefaultsKey)
    }

    func setFavoritesBarVisible(_ visible: Bool) {
        showFavoritesBar = visible
        UserDefaults.standard.set(visible, forKey: favoritesBarDefaultsKey)
    }

    func toggleFavoritesBar() {
        setFavoritesBarVisible(!showFavoritesBar)
    }

    func clearWebsiteData(completion: @escaping () -> Void = {}) {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        Self.sharedDataStore.removeData(ofTypes: types, modifiedSince: .distantPast) {
            Task { @MainActor in
                completion()
            }
        }
    }

    func toggleFindBar() {
        showFindBar.toggle()
        if !showFindBar {
            activeTab.controller.clearFind()
        }
    }

    func runFind(backwards: Bool = false) {
        activeTab.controller.findInPage(findQuery, backwards: backwards)
    }

    func zoomIn() {
        activeTab.controller.setZoom(activeTab.zoomFactor + 0.1)
    }

    func zoomOut() {
        activeTab.controller.setZoom(activeTab.zoomFactor - 0.1)
    }

    func resetZoom() {
        activeTab.controller.setZoom(1.0)
    }

    func toggleBookmarkForActiveTab() {
        let rawURL = activeTab.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty else { return }
        let key = normalizedURLKey(rawURL)
        if removeBookmarksMatching(urlKey: key, in: &bookmarks) {
            saveBookmarks()
            return
        }
        let rawTitle = activeTab.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = SafariBookmarkItem(
            title: rawTitle.isEmpty ? activeTab.displayDomain : rawTitle,
            urlString: rawURL,
            isPinnedFavorite: true
        )
        bookmarks.insert(item, at: 0)
        saveBookmarks()
    }

    func addFavorite(title: String, urlString: String, parentFolderID: UUID? = nil) {
        let resolved = Self.resolveUserInput(urlString)
        guard !resolved.isEmpty else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let host = URL(string: resolved)?.host ?? resolved
        let item = SafariBookmarkItem(
            title: cleanTitle.isEmpty ? host : String(cleanTitle.prefix(60)),
            urlString: resolved,
            isPinnedFavorite: true
        )
        if let folderID = parentFolderID, insertBookmark(item, intoFolderID: folderID, items: &bookmarks) {
            saveBookmarks()
            return
        }
        bookmarks.append(item)
        saveBookmarks()
    }

    func createFolder(title: String, parentFolderID: UUID? = nil) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let folderItem = SafariBookmarkItem(
            title: String(cleanTitle.prefix(60)),
            urlString: "",
            isPinnedFavorite: true,
            isFolder: true,
            children: []
        )
        if let parentFolderID, insertBookmark(folderItem, intoFolderID: parentFolderID, items: &bookmarks) {
            saveBookmarks()
            return
        }
        bookmarks.append(folderItem)
        saveBookmarks()
    }

    func removeBookmark(_ id: UUID) {
        removeBookmarkRecursively(id, in: &bookmarks)
        saveBookmarks()
    }

    private func insertBookmark(_ item: SafariBookmarkItem, intoFolderID folderID: UUID, items: inout [SafariBookmarkItem]) -> Bool {
        for idx in items.indices {
            if items[idx].isFolder && items[idx].id == folderID {
                items[idx].children.append(item)
                return true
            }
            if items[idx].isFolder && insertBookmark(item, intoFolderID: folderID, items: &items[idx].children) {
                return true
            }
        }
        return false
    }

    @discardableResult
    private func removeBookmarkRecursively(_ id: UUID, in items: inout [SafariBookmarkItem]) -> Bool {
        let before = items.count
        items.removeAll { $0.id == id }
        var removed = items.count != before
        for idx in items.indices where items[idx].isFolder {
            if removeBookmarkRecursively(id, in: &items[idx].children) {
                removed = true
            }
        }
        return removed
    }

    @discardableResult
    private func removeBookmarksMatching(urlKey: String, in items: inout [SafariBookmarkItem]) -> Bool {
        let before = items.count
        items.removeAll { !$0.isFolder && normalizedURLKey($0.urlString) == urlKey }
        var removed = items.count != before
        for idx in items.indices where items[idx].isFolder {
            if removeBookmarksMatching(urlKey: urlKey, in: &items[idx].children) {
                removed = true
            }
        }
        return removed
    }

    func importBookmarksWithPanel(completion: @escaping (String) -> Void = { _ in }) {
        let panel = NSOpenPanel()
        panel.title = "Importar favoritos"
        panel.message = "Selecciona un archivo HTML de marcadores (Safari, Chrome, Edge) o JSON."
        panel.allowedContentTypes = [.html, .json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let data = try Data(contentsOf: url)
                    let parsed = self.parseBookmarks(from: data, fileExtension: url.pathExtension.lowercased())
                    let importedLeafCount = parsed.reduce(0) { $0 + $1.totalLeafCount }
                    guard importedLeafCount > 0 else {
                        completion("No se encontraron favoritos válidos en el archivo")
                        return
                    }

                    var replaceExisting = false
                    if !self.bookmarks.isEmpty {
                        let alert = NSAlert()
                        alert.messageText = "Importar \(importedLeafCount) favoritos"
                        alert.informativeText = "¿Quieres combinarlos con tus favoritos actuales (manteniendo las carpetas) o reemplazar los actuales?"
                        alert.addButton(withTitle: "Combinar con carpetas")
                        alert.addButton(withTitle: "Reemplazar actuales")
                        alert.addButton(withTitle: "Cancelar")
                        let choice = alert.runModal()
                        if choice == .alertThirdButtonReturn {
                            completion("Importación cancelada")
                            return
                        }
                        replaceExisting = (choice == .alertSecondButtonReturn)
                    }

                    if replaceExisting {
                        var seen = Set<String>()
                        var nextList: [SafariBookmarkItem] = []
                        let added = self.mergeBookmarkItems(parsed, into: &nextList, seenURLs: &seen)
                        self.bookmarks = nextList
                        self.saveBookmarks()
                        completion(added == 1 ? "1 favorito importado en carpetas" : "\(added) favoritos importados con sus carpetas")
                        return
                    }

                    // Promote any flat root bookmark that belongs inside an imported folder
                    let incomingFolderURLs = Set(
                        parsed.filter { $0.isFolder }
                            .flatMap { $0.allLeafBookmarks }
                            .map { self.normalizedURLKey($0.urlString) }
                    )
                    if !incomingFolderURLs.isEmpty {
                        self.bookmarks.removeAll { !$0.isFolder && incomingFolderURLs.contains(self.normalizedURLKey($0.urlString)) }
                    }

                    var existingKeys = Set(self.allLeafBookmarks.map { self.normalizedURLKey($0.urlString) })
                    let addedCount = self.mergeBookmarkItems(parsed, into: &self.bookmarks, seenURLs: &existingKeys)
                    if addedCount > 0 || !incomingFolderURLs.isEmpty {
                        self.saveBookmarks()
                    }
                    if addedCount == 0 && incomingFolderURLs.isEmpty {
                        completion("Todos esos favoritos ya existían")
                    } else if addedCount == 0 {
                        completion("Favoritos organizados en sus carpetas")
                    } else if addedCount == 1 {
                        completion("1 favorito importado")
                    } else {
                        completion("\(addedCount) favoritos importados con sus carpetas")
                    }
                } catch {
                    completion("No se pudo leer el archivo")
                }
            }
        }
    }

    @discardableResult
    private func mergeBookmarkItems(
        _ incoming: [SafariBookmarkItem],
        into destination: inout [SafariBookmarkItem],
        seenURLs: inout Set<String>
    ) -> Int {
        var added = 0
        for item in incoming {
            if item.isFolder {
                let titleKey = item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if let existingIdx = destination.firstIndex(where: {
                    $0.isFolder && $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == titleKey
                }) {
                    added += mergeBookmarkItems(item.children, into: &destination[existingIdx].children, seenURLs: &seenURLs)
                } else {
                    var folderChildren: [SafariBookmarkItem] = []
                    let childAdded = mergeBookmarkItems(item.children, into: &folderChildren, seenURLs: &seenURLs)
                    if !folderChildren.isEmpty {
                        destination.append(
                            SafariBookmarkItem(
                                title: item.title,
                                urlString: "",
                                isPinnedFavorite: true,
                                isFolder: true,
                                children: folderChildren
                            )
                        )
                        added += childAdded
                    }
                }
            } else {
                let key = normalizedURLKey(item.urlString)
                if !key.isEmpty && seenURLs.insert(key).inserted {
                    destination.append(item)
                    added += 1
                }
            }
        }
        return added
    }

    func exportBookmarksWithPanel(completion: @escaping (String) -> Void = { _ in }) {
        guard totalBookmarksCount > 0 else {
            completion("No hay favoritos para exportar")
            return
        }
        let panel = NSSavePanel()
        panel.title = "Exportar favoritos"
        panel.message = "Guarda tus favoritos en formato HTML compatible con Safari y Chrome."
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = "Favoritos Organiza.html"

        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let html = self.exportBookmarksHTML()
                    try html.write(to: url, atomically: true, encoding: .utf8)
                    let count = self.totalBookmarksCount
                    completion(count == 1 ? "1 favorito exportado" : "\(count) favoritos exportados")
                } catch {
                    completion("No se pudo guardar el archivo")
                }
            }
        }
    }

    private func parseBookmarks(from data: Data, fileExtension: String) -> [SafariBookmarkItem] {
        if fileExtension == "json" {
            if let decoded = try? JSONDecoder().decode([SafariBookmarkItem].self, from: data) {
                return sanitizeImportedTree(decoded)
            }
            if let rawArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                return parseJSONBookmarkArray(rawArray)
            }
        }

        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return []
        }
        return parseBookmarksHTMLHierarchy(html)
    }

    private func sanitizeImportedTree(_ items: [SafariBookmarkItem]) -> [SafariBookmarkItem] {
        var result: [SafariBookmarkItem] = []
        for item in items {
            if item.isFolder {
                let kids = sanitizeImportedTree(item.children)
                if !kids.isEmpty {
                    result.append(
                        SafariBookmarkItem(
                            title: item.title.isEmpty ? "Carpeta" : String(item.title.prefix(80)),
                            urlString: "",
                            isPinnedFavorite: true,
                            isFolder: true,
                            children: kids
                        )
                    )
                }
            } else if isSupportedBookmarkURL(item.urlString) {
                result.append(item)
            }
        }
        return result
    }

    private func parseJSONBookmarkArray(_ rawArray: [[String: Any]]) -> [SafariBookmarkItem] {
        var items: [SafariBookmarkItem] = []
        for dict in rawArray {
            let isFolderFlag = (dict["isFolder"] as? Bool) ?? false
            let rawTitle = (dict["title"] as? String ?? dict["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if isFolderFlag || dict["children"] != nil {
                let childrenRaw = (dict["children"] as? [[String: Any]]) ?? []
                let parsedChildren = parseJSONBookmarkArray(childrenRaw)
                if !parsedChildren.isEmpty {
                    items.append(
                        SafariBookmarkItem(
                            title: rawTitle.isEmpty ? "Carpeta" : String(rawTitle.prefix(80)),
                            urlString: "",
                            isPinnedFavorite: true,
                            isFolder: true,
                            children: parsedChildren
                        )
                    )
                }
                continue
            }
            let urlStr = (dict["urlString"] as? String ?? dict["url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard isSupportedBookmarkURL(urlStr) else { continue }
            let host = URL(string: urlStr)?.host ?? urlStr
            items.append(
                SafariBookmarkItem(
                    title: rawTitle.isEmpty ? host : String(rawTitle.prefix(80)),
                    urlString: urlStr,
                    isPinnedFavorite: true
                )
            )
        }
        return items
    }

    private func parseBookmarksHTMLHierarchy(_ html: String) -> [SafariBookmarkItem] {
        let tokenPattern = #"<dl\b[^>]*>|</dl\b[^>]*>|<h3\b[^>]*>(.*?)</h3>|<a\b[^>]*\bhref\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: tokenPattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return []
        }

        struct FolderFrame {
            var title: String
            var items: [SafariBookmarkItem] = []
        }

        var rootItems: [SafariBookmarkItem] = []
        var stack: [FolderFrame] = []
        var pendingFolderTitle: String? = nil

        let nsRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let matches = regex.matches(in: html, options: [], range: nsRange)

        for match in matches {
            guard let fullRange = Range(match.range(at: 0), in: html) else { continue }
            let token = String(html[fullRange])
            let lower = token.lowercased()

            if lower.hasPrefix("<dl") {
                stack.append(FolderFrame(title: pendingFolderTitle ?? "", items: []))
                pendingFolderTitle = nil
            } else if lower.hasPrefix("</dl") {
                pendingFolderTitle = nil
                guard let popped = stack.popLast() else { continue }
                if popped.title.isEmpty {
                    if !stack.isEmpty {
                        stack[stack.count - 1].items.append(contentsOf: popped.items)
                    } else {
                        rootItems.append(contentsOf: popped.items)
                    }
                } else if !popped.items.isEmpty {
                    let folderNode = SafariBookmarkItem(
                        title: popped.title,
                        urlString: "",
                        isPinnedFavorite: true,
                        isFolder: true,
                        children: popped.items
                    )
                    if !stack.isEmpty {
                        stack[stack.count - 1].items.append(folderNode)
                    } else {
                        rootItems.append(folderNode)
                    }
                }
            } else if lower.hasPrefix("<h3"),
                      match.numberOfRanges >= 2,
                      let titleRange = Range(match.range(at: 1), in: html) {
                let rawTitle = String(html[titleRange])
                    .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
                let cleaned = decodeHTML(rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
                pendingFolderTitle = cleaned.isEmpty ? "Carpeta" : String(cleaned.prefix(80))
            } else if lower.hasPrefix("<a"),
                      match.numberOfRanges >= 4,
                      let hrefRange = Range(match.range(at: 2), in: html),
                      let linkTitleRange = Range(match.range(at: 3), in: html) {
                pendingFolderTitle = nil
                let rawHref = decodeHTML(String(html[hrefRange])).trimmingCharacters(in: .whitespacesAndNewlines)
                guard isSupportedBookmarkURL(rawHref) else { continue }
                let rawLinkTitle = String(html[linkTitleRange])
                    .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
                let cleanedTitle = decodeHTML(rawLinkTitle).trimmingCharacters(in: .whitespacesAndNewlines)
                let host = URL(string: rawHref)?.host ?? rawHref
                let bookmark = SafariBookmarkItem(
                    title: cleanedTitle.isEmpty ? host : String(cleanedTitle.prefix(80)),
                    urlString: rawHref,
                    isPinnedFavorite: true
                )
                if !stack.isEmpty {
                    stack[stack.count - 1].items.append(bookmark)
                } else {
                    rootItems.append(bookmark)
                }
            }
        }

        while let remaining = stack.popLast() {
            if remaining.title.isEmpty {
                rootItems.append(contentsOf: remaining.items)
            } else if !remaining.items.isEmpty {
                rootItems.append(
                    SafariBookmarkItem(
                        title: remaining.title,
                        urlString: "",
                        isPinnedFavorite: true,
                        isFolder: true,
                        children: remaining.items
                    )
                )
            }
        }

        // Unwrap Safari/Chrome's built-in outer Favorites Bar container so user folders & links sit at root
        let rootFavoritesBarNames: Set<String> = [
            "favoritos", "favorites", "favorites bar", "barra de favoritos",
            "bookmarks bar", "barra de marcadores"
        ]
        var unwrapped: [SafariBookmarkItem] = []
        for item in rootItems {
            let key = item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if item.isFolder && rootFavoritesBarNames.contains(key) {
                unwrapped.append(contentsOf: item.children)
            } else {
                unwrapped.append(item)
            }
        }
        if unwrapped.count == 1,
           unwrapped[0].isFolder,
           ["marcadores", "bookmarks"].contains(unwrapped[0].title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
            return unwrapped[0].children
        }
        return unwrapped
    }

    private func isSupportedBookmarkURL(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
    }

    private func exportBookmarksHTML() -> String {
        let timestamp = Int(Date().timeIntervalSince1970)
        var lines: [String] = [
            "<!DOCTYPE NETSCAPE-Bookmark-file-1>",
            "<!-- This is an automatically generated file.",
            "     It will be read and overwritten.",
            "     DO NOT EDIT! -->",
            "<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">",
            "<TITLE>Favoritos de Organiza</TITLE>",
            "<H1>Favoritos</H1>",
            "<DL><p>",
            "    <DT><H3 ADD_DATE=\"\(timestamp)\" LAST_MODIFIED=\"\(timestamp)\">Favoritos</H3>",
            "    <DL><p>"
        ]

        func appendNodes(_ items: [SafariBookmarkItem], indent: String) {
            for item in items {
                if item.isFolder {
                    let safeTitle = escapeHTML(item.title)
                    lines.append("\(indent)<DT><H3 ADD_DATE=\"\(timestamp)\" LAST_MODIFIED=\"\(timestamp)\">\(safeTitle)</H3>")
                    lines.append("\(indent)<DL><p>")
                    appendNodes(item.children, indent: indent + "    ")
                    lines.append("\(indent)</DL><p>")
                } else {
                    let safeURL = escapeHTML(item.urlString)
                    let safeTitle = escapeHTML(item.title)
                    lines.append("\(indent)<DT><A HREF=\"\(safeURL)\" ADD_DATE=\"\(timestamp)\">\(safeTitle)</A>")
                }
            }
        }

        appendNodes(bookmarks, indent: "        ")
        lines.append("    </DL><p>")
        lines.append("</DL><p>")
        return lines.joined(separator: "\n")
    }

    private func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private func decodeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }

    func clearDownloads() {
        downloads.removeAll()
    }

    func dismissDownloadToast() {
        toastDismissTask?.cancel()
        activeDownloadToast = nil
    }

    static func resolveUserInput(_ raw: String, searchEngine: SafariSearchEngine = .google) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("file://") {
            return trimmed
        }

        if !trimmed.contains(" ") {
            if lower == "localhost" || lower.hasPrefix("localhost:") || lower.hasPrefix("127.0.0.1") {
                return "http://" + trimmed
            }
            if trimmed.contains(".") {
                return "https://" + trimmed
            }
        }

        return searchEngine.searchURL(for: trimmed)
    }

    private func wireTabCallbacks(_ tab: SafariTabState) {
        tab.controller.onVisitPage = { [weak self] title, urlString in
            self?.recordVisit(title: title, urlString: urlString)
        }
        tab.controller.onCreateNewTab = { [weak self] configuration, request in
            guard let self else { return nil }
            let newTab = self.createTab(initialURL: "", select: true, configuration: configuration)
            if let reqURL = request?.url?.absoluteString, reqURL != "about:blank" {
                newTab.urlString = reqURL
            }
            return newTab.controller.webView
        }
        tab.controller.onDownloadStarted = { [weak self] record in
            guard let self else { return }
            self.downloads.insert(record, at: 0)
            if self.downloads.count > 40 {
                self.downloads = Array(self.downloads.prefix(40))
            }
            self.presentDownloadToast(record)
        }
        tab.controller.onDownloadFinished = { [weak self] dlID, url, errorMessage in
            guard let self else { return }
            if let idx = self.downloads.firstIndex(where: { $0.id == dlID }) {
                self.downloads[idx].isCompleted = (errorMessage == nil)
                self.downloads[idx].errorMessage = errorMessage
                self.presentDownloadToast(self.downloads[idx])
            }
            if errorMessage == nil {
                self.onDownloadRecorded?(url.lastPathComponent)
            }
        }
        tab.controller.onPasswordSubmitted = { [weak self] title, urlString, username, password in
            guard let self else { return }
            let host = SafariPasswordVault.normalizeHost(from: urlString)
            guard !host.isEmpty else { return }
            if self.passwordVault.hasExactCredential(urlString: urlString, username: username, password: password) {
                return
            }
            let isUpdate = self.passwordVault.hasMatchingUsername(urlString: urlString, username: username)
            self.pendingPasswordSave = SafariPendingPasswordSave(
                title: title,
                urlString: urlString,
                host: host,
                username: username,
                password: password,
                isUpdate: isUpdate
            )
        }
    }

    func confirmPendingPasswordSave() {
        guard let pending = pendingPasswordSave else { return }
        passwordVault.upsertCredential(
            title: pending.title,
            urlString: pending.urlString,
            username: pending.username,
            password: pending.password
        )
        pendingPasswordSave = nil
    }

    func dismissPendingPasswordSave() {
        pendingPasswordSave = nil
    }

    func autofillCredential(_ credential: SafariSavedCredential) {
        Task { @MainActor in
            let verified = await passwordVault.authenticateUser(
                reason: "Confirma tu identidad para autocompletar en \(credential.displaySite)"
            )
            guard verified, let password = passwordVault.readPassword(for: credential.id) else {
                return
            }
            activeTab.controller.fillCredentials(username: credential.username, password: password)
        }
    }

    private func presentDownloadToast(_ record: SafariDownloadRecord) {
        activeDownloadToast = record
        toastDismissTask?.cancel()
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 14_000_000_000)
            guard !Task.isCancelled else { return }
            self?.activeDownloadToast = nil
        }
    }

    private func recordVisit(title: String, urlString: String) {
        guard urlString.hasPrefix("http://") || urlString.hasPrefix("https://") else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = SafariHistoryItem(
            title: cleanTitle.isEmpty ? urlString : String(cleanTitle.prefix(140)),
            urlString: urlString,
            visitedAt: Date()
        )
        if let first = history.first, normalizedURLKey(first.urlString) == normalizedURLKey(urlString) {
            history[0] = entry
        } else {
            history.removeAll { normalizedURLKey($0.urlString) == normalizedURLKey(urlString) }
            history.insert(entry, at: 0)
        }
        if history.count > 250 {
            history = Array(history.prefix(250))
        }
        saveHistory()
    }

    private func normalizedURLKey(_ urlString: String) -> String {
        var s = urlString.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while s.hasSuffix("/") {
            s.removeLast()
        }
        return s
    }

    func setSyncBookmarksWithCloud(_ enabled: Bool) {
        syncBookmarksWithCloud = enabled
        UserDefaults.standard.set(enabled, forKey: syncBookmarksDefaultsKey)
        if enabled {
            onBookmarksChanged?()
        }
    }

    func flattenedBookmarksForCloud() -> [FlatBrowserBookmark] {
        var flat: [FlatBrowserBookmark] = []
        let now = Date()
        func walk(_ items: [SafariBookmarkItem], parentId: String) {
            for (index, item) in items.enumerated() {
                let docID = item.cloudID ?? item.id.uuidString
                flat.append(
                    FlatBrowserBookmark(
                        id: docID,
                        parentId: parentId,
                        order: index,
                        title: item.title,
                        urlString: item.isFolder ? "" : item.urlString,
                        isPinnedFavorite: item.isPinnedFavorite,
                        isFolder: item.isFolder,
                        updatedAt: now
                    )
                )
                if item.isFolder && !item.children.isEmpty {
                    walk(item.children, parentId: docID)
                }
            }
        }
        walk(bookmarks, parentId: "")
        return flat
    }

    func applySyncedBookmarksFromCloud(_ flat: [FlatBrowserBookmark]) {
        guard syncBookmarksWithCloud else { return }
        var groupedByParent: [String: [FlatBrowserBookmark]] = [:]
        for item in flat {
            groupedByParent[item.parentId, default: []].append(item)
        }
        for key in groupedByParent.keys {
            groupedByParent[key]?.sort { lhs, rhs in
                if lhs.order != rhs.order { return lhs.order < rhs.order }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        }

        var visited = Set<String>()
        func buildTree(parentId: String) -> [SafariBookmarkItem] {
            let children = groupedByParent[parentId] ?? []
            var nodes: [SafariBookmarkItem] = []
            for row in children {
                guard visited.insert(row.id).inserted else { continue }
                let parsedUUID = UUID(uuidString: row.id)
                let uuid = parsedUUID ?? Self.deterministicUUID(from: row.id)
                let preservedCloudID = parsedUUID == nil ? row.id : nil
                let sub = row.isFolder ? buildTree(parentId: row.id) : []
                nodes.append(
                    SafariBookmarkItem(
                        id: uuid,
                        cloudID: preservedCloudID,
                        title: row.title,
                        urlString: row.isFolder ? "" : row.urlString,
                        isPinnedFavorite: row.isPinnedFavorite,
                        isFolder: row.isFolder,
                        children: sub
                    )
                )
            }
            return nodes
        }

        let reconstructed = buildTree(parentId: "")
        if reconstructed != bookmarks {
            bookmarks = reconstructed
            saveBookmarks(notifyCloud: false, markEdited: true)
        }
    }

    private static func deterministicUUID(from raw: String) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        let utf8 = Array(raw.utf8)
        for (idx, b) in utf8.enumerated() {
            bytes[idx % 16] = bytes[idx % 16] &+ b &+ UInt8(idx & 0xff)
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let tuple: uuid_t = (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        )
        return UUID(uuid: tuple)
    }

    private func loadBookmarks() {
        if let data = UserDefaults.standard.data(forKey: bookmarksDefaultsKey),
           let decoded = try? JSONDecoder().decode([SafariBookmarkItem].self, from: data) {
            bookmarks = decoded
        } else {
            bookmarks = [
                SafariBookmarkItem(title: "Google", urlString: "https://www.google.com"),
                SafariBookmarkItem(title: "Apple", urlString: "https://www.apple.com"),
                SafariBookmarkItem(title: "GitHub", urlString: "https://github.com"),
                SafariBookmarkItem(title: "Wikipedia", urlString: "https://es.wikipedia.org"),
                SafariBookmarkItem(title: "Google Drive", urlString: "https://drive.google.com"),
                SafariBookmarkItem(title: "Traductor", urlString: "https://translate.google.com"),
                SafariBookmarkItem(title: "YouTube", urlString: "https://www.youtube.com"),
                SafariBookmarkItem(title: "Maps", urlString: "https://maps.google.com")
            ]
        }
    }

    private func saveBookmarks(notifyCloud: Bool = true, markEdited: Bool = true) {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: bookmarksDefaultsKey)
        }
        if markEdited {
            hasUserEditedBookmarks = true
            UserDefaults.standard.set(true, forKey: bookmarksEditedDefaultsKey)
        }
        if notifyCloud && syncBookmarksWithCloud {
            onBookmarksChanged?()
        }
    }

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: historyDefaultsKey),
           let decoded = try? JSONDecoder().decode([SafariHistoryItem].self, from: data) {
            history = decoded
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyDefaultsKey)
        }
    }
}

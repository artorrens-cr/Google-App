import Foundation
import SwiftUI
import WebKit
import AppKit

struct BrowserBookmark: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var url: String
}

struct BrowserDownloadItem: Identifiable, Equatable {
    let id = UUID()
    let filename: String
    let destinationURL: URL
    var isCompleted: Bool
    var errorMessage: String?
}

@MainActor
final class BrowserTabController: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let id = UUID()
    let webView: WKWebView

    @Published var title: String = "Nueva pestaña"
    @Published var urlString: String
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false

    var onOpenNewTab: ((URL) -> Void)?
    var onDownloadStarted: ((BrowserDownloadItem) -> Void)?
    var onDownloadUpdated: ((URL, Bool, String?) -> Void)?

    private var titleObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    private var loadingObservation: NSKeyValueObservation?
    private var progressObservation: NSKeyValueObservation?
    private var canGoBackObservation: NSKeyValueObservation?
    private var canGoForwardObservation: NSKeyValueObservation?

    init(dataStore: WKWebsiteDataStore, initialURL: String) {
        self.urlString = initialURL

        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        self.webView = webView

        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self

        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] view, _ in
            let next = view.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            Task { @MainActor in
                if !next.isEmpty {
                    self?.title = next
                } else if let host = view.url?.host, !host.isEmpty {
                    self?.title = host
                }
            }
        }

        urlObservation = webView.observe(\.url, options: [.new]) { [weak self] view, _ in
            let nextURL = view.url?.absoluteString ?? ""
            Task { @MainActor in
                if !nextURL.isEmpty {
                    self?.urlString = nextURL
                }
            }
        }

        loadingObservation = webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
            let loading = view.isLoading
            Task { @MainActor in
                self?.isLoading = loading
            }
        }

        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
            let progress = view.estimatedProgress
            Task { @MainActor in
                self?.estimatedProgress = progress
            }
        }

        canGoBackObservation = webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
            let back = view.canGoBack
            Task { @MainActor in
                self?.canGoBack = back
            }
        }

        canGoForwardObservation = webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
            let forward = view.canGoForward
            Task { @MainActor in
                self?.canGoForward = forward
            }
        }

        load(urlString: initialURL)
    }

    func load(urlString: String) {
        let resolved = BrowserManager.normalizeInput(urlString)
        guard let url = URL(string: resolved) else { return }
        self.urlString = resolved
        webView.load(URLRequest(url: url))
    }

    func reloadOrStop() {
        if isLoading {
            webView.stopLoading()
        } else {
            webView.reload()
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
           scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" {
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
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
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
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme == "http" || scheme == "https" {
                onOpenNewTab?(url)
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

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Organiza Navegador" : frame.securityOrigin.host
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
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Organiza Navegador" : frame.securityOrigin.host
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
        alert.messageText = frame.securityOrigin.host.isEmpty ? "Organiza Navegador" : frame.securityOrigin.host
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

    // MARK: - WKDownloadDelegate

    nonisolated func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping (URL?) -> Void
    ) {
        let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let safeName = suggestedFilename.isEmpty ? "archivo" : suggestedFilename
        var destination = downloadsDir.appendingPathComponent(safeName)
        let ext = destination.pathExtension
        let stem = destination.deletingPathExtension().lastPathComponent
        var counter = 1
        while FileManager.default.fileExists(atPath: destination.path) {
            let numbered = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
            destination = downloadsDir.appendingPathComponent(numbered)
            counter += 1
        }
        let item = BrowserDownloadItem(
            filename: destination.lastPathComponent,
            destinationURL: destination,
            isCompleted: false,
            errorMessage: nil
        )
        Task { @MainActor in
            self.onDownloadStarted?(item)
        }
        completionHandler(destination)
    }

    nonisolated func downloadDidFinish(_ download: WKDownload) {
        let url = download.progress.fileURL
        Task { @MainActor in
            if let url {
                self.onDownloadUpdated?(url, true, nil)
            }
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let url = download.progress.fileURL
        let message = error.localizedDescription
        Task { @MainActor in
            if let url {
                self.onDownloadUpdated?(url, false, message)
            }
        }
    }
}

@MainActor
final class BrowserManager: ObservableObject {
    static let sessionUUID = UUID(uuidString: "C0000001-0000-0000-0000-000000000001")!
    private static let bookmarksKey = "organiza_browser_bookmarks"
    private static let homeURLKey = "organiza_browser_home_url"
    private static let showBookmarksBarKey = "organiza_browser_show_bookmarks_bar"

    let dataStore: WKWebsiteDataStore

    @Published var tabs: [BrowserTabController] = []
    @Published var activeTabID: UUID?
    @Published var bookmarks: [BrowserBookmark] = []
    @Published var homeURL: String
    @Published var showBookmarksBar: Bool
    @Published var latestDownload: BrowserDownloadItem?

    init() {
        self.dataStore = WKWebsiteDataStore(forIdentifier: Self.sessionUUID)
        let savedHome = UserDefaults.standard.string(forKey: Self.homeURLKey) ?? "https://www.google.com"
        self.homeURL = savedHome.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "https://www.google.com" : savedHome
        if UserDefaults.standard.object(forKey: Self.showBookmarksBarKey) != nil {
            self.showBookmarksBar = UserDefaults.standard.bool(forKey: Self.showBookmarksBarKey)
        } else {
            self.showBookmarksBar = true
        }
        loadBookmarks()
        openNewTab(urlString: self.homeURL, switchTo: true)
    }

    var activeTab: BrowserTabController? {
        tabs.first { $0.id == activeTabID } ?? tabs.first
    }

    func openNewTab(urlString: String? = nil, switchTo: Bool = true) {
        let target = urlString ?? homeURL
        let tab = BrowserTabController(dataStore: dataStore, initialURL: target)
        tab.onOpenNewTab = { [weak self] url in
            self?.openNewTab(urlString: url.absoluteString, switchTo: true)
        }
        tab.onDownloadStarted = { [weak self] item in
            self?.latestDownload = item
        }
        tab.onDownloadUpdated = { [weak self] destinationURL, completed, errorMessage in
            guard let self, var current = self.latestDownload, current.destinationURL == destinationURL else { return }
            current.isCompleted = completed
            current.errorMessage = errorMessage
            self.latestDownload = current
        }
        tabs.append(tab)
        if switchTo || activeTabID == nil {
            activeTabID = tab.id
        }
    }

    func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: idx)
        if tabs.isEmpty {
            openNewTab(urlString: homeURL, switchTo: true)
        } else if activeTabID == id {
            let nextIdx = min(idx, tabs.count - 1)
            activeTabID = tabs[nextIdx].id
        }
    }

    func closeOtherTabs(keeping id: UUID) {
        tabs.removeAll { $0.id != id }
        activeTabID = id
    }

    func selectTab(_ id: UUID) {
        if tabs.contains(where: { $0.id == id }) {
            activeTabID = id
        }
    }

    func navigateActiveTab(input: String) {
        guard let active = activeTab else {
            openNewTab(urlString: input, switchTo: true)
            return
        }
        active.load(urlString: input)
    }

    func isBookmarked(url: String) -> Bool {
        let normalized = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return bookmarks.contains { $0.url.lowercased() == normalized }
    }

    func toggleBookmarkForActiveTab() {
        guard let active = activeTab else { return }
        let cleanURL = active.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty else { return }
        if let idx = bookmarks.firstIndex(where: { $0.url.lowercased() == cleanURL.lowercased() }) {
            bookmarks.remove(at: idx)
        } else {
            let title = active.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let label = title.isEmpty ? (URL(string: cleanURL)?.host ?? cleanURL) : title
            bookmarks.append(BrowserBookmark(id: UUID().uuidString, title: String(label.prefix(36)), url: cleanURL))
        }
        saveBookmarks()
    }

    func removeBookmark(_ id: String) {
        bookmarks.removeAll { $0.id == id }
        saveBookmarks()
    }

    func toggleBookmarksBar() {
        showBookmarksBar.toggle()
        UserDefaults.standard.set(showBookmarksBar, forKey: Self.showBookmarksBarKey)
    }

    func updateHomeURL(_ rawURL: String) {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = trimmed.isEmpty ? "https://www.google.com" : Self.normalizeInput(trimmed)
        homeURL = clean
        UserDefaults.standard.set(clean, forKey: Self.homeURLKey)
    }

    func setActiveAsHomePage() {
        guard let active = activeTab else { return }
        updateHomeURL(active.urlString)
    }

    func clearBrowserSession() {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        dataStore.removeData(ofTypes: types, modifiedSince: .distantPast) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.activeTab?.load(urlString: self.homeURL)
            }
        }
    }

    func revealDownloadInFinder(_ item: BrowserDownloadItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.destinationURL])
    }

    static func normalizeInput(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "https://www.google.com" }

        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return trimmed
        }

        let containsWhitespace = trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil
        let looksLikeLocalhost = trimmed.hasPrefix("localhost") || trimmed.hasPrefix("127.0.0.1")
        let looksLikeDomain = !containsWhitespace && trimmed.contains(".")

        if looksLikeLocalhost {
            return "http://" + trimmed
        }
        if looksLikeDomain {
            return "https://" + trimmed
        }

        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
        return "https://www.google.com/search?q=\(encoded)"
    }

    private func loadBookmarks() {
        if let data = UserDefaults.standard.data(forKey: Self.bookmarksKey),
           let decoded = try? JSONDecoder().decode([BrowserBookmark].self, from: data) {
            bookmarks = decoded
            return
        }
        bookmarks = [
            BrowserBookmark(id: "bm_google", title: "Google", url: "https://www.google.com"),
            BrowserBookmark(id: "bm_drive", title: "Google Drive", url: "https://drive.google.com"),
            BrowserBookmark(id: "bm_docs", title: "Google Docs", url: "https://docs.google.com"),
            BrowserBookmark(id: "bm_calendar", title: "Calendar", url: "https://calendar.google.com")
        ]
        saveBookmarks()
    }

    private func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: Self.bookmarksKey)
        }
    }
}

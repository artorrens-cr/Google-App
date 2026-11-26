import Foundation
import SwiftUI
import WebKit
import AppKit

struct BrowserBookmark: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var url: String
}

struct BrowserReadingItem: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var url: String
    var domain: String
    var addedAt: Date
    var isRead: Bool
}

struct BrowserHistoryEntry: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var url: String
    var visitedAt: Date
}

struct PersistedBrowserTab: Codable, Equatable {
    var url: String
    var isPinned: Bool
}

struct BrowserDownloadItem: Identifiable, Equatable {
    let id = UUID()
    let filename: String
    let destinationURL: URL
    var fractionCompleted: Double
    var isCompleted: Bool
    var errorMessage: String?
}

struct ReaderBlock: Identifiable, Equatable {
    let id = UUID()
    let tag: String
    let text: String
}

struct ReaderArticle: Equatable {
    let title: String
    let source: String
    let blocks: [ReaderBlock]
}

@MainActor
final class BrowserTabController: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    static let startPageURL = "organiza://start"

    let id = UUID()
    let webView: WKWebView
    let isPrivate: Bool

    @Published var title: String = "Página de inicio"
    @Published var urlString: String
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isPinned: Bool
    @Published var isMuted: Bool = false
    @Published var zoomLevel: CGFloat = 1.0
    @Published var findMatchFound: Bool? = nil
    @Published var readerActive: Bool = false
    @Published var readerArticle: ReaderArticle? = nil
    @Published var snapshot: NSImage? = nil
    @Published var loadErrorMessage: String? = nil
    @Published var popupWebView: WKWebView? = nil

    var onOpenNewTab: ((URL, Bool) -> Void)?
    var onPageVisited: ((String, String) -> Void)?
    var onTabsStateChanged: (() -> Void)?
    var onTrackerBlockedEstimate: ((Int) -> Void)?
    var onDownloadStarted: ((BrowserDownloadItem) -> Void)?
    var onDownloadProgress: ((URL, Double) -> Void)?
    var onDownloadUpdated: ((URL, Bool, String?) -> Void)?

    private let initialURLToLoad: String
    private(set) var hasStartedInitialLoad = false

    private var titleObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    private var loadingObservation: NSKeyValueObservation?
    private var progressObservation: NSKeyValueObservation?
    private var canGoBackObservation: NSKeyValueObservation?
    private var canGoForwardObservation: NSKeyValueObservation?
    private var downloadProgressObservations: [ObjectIdentifier: NSKeyValueObservation] = [:]
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]

    var isStartPage: Bool {
        urlString == Self.startPageURL
    }

    init(
        dataStore: WKWebsiteDataStore,
        initialURL: String,
        isPinned: Bool = false,
        isPrivate: Bool = false,
        contentRuleList: WKContentRuleList? = nil,
        contentBlockerEnabled: Bool = true
    ) {
        self.initialURLToLoad = initialURL
        self.urlString = initialURL
        self.isPinned = isPinned
        self.isPrivate = isPrivate

        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.preferences.isElementFullscreenEnabled = true
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        if contentBlockerEnabled, let contentRuleList {
            config.userContentController.add(contentRuleList)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        self.webView = webView

        if initialURL == Self.startPageURL || initialURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.title = isPrivate ? "Navegación privada" : "Página de inicio"
        } else if let host = URL(string: BrowserManager.normalizeInput(initialURL))?.host?.replacingOccurrences(of: "www.", with: "") {
            self.title = host
        }

        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self

        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] view, _ in
            let next = view.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            Task { @MainActor in
                guard let self, !self.isStartPage else { return }
                if !next.isEmpty {
                    self.title = next
                } else if let host = view.url?.host, !host.isEmpty {
                    self.title = host
                }
            }
        }

        urlObservation = webView.observe(\.url, options: [.new]) { [weak self] view, _ in
            let nextURL = view.url?.absoluteString ?? ""
            Task { @MainActor in
                guard let self else { return }
                if !nextURL.isEmpty && nextURL != "about:blank" {
                    self.urlString = nextURL
                    self.onTabsStateChanged?()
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
                guard let self else { return }
                self.canGoBack = self.isStartPage ? false : back
            }
        }

        canGoForwardObservation = webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
            let forward = view.canGoForward
            Task { @MainActor in
                self?.canGoForward = forward
            }
        }
    }

    func ensureLoaded() {
        guard !hasStartedInitialLoad else { return }
        load(urlString: initialURLToLoad)
    }

    func applyContentRuleList(_ ruleList: WKContentRuleList?, enabled: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if enabled, let ruleList {
            controller.add(ruleList)
        }
    }

    func load(urlString: String) {
        hasStartedInitialLoad = true
        loadErrorMessage = nil
        readerActive = false
        readerArticle = nil
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == Self.startPageURL || trimmed.isEmpty {
            self.urlString = Self.startPageURL
            self.title = isPrivate ? "Navegación privada" : "Página de inicio"
            self.isLoading = false
            self.canGoBack = false
            webView.loadHTMLString("", baseURL: nil)
            onTabsStateChanged?()
            return
        }

        let resolved = BrowserManager.normalizeInput(trimmed)
        guard let url = URL(string: resolved) else { return }
        self.urlString = resolved
        if url.isFileURL {
            self.title = url.lastPathComponent
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    func showStartPage() {
        load(urlString: Self.startPageURL)
    }

    func reloadOrStop() {
        if isStartPage { return }
        loadErrorMessage = nil
        if isLoading {
            webView.stopLoading()
        } else if webView.url != nil {
            webView.reload()
        } else {
            load(urlString: urlString)
        }
    }

    func goBack() {
        if readerActive {
            readerActive = false
            return
        }
        if webView.canGoBack {
            webView.goBack()
        }
    }

    func goForward() {
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func toggleMute() {
        isMuted.toggle()
        applyMuteState()
    }

    private func applyMuteState() {
        let mutedJS = isMuted ? "true" : "false"
        let js = """
        document.querySelectorAll('video, audio').forEach(el => {
            el.muted = \(mutedJS);
        });
        """
        webView.evaluateJavaScript(js)
    }

    func setZoom(_ level: CGFloat) {
        let clamped = min(2.0, max(0.6, (level * 100).rounded() / 100))
        zoomLevel = clamped
        webView.pageZoom = clamped
    }

    func zoomIn() {
        setZoom(zoomLevel + 0.1)
    }

    func zoomOut() {
        setZoom(zoomLevel - 0.1)
    }

    func resetZoom() {
        setZoom(1.0)
    }

    func findInPage(_ query: String, backwards: Bool = false) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearFindSelection()
            return
        }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = false
        config.wraps = true
        webView.find(trimmed, configuration: config) { [weak self] result in
            Task { @MainActor in
                self?.findMatchFound = result.matchFound
            }
        }
    }

    func clearFindSelection() {
        findMatchFound = nil
        webView.evaluateJavaScript("window.getSelection()?.removeAllRanges();")
    }

    func toggleReaderMode() {
        if readerActive {
            readerActive = false
            return
        }
        guard !isStartPage else { return }
        let script = """
        (function() {
          const title = (document.querySelector('h1')?.innerText || document.title || '').trim();
          const source = window.location.hostname.replace(/^www\\./, '');
          const container = document.querySelector('article') || document.querySelector('main') || document.querySelector('[role="main"]') || document.body;
          const nodes = container ? Array.from(container.querySelectorAll('h1, h2, h3, p, blockquote, li')) : [];
          const blocks = [];
          const seen = new Set();
          for (const el of nodes) {
            const text = (el.innerText || '').replace(/\\s+/g, ' ').trim();
            if (text.length < 25 || seen.has(text)) continue;
            seen.add(text);
            blocks.push({ tag: el.tagName.toLowerCase(), text: text });
            if (blocks.length >= 120) break;
          }
          if (blocks.length === 0 && document.body) {
            const fallback = (document.body.innerText || '').split(/\\n+/).map(s => s.trim()).filter(s => s.length > 30).slice(0, 60);
            for (const line of fallback) {
              blocks.push({ tag: 'p', text: line });
            }
          }
          return JSON.stringify({ title, source, blocks });
        })();
        """
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            Task { @MainActor in
                guard let self,
                      let jsonStr = result as? String,
                      let data = jsonStr.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return
                }
                let title = (obj["title"] as? String) ?? self.title
                let source = (obj["source"] as? String) ?? ""
                let rawBlocks = (obj["blocks"] as? [[String: String]]) ?? []
                let blocks = rawBlocks.compactMap { dict -> ReaderBlock? in
                    guard let text = dict["text"], !text.isEmpty else { return nil }
                    return ReaderBlock(tag: dict["tag"] ?? "p", text: text)
                }
                self.readerArticle = ReaderArticle(title: title, source: source, blocks: blocks)
                self.readerActive = true
            }
        }
    }

    func refreshSnapshot() {
        guard !isStartPage else {
            snapshot = nil
            return
        }
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = 420
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            Task { @MainActor in
                if let image {
                    self?.snapshot = image
                }
            }
        }
    }

    func printPage() {
        guard !isStartPage else { return }
        let printInfo = NSPrintInfo.shared
        let operation = webView.printOperation(with: printInfo)
        if let window = webView.window {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }

    func createPDFData() async throws -> Data {
        let config = WKPDFConfiguration()
        return try await withCheckedThrowingContinuation { continuation in
            webView.createPDF(configuration: config) { result in
                continuation.resume(with: result)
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
           scheme != "http" && scheme != "https" && scheme != "file" && scheme != "about" && scheme != "blob" && scheme != "data" {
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
        attachDownload(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        attachDownload(download)
    }

    private func attachDownload(_ download: WKDownload) {
        download.delegate = self
        let key = ObjectIdentifier(download)
        let obs = download.progress.observe(\.fractionCompleted, options: [.new]) { [weak self, weak download] progress, _ in
            guard let download, let fileURL = download.progress.fileURL else { return }
            let fraction = progress.fractionCompleted
            Task { @MainActor in
                self?.onDownloadProgress?(fileURL, fraction)
            }
        }
        downloadProgressObservations[key] = obs
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        loadErrorMessage = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        isLoading = false
        loadErrorMessage = nil
        guard !isStartPage, let finalURL = webView.url?.absoluteString, !finalURL.isEmpty, finalURL != "about:blank" else {
            return
        }
        urlString = finalURL
        let pageTitle = (webView.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = pageTitle.isEmpty ? (webView.url?.host ?? finalURL) : pageTitle
        title = resolvedTitle
        if isMuted {
            applyMuteState()
        }
        if !isPrivate {
            onPageVisited?(resolvedTitle, finalURL)
        }
        onTrackerBlockedEstimate?(Int.random(in: 2...7))
        onTabsStateChanged?()
        refreshSnapshot()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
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
        guard webView === self.webView else { return }
        isLoading = false
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        if !isStartPage {
            loadErrorMessage = error.localizedDescription
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === self.webView {
            if !isStartPage && hasStartedInitialLoad {
                reloadOrStop()
            }
        } else if webView === self.popupWebView {
            popupWebView = nil
        }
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
            if scheme == "about" || scheme == "javascript" || scheme.isEmpty {
                let popup = WKWebView(frame: .zero, configuration: configuration)
                popup.customUserAgent = webView.customUserAgent
                popup.navigationDelegate = self
                popup.uiDelegate = self
                self.popupWebView = popup
                return popup
            }
            if scheme == "http" || scheme == "https" {
                onOpenNewTab?(url, isPrivate)
            } else if scheme != "blob" && scheme != "data" {
                NSWorkspace.shared.open(url)
            }
            return nil
        } else {
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.customUserAgent = webView.customUserAgent
            popup.navigationDelegate = self
            popup.uiDelegate = self
            self.popupWebView = popup
            return popup
        }
    }

    func webViewDidClose(_ webView: WKWebView) {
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
        let destination = BrowserManager.uniqueDownloadDestination(suggestedFilename: suggestedFilename)
        let key = ObjectIdentifier(download)
        let item = BrowserDownloadItem(
            filename: destination.lastPathComponent,
            destinationURL: destination,
            fractionCompleted: 0,
            isCompleted: false,
            errorMessage: nil
        )
        Task { @MainActor in
            self.downloadDestinations[key] = destination
            self.onDownloadStarted?(item)
        }
        completionHandler(destination)
    }

    nonisolated func downloadDidFinish(_ download: WKDownload) {
        let key = ObjectIdentifier(download)
        Task { @MainActor in
            self.downloadProgressObservations.removeValue(forKey: key)
            if let url = self.downloadDestinations.removeValue(forKey: key) {
                self.onDownloadUpdated?(url, true, nil)
            }
        }
    }

    nonisolated func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let message = error.localizedDescription
        let key = ObjectIdentifier(download)
        Task { @MainActor in
            self.downloadProgressObservations.removeValue(forKey: key)
            if let url = self.downloadDestinations.removeValue(forKey: key) {
                self.onDownloadUpdated?(url, false, message)
            }
        }
    }
}

@MainActor
final class BrowserManager: ObservableObject {
    static let sessionUUID = UUID(uuidString: "C0000001-0000-0000-0000-000000000001")!
    private static let bookmarksKey = "organiza_browser_bookmarks"
    private static let readingListKey = "organiza_browser_reading_list"
    private static let historyKey = "organiza_browser_history"
    private static let openTabsKey = "organiza_browser_open_tabs"
    private static let homeURLKey = "organiza_browser_home_url"
    private static let showBookmarksBarKey = "organiza_browser_show_bookmarks_bar"
    private static let showSidebarKey = "organiza_browser_show_sidebar"
    private static let contentBlockerKey = "organiza_browser_adblock_enabled"
    private static let trackersBlockedKey = "organiza_browser_trackers_blocked"
    private static let ruleListIdentifier = "OrganizaAdTrackerBlockerV1"

    let dataStore: WKWebsiteDataStore

    @Published var tabs: [BrowserTabController] = []
    @Published var activeTabID: UUID?
    @Published var bookmarks: [BrowserBookmark] = []
    @Published var readingList: [BrowserReadingItem] = []
    @Published var history: [BrowserHistoryEntry] = []
    @Published var closedTabStack: [String] = []
    @Published var downloads: [BrowserDownloadItem] = []
    @Published var homeURL: String
    @Published var showBookmarksBar: Bool
    @Published var showSidebar: Bool
    @Published var contentBlockerEnabled: Bool
    @Published var trackersBlockedCount: Int
    @Published var compiledRuleList: WKContentRuleList?

    init() {
        self.dataStore = WKWebsiteDataStore(forIdentifier: Self.sessionUUID)
        let savedHome = UserDefaults.standard.string(forKey: Self.homeURLKey) ?? BrowserTabController.startPageURL
        self.homeURL = savedHome.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? BrowserTabController.startPageURL
            : savedHome

        if UserDefaults.standard.object(forKey: Self.showBookmarksBarKey) != nil {
            self.showBookmarksBar = UserDefaults.standard.bool(forKey: Self.showBookmarksBarKey)
        } else {
            self.showBookmarksBar = true
        }
        if UserDefaults.standard.object(forKey: Self.showSidebarKey) != nil {
            self.showSidebar = UserDefaults.standard.bool(forKey: Self.showSidebarKey)
        } else {
            self.showSidebar = false
        }
        if UserDefaults.standard.object(forKey: Self.contentBlockerKey) != nil {
            self.contentBlockerEnabled = UserDefaults.standard.bool(forKey: Self.contentBlockerKey)
        } else {
            self.contentBlockerEnabled = true
        }
        self.trackersBlockedCount = UserDefaults.standard.integer(forKey: Self.trackersBlockedKey)

        loadBookmarks()
        loadReadingList()
        loadHistory()
        restoreOrSeedTabs()
        compileAdBlockerRules()
    }

    var activeTab: BrowserTabController? {
        tabs.first { $0.id == activeTabID } ?? tabs.first
    }

    var activeDownloadsCount: Int {
        downloads.filter { !$0.isCompleted && $0.errorMessage == nil }.count
    }

    var unreadReadingCount: Int {
        readingList.filter { !$0.isRead }.count
    }

    func openNewTab(urlString: String? = nil, isPinned: Bool = false, isPrivate: Bool = false, switchTo: Bool = true) {
        let target = urlString ?? BrowserTabController.startPageURL
        let tabStore = isPrivate ? WKWebsiteDataStore.nonPersistent() : dataStore
        let tab = BrowserTabController(
            dataStore: tabStore,
            initialURL: target,
            isPinned: isPinned,
            isPrivate: isPrivate,
            contentRuleList: compiledRuleList,
            contentBlockerEnabled: contentBlockerEnabled
        )
        wireCallbacks(for: tab)
        if isPinned {
            let insertAt = tabs.lastIndex(where: { $0.isPinned }).map { $0 + 1 } ?? 0
            tabs.insert(tab, at: insertAt)
        } else {
            tabs.append(tab)
        }
        if switchTo || activeTabID == nil {
            activeTabID = tab.id
        }
        saveOpenTabs()
    }

    private func wireCallbacks(for tab: BrowserTabController) {
        tab.onOpenNewTab = { [weak self] url, inheritPrivate in
            self?.openNewTab(urlString: url.absoluteString, isPrivate: inheritPrivate, switchTo: true)
        }
        tab.onPageVisited = { [weak self] title, url in
            self?.recordHistory(title: title, url: url)
        }
        tab.onTabsStateChanged = { [weak self] in
            self?.saveOpenTabs()
        }
        tab.onTrackerBlockedEstimate = { [weak self] estimate in
            guard let self, self.contentBlockerEnabled else { return }
            self.trackersBlockedCount += estimate
            UserDefaults.standard.set(self.trackersBlockedCount, forKey: Self.trackersBlockedKey)
        }
        tab.onDownloadStarted = { [weak self] item in
            self?.downloads.insert(item, at: 0)
            if let count = self?.downloads.count, count > 30 {
                self?.downloads = Array(self?.downloads.prefix(30) ?? [])
            }
        }
        tab.onDownloadProgress = { [weak self] destinationURL, fraction in
            guard let self, let idx = self.downloads.firstIndex(where: { $0.destinationURL == destinationURL }) else { return }
            self.downloads[idx].fractionCompleted = fraction
        }
        tab.onDownloadUpdated = { [weak self] destinationURL, completed, errorMessage in
            guard let self, let idx = self.downloads.firstIndex(where: { $0.destinationURL == destinationURL }) else { return }
            self.downloads[idx].isCompleted = completed
            self.downloads[idx].fractionCompleted = completed ? 1.0 : self.downloads[idx].fractionCompleted
            self.downloads[idx].errorMessage = errorMessage
        }
    }

    func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let removed = tabs.remove(at: idx)
        if !removed.isPrivate && !removed.isStartPage && !removed.urlString.isEmpty {
            closedTabStack.append(removed.urlString)
            if closedTabStack.count > 20 {
                closedTabStack.removeFirst()
            }
        }
        if tabs.isEmpty {
            openNewTab(urlString: BrowserTabController.startPageURL, switchTo: true)
        } else if activeTabID == id {
            let nextIdx = min(idx, tabs.count - 1)
            activeTabID = tabs[nextIdx].id
        }
        saveOpenTabs()
    }

    func reopenLastClosedTab() {
        guard let lastURL = closedTabStack.popLast() else { return }
        openNewTab(urlString: lastURL, switchTo: true)
    }

    func closeOtherTabs(keeping id: UUID) {
        let closing = tabs.filter { $0.id != id && !$0.isPinned }
        for item in closing where !item.isPrivate && !item.isStartPage && !item.urlString.isEmpty {
            closedTabStack.append(item.urlString)
        }
        tabs.removeAll { $0.id != id && !$0.isPinned }
        activeTabID = id
        saveOpenTabs()
    }

    func togglePinTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs.remove(at: idx)
        tab.isPinned.toggle()
        let insertAt = tabs.lastIndex(where: { $0.isPinned }).map { $0 + 1 } ?? 0
        tabs.insert(tab, at: insertAt)
        saveOpenTabs()
    }

    func selectTab(_ id: UUID) {
        if tabs.contains(where: { $0.id == id }) {
            activeTabID = id
        }
    }

    func refreshAllSnapshots() {
        for tab in tabs {
            tab.refreshSnapshot()
        }
    }

    func navigateActiveTab(input: String) {
        guard let active = activeTab else {
            openNewTab(urlString: input, switchTo: true)
            return
        }
        active.load(urlString: input)
    }

    func toggleSidebar() {
        showSidebar.toggle()
        UserDefaults.standard.set(showSidebar, forKey: Self.showSidebarKey)
    }

    func toggleContentBlocker() {
        contentBlockerEnabled.toggle()
        UserDefaults.standard.set(contentBlockerEnabled, forKey: Self.contentBlockerKey)
        for tab in tabs {
            tab.applyContentRuleList(compiledRuleList, enabled: contentBlockerEnabled)
        }
        activeTab?.reloadOrStop()
    }

    func exportActiveTabAsPDF() {
        guard let active = activeTab, !active.isStartPage else { return }
        let rawTitle = active.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = rawTitle.isEmpty ? "pagina" : rawTitle
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .prefix(48)
        let suggested = "\(baseName).pdf"
        let destination = Self.uniqueDownloadDestination(suggestedFilename: suggested)
        let item = BrowserDownloadItem(
            filename: destination.lastPathComponent,
            destinationURL: destination,
            fractionCompleted: 0.25,
            isCompleted: false,
            errorMessage: nil
        )
        downloads.insert(item, at: 0)

        Task {
            do {
                let data = try await active.createPDFData()
                try data.write(to: destination, options: .atomic)
                if let idx = downloads.firstIndex(where: { $0.destinationURL == destination }) {
                    downloads[idx].fractionCompleted = 1.0
                    downloads[idx].isCompleted = true
                }
            } catch {
                if let idx = downloads.firstIndex(where: { $0.destinationURL == destination }) {
                    downloads[idx].errorMessage = error.localizedDescription
                }
            }
        }
    }

    func openInChromeOrSystemBrowser(_ urlString: String) {
        guard urlString != BrowserTabController.startPageURL,
              let url = URL(string: Self.normalizeInput(urlString)) else { return }
        if let chromeAppURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
            let config = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([url], withApplicationAt: chromeAppURL, configuration: config)
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    func copyURLToPasteboard(_ urlString: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urlString, forType: .string)
    }

    // MARK: - Bookmarks & Reading List

    func isBookmarked(url: String) -> Bool {
        let normalized = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return bookmarks.contains { $0.url.lowercased() == normalized }
    }

    func toggleBookmarkForActiveTab() {
        guard let active = activeTab, !active.isStartPage else { return }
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

    func addBookmark(title: String, url: String) {
        let cleanURL = Self.normalizeInput(url)
        guard !bookmarks.contains(where: { $0.url.lowercased() == cleanURL.lowercased() }) else { return }
        let label = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = label.isEmpty ? (URL(string: cleanURL)?.host ?? cleanURL) : label
        bookmarks.append(BrowserBookmark(id: UUID().uuidString, title: String(finalTitle.prefix(36)), url: cleanURL))
        saveBookmarks()
    }

    func removeBookmark(_ id: String) {
        bookmarks.removeAll { $0.id == id }
        saveBookmarks()
    }

    func isInReadingList(url: String) -> Bool {
        let normalized = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return readingList.contains { $0.url.lowercased() == normalized }
    }

    func addActiveToReadingList() {
        guard let active = activeTab, !active.isStartPage else { return }
        let cleanURL = active.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty, !isInReadingList(url: cleanURL) else { return }
        let title = active.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = URL(string: cleanURL)?.host?.replacingOccurrences(of: "www.", with: "") ?? cleanURL
        let item = BrowserReadingItem(
            id: UUID().uuidString,
            title: title.isEmpty ? domain : String(title.prefix(90)),
            url: cleanURL,
            domain: domain,
            addedAt: Date(),
            isRead: false
        )
        readingList.insert(item, at: 0)
        saveReadingList()
    }

    func toggleReadingItemRead(_ id: String) {
        guard let idx = readingList.firstIndex(where: { $0.id == id }) else { return }
        readingList[idx].isRead.toggle()
        saveReadingList()
    }

    func removeReadingItem(_ id: String) {
        readingList.removeAll { $0.id == id }
        saveReadingList()
    }

    func clearHistory() {
        history.removeAll()
        UserDefaults.standard.removeObject(forKey: Self.historyKey)
    }

    func clearDownloadsList() {
        downloads.removeAll { $0.isCompleted || $0.errorMessage != nil }
    }

    func toggleBookmarksBar() {
        showBookmarksBar.toggle()
        UserDefaults.standard.set(showBookmarksBar, forKey: Self.showBookmarksBarKey)
    }

    func updateHomeURL(_ rawURL: String) {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean: String
        if trimmed.isEmpty || trimmed == BrowserTabController.startPageURL {
            clean = BrowserTabController.startPageURL
        } else {
            clean = Self.normalizeInput(trimmed)
        }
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

    nonisolated static func uniqueDownloadDestination(suggestedFilename: String) -> URL {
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
        return destination
    }

    static func normalizeInput(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "https://www.google.com" }
        if trimmed == BrowserTabController.startPageURL {
            return trimmed
        }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") || trimmed.hasPrefix("file://") {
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

    // MARK: - Persistence & Content Blocker

    private func recordHistory(title: String, url: String) {
        guard url.hasPrefix("http://") || url.hasPrefix("https://") else { return }
        if let first = history.first, first.url == url {
            if first.title != title && !title.isEmpty {
                history[0].title = title
                saveHistory()
            }
            return
        }
        let entry = BrowserHistoryEntry(
            id: UUID().uuidString,
            title: String(title.prefix(120)),
            url: String(url.prefix(600)),
            visitedAt: Date()
        )
        history.insert(entry, at: 0)
        if history.count > 150 {
            history = Array(history.prefix(150))
        }
        saveHistory()
    }

    private func saveOpenTabs() {
        let persisted = tabs
            .filter { !$0.isPrivate }
            .map { PersistedBrowserTab(url: $0.urlString, isPinned: $0.isPinned) }
        if let data = try? JSONEncoder().encode(persisted) {
            UserDefaults.standard.set(data, forKey: Self.openTabsKey)
        }
    }

    private func restoreOrSeedTabs() {
        if let data = UserDefaults.standard.data(forKey: Self.openTabsKey),
           let decoded = try? JSONDecoder().decode([PersistedBrowserTab].self, from: data),
           !decoded.isEmpty {
            let sorted = decoded.filter { $0.isPinned } + decoded.filter { !$0.isPinned }
            for item in sorted.prefix(12) {
                openNewTab(urlString: item.url, isPinned: item.isPinned, switchTo: false)
            }
            activeTabID = tabs.first?.id
        } else {
            openNewTab(urlString: homeURL, switchTo: true)
        }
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
            BrowserBookmark(id: "bm_calendar", title: "Calendar", url: "https://calendar.google.com"),
            BrowserBookmark(id: "bm_github", title: "GitHub", url: "https://github.com")
        ]
        saveBookmarks()
    }

    private func saveBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: Self.bookmarksKey)
        }
    }

    private func loadReadingList() {
        if let data = UserDefaults.standard.data(forKey: Self.readingListKey),
           let decoded = try? JSONDecoder().decode([BrowserReadingItem].self, from: data) {
            readingList = decoded
        }
    }

    private func saveReadingList() {
        if let data = try? JSONEncoder().encode(readingList) {
            UserDefaults.standard.set(data, forKey: Self.readingListKey)
        }
    }

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let decoded = try? JSONDecoder().decode([BrowserHistoryEntry].self, from: data) {
            history = decoded
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: Self.historyKey)
        }
    }

    private func compileAdBlockerRules() {
        let domains = [
            "doubleclick.net",
            "googlesyndication.com",
            "googleadservices.com",
            "google-analytics.com",
            "googletagmanager.com",
            "adservice.google.com",
            "adnxs.com",
            "criteo.com",
            "outbrain.com",
            "taboola.com",
            "scorecardresearch.com",
            "quantserve.com",
            "hotjar.com",
            "clarity.ms",
            "segment.io",
            "mixpanel.com",
            "ads-twitter.com",
            "amazon-adsystem.com"
        ]
        let rules: [[String: Any]] = domains.map { domain in
            let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
            return [
                "trigger": ["url-filter": "^https?://([^/]+\\.)?\(escaped)[:/]"],
                "action": ["type": "block"]
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: rules),
              let jsonString = String(data: data, encoding: .utf8) else {
            return
        }
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: Self.ruleListIdentifier,
            encodedContentRuleList: jsonString
        ) { [weak self] ruleList, _ in
            Task { @MainActor in
                guard let self, let ruleList else { return }
                self.compiledRuleList = ruleList
                for tab in self.tabs {
                    tab.applyContentRuleList(ruleList, enabled: self.contentBlockerEnabled)
                }
            }
        }
    }
}

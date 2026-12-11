import Foundation
import SwiftUI
import AppKit

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var quickReplies: [QuickReplyTemplate] = QuickReplyTemplate.defaults
    @Published var selectedTab: SidebarTab = .whatsapp1
    @Published var unreadCounts: [SidebarTab: Int] = [:]
    @Published var downloadHistory: [DownloadHistoryItem] = []
    @Published var isPrivacyModeEnabled: Bool = false

    @Published var showingGlobalSearchPopover: Bool = false
    @Published var showingNewChatPopover: Bool = false
    @Published var showingQuickRepliesPopover: Bool = false

    @Published var cachedChatsByTab: [SidebarTab: [GlobalChatSearchHit]] = [:]
    @Published var isRefreshingGlobalChats: Bool = false

    @Published var preloadPrefs: WebPreloadPreferences = .defaults

    // Split View (2 cuentas lado a lado)
    @Published var isSplitViewEnabled: Bool = false
    @Published var secondarySplitTab: SidebarTab = .whatsapp2
    @Published var focusedSplitTab: SidebarTab = .whatsapp1
    @Published var splitRatio: CGFloat = 0.5

    // Incoming Mac wa.me / whatsapp:// link awaiting account choice
    @Published var pendingDeepLink: WhatsAppDeepLink? = nil

    private let preloadPrefsDefaultsKey = "organiza_web_preload_prefs_v1"
    private let privacyModeDefaultsKey = "organiza_privacy_mode_v1"
    private let splitEnabledDefaultsKey = "organiza_split_enabled_v1"
    private let splitSecondaryDefaultsKey = "organiza_split_secondary_v1"
    private let splitRatioDefaultsKey = "organiza_split_ratio_v1"

    @MainActor static weak var activeShared: WorkspaceStore?
    @MainActor private static var coldLaunchPendingURLs: [URL] = []

    @MainActor static func enqueueIncomingURL(_ url: URL) {
        if let store = activeShared {
            store.handleIncomingURL(url)
        } else {
            coldLaunchPendingURLs.append(url)
        }
    }

    let notificationManager = NotificationManager()

    // Deterministic UUIDs per WhatsApp slot so WKWebsiteDataStore persists sessions independently across launches
    let webSessionUUIDs: [SidebarTab: UUID] = [
        .whatsapp1: UUID(uuidString: "A0000001-0000-0000-0000-000000000003")!,
        .whatsapp2: UUID(uuidString: "A0000001-0000-0000-0000-000000000004")!,
        .whatsapp3: UUID(uuidString: "A0000001-0000-0000-0000-000000000005")!
    ]

    private(set) var webControllers: [SidebarTab: IsolatedWebController] = [:]

    private let saveURL: URL
    private let downloadsHistoryURL: URL
    private var maintenanceTimer: Timer?

    private weak var mainWindow: NSWindow?
    private var mainWindowCloseObserver: NSObjectProtocol?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("Organiza", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.saveURL = folder.appendingPathComponent("workspace_v3.json")
        self.downloadsHistoryURL = folder.appendingPathComponent("download_history.json")

        loadLocal()
        loadDownloadHistory()
        loadPreloadPreferences()
        loadSplitViewPreferences()
        isPrivacyModeEnabled = UserDefaults.standard.bool(forKey: privacyModeDefaultsKey)
        setupControllers()
        setupNotifications()
        setupMaintenanceLifecycle()

        WorkspaceStore.activeShared = self
        if !WorkspaceStore.coldLaunchPendingURLs.isEmpty {
            let pending = WorkspaceStore.coldLaunchPendingURLs
            WorkspaceStore.coldLaunchPendingURLs.removeAll()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                for url in pending {
                    self?.handleIncomingURL(url)
                }
            }
        }
    }

    var totalUnreadCount: Int {
        unreadCounts.reduce(0) { sum, entry in
            isDnd(for: entry.key) ? sum : (sum + entry.value)
        }
    }

    func label(for tab: SidebarTab) -> String {
        switch tab {
        case .whatsapp1: return settings.whatsapp1Label
        case .whatsapp2: return settings.whatsapp2Label
        case .whatsapp3: return settings.whatsapp3Label
        }
    }

    func accountColor(for tab: SidebarTab) -> AccountColorKey {
        switch tab {
        case .whatsapp1: return settings.whatsapp1Color
        case .whatsapp2: return settings.whatsapp2Color
        case .whatsapp3: return settings.whatsapp3Color
        }
    }

    func renameTab(_ tab: SidebarTab, to rawLabel: String) {
        let trimmed = String(rawLabel.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let finalLabel = trimmed.isEmpty ? tab.defaultTitle : trimmed
        var updated = settings
        switch tab {
        case .whatsapp1: updated.whatsapp1Label = finalLabel
        case .whatsapp2: updated.whatsapp2Label = finalLabel
        case .whatsapp3: updated.whatsapp3Label = finalLabel
        }
        updateSettings(updated)
    }

    func isDnd(for tab: SidebarTab) -> Bool {
        switch tab {
        case .whatsapp1: return settings.whatsapp1Dnd
        case .whatsapp2: return settings.whatsapp2Dnd
        case .whatsapp3: return settings.whatsapp3Dnd
        }
    }

    func setDnd(_ enabled: Bool, for tab: SidebarTab) {
        var updated = settings
        switch tab {
        case .whatsapp1: updated.whatsapp1Dnd = enabled
        case .whatsapp2: updated.whatsapp2Dnd = enabled
        case .whatsapp3: updated.whatsapp3Dnd = enabled
        }
        updateSettings(updated)
    }

    func toggleDnd(for tab: SidebarTab) {
        setDnd(!isDnd(for: tab), for: tab)
    }

    var areAllTabsDnd: Bool {
        SidebarTab.mainBarTabs.allSatisfy { isDnd(for: $0) }
    }

    func setAllDnd(_ muted: Bool) {
        var updated = settings
        updated.whatsapp1Dnd = muted
        updated.whatsapp2Dnd = muted
        updated.whatsapp3Dnd = muted
        updateSettings(updated)
    }

    func togglePrivacyMode() {
        setPrivacyMode(!isPrivacyModeEnabled)
    }

    func setPrivacyMode(_ enabled: Bool) {
        isPrivacyModeEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: privacyModeDefaultsKey)
        for controller in webControllers.values {
            controller.setPrivacyMode(enabled)
        }
    }

    private func applyAccountStatesToControllers() {
        for (tab, controller) in webControllers {
            controller.setDnd(isDnd(for: tab))
            controller.setPrivacyMode(isPrivacyModeEnabled)
        }
        notificationManager.updateDockBadge(totalUnread: totalUnreadCount)
    }

    func urlString(for tab: SidebarTab) -> String {
        "https://web.whatsapp.com"
    }

    func unreadCount(for tab: SidebarTab) -> Int {
        unreadCounts[tab] ?? 0
    }

    func controller(for tab: SidebarTab) -> IsolatedWebController? {
        webControllers[tab]
    }

    private func setupControllers() {
        let webTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]
        for tab in webTabs {
            guard let uuid = webSessionUUIDs[tab] else { continue }
            let controller = IsolatedWebController(tab: tab, sessionUUID: uuid, initialURL: urlString(for: tab))
            controller.onUnreadCountChange = { [weak self] sourceTab, count in
                guard let self else { return }
                self.unreadCounts[sourceTab] = count
                self.notificationManager.updateDockBadge(totalUnread: self.totalUnreadCount)
            }
            controller.onWebNotification = { [weak self] sourceTab, title, body in
                guard let self else { return }
                guard !self.isDnd(for: sourceTab) else { return }
                let prefix = self.label(for: sourceTab)
                let finalTitle = title.isEmpty ? prefix : "\(prefix) · \(title)"
                self.notificationManager.sendNativeNotification(
                    tab: sourceTab,
                    colorKey: self.accountColor(for: sourceTab),
                    contactTitle: title,
                    title: finalTitle,
                    body: body,
                    allowsActions: true
                )
            }
            controller.onOpenExternalURL = { url in
                NSWorkspace.shared.open(url)
            }
            controller.onWhatsAppLinkClicked = { [weak self] sourceTab, link in
                self?.openDeepLink(link, in: sourceTab)
            }
            controller.onDownloadRecorded = { [weak self] sourceTab, fileURL in
                guard let self else { return }
                self.recordDownload(tab: sourceTab, fileURL: fileURL)
                guard !self.isDnd(for: sourceTab) else { return }
                self.notificationManager.sendNativeNotification(
                    tab: sourceTab,
                    colorKey: self.accountColor(for: sourceTab),
                    subtitle: self.label(for: sourceTab),
                    contactTitle: "",
                    title: "Descarga completada",
                    body: fileURL.lastPathComponent,
                    allowsActions: false
                )
            }
            controller.setDnd(isDnd(for: tab))
            controller.setPrivacyMode(isPrivacyModeEnabled)
            webControllers[tab] = controller
        }

        if isSplitViewEnabled {
            ensureTabLoaded(selectedTab)
            ensureTabLoaded(secondarySplitTab)
        }

        // Stagger configured background preload tabs gently so WebKit doesn't choke on simultaneous SPA launches
        let preferredOrder: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]
        let backgroundPreloadTabs = preferredOrder.filter { preloadPrefs.preloadTabs.contains($0) }
        Task { @MainActor [weak self] in
            for (idx, tab) in backgroundPreloadTabs.enumerated() {
                let delayNs = UInt64((idx + 1) * 1_400_000_000)
                try? await Task.sleep(nanoseconds: delayNs)
                guard let self else { return }
                self.webControllers[tab]?.ensureLoaded()
            }
        }
    }

    private func setupNotifications() {
        notificationManager.requestAuthorization()
        notificationManager.onSelectTab = { [weak self] tab in
            guard let self else { return }
            self.selectTab(tab)
        }
        notificationManager.onSelectContact = { [weak self] tab, contactTitle in
            guard let self else { return }
            self.selectTab(tab)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                self?.webControllers[tab]?.focusChatByTitle(contactTitle)
            }
        }
        notificationManager.onMuteTab = { [weak self] tab in
            self?.setDnd(true, for: tab)
        }
        notificationManager.onQuickReplyToContact = { [weak self] tab, contactTitle, message in
            guard let self else { return }
            self.selectTab(tab)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.webControllers[tab]?.sendQuickReplyToContact(contactTitle, message: message)
            }
        }
    }

    // MARK: - Download History

    func recordDownload(tab: SidebarTab, fileURL: URL) {
        let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let item = DownloadHistoryItem(
            id: "dl_\(UUID().uuidString)",
            tab: tab,
            filename: fileURL.lastPathComponent,
            filePath: fileURL.path,
            fileSizeBytes: size,
            downloadedAt: Date()
        )
        downloadHistory.removeAll { $0.filePath == fileURL.path }
        downloadHistory.insert(item, at: 0)
        if downloadHistory.count > 50 {
            downloadHistory = Array(downloadHistory.prefix(50))
        }
        saveDownloadHistory()
    }

    func removeDownloadHistoryItem(_ id: String) {
        downloadHistory.removeAll { $0.id == id }
        saveDownloadHistory()
    }

    func clearDownloadHistory() {
        downloadHistory.removeAll()
        saveDownloadHistory()
    }

    private func loadDownloadHistory() {
        guard let data = try? Data(contentsOf: downloadsHistoryURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([DownloadHistoryItem].self, from: data) {
            downloadHistory = decoded
        }
    }

    private func saveDownloadHistory() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(downloadHistory) {
            try? data.write(to: downloadsHistoryURL, options: .atomic)
        }
    }

    // MARK: - Window Focus & Account Selection

    func activateOrOpenMainWindow(openWindow: OpenWindowAction) {
        NSApp.activate(ignoringOtherApps: true)
        if let window = mainWindow {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
    }

    func registerMainWindow(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        if let mainWindowCloseObserver {
            NotificationCenter.default.removeObserver(mainWindowCloseObserver)
        }
        mainWindow = window
        mainWindowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if let observer = self.mainWindowCloseObserver {
                    NotificationCenter.default.removeObserver(observer)
                    self.mainWindowCloseObserver = nil
                }
                self.mainWindow = nil
            }
        }
    }

    var activeCommandTab: SidebarTab {
        if isSplitViewEnabled {
            if focusedSplitTab == selectedTab || focusedSplitTab == secondarySplitTab {
                return focusedSplitTab
            }
        }
        return selectedTab
    }

    func selectTab(_ tab: SidebarTab) {
        if isSplitViewEnabled {
            if tab == selectedTab || tab == secondarySplitTab {
                focusedSplitTab = tab
                ensureTabLoaded(tab)
                return
            }
            if focusedSplitTab == secondarySplitTab {
                secondarySplitTab = tab
            } else {
                selectedTab = tab
            }
            focusedSplitTab = tab
            saveSplitViewPreferences()
            ensureTabLoaded(tab)
            return
        }
        selectedTab = tab
        focusedSplitTab = tab
        ensureTabLoaded(tab)
    }

    func toggleSplitView() {
        setSplitViewEnabled(!isSplitViewEnabled)
    }

    func setSplitViewEnabled(_ enabled: Bool) {
        if enabled {
            if secondarySplitTab == selectedTab {
                secondarySplitTab = SidebarTab.mainBarTabs.first(where: { $0 != selectedTab }) ?? .whatsapp2
            }
            isSplitViewEnabled = true
            focusedSplitTab = selectedTab
            ensureTabLoaded(selectedTab)
            ensureTabLoaded(secondarySplitTab)
        } else {
            let keepTab = activeCommandTab
            isSplitViewEnabled = false
            selectedTab = keepTab
            focusedSplitTab = keepTab
            ensureTabLoaded(keepTab)
        }
        saveSplitViewPreferences()
    }

    func setLeftSplitTab(_ tab: SidebarTab) {
        if !isSplitViewEnabled {
            selectTab(tab)
            return
        }
        if tab == secondarySplitTab {
            swapSplitPanes()
            return
        }
        selectedTab = tab
        focusedSplitTab = tab
        saveSplitViewPreferences()
        ensureTabLoaded(tab)
    }

    func setRightSplitTab(_ tab: SidebarTab) {
        if !isSplitViewEnabled {
            if tab == selectedTab {
                secondarySplitTab = SidebarTab.mainBarTabs.first(where: { $0 != tab }) ?? .whatsapp2
            } else {
                secondarySplitTab = tab
            }
            setSplitViewEnabled(true)
            return
        }
        if tab == selectedTab {
            swapSplitPanes()
            return
        }
        secondarySplitTab = tab
        focusedSplitTab = tab
        saveSplitViewPreferences()
        ensureTabLoaded(tab)
    }

    func swapSplitPanes() {
        guard isSplitViewEnabled else { return }
        let oldLeft = selectedTab
        selectedTab = secondarySplitTab
        secondarySplitTab = oldLeft
        saveSplitViewPreferences()
    }

    func focusPaneTab(_ tab: SidebarTab) {
        guard isSplitViewEnabled else { return }
        guard tab == selectedTab || tab == secondarySplitTab else { return }
        if focusedSplitTab != tab {
            focusedSplitTab = tab
        }
    }

    func setSplitRatio(_ rawRatio: CGFloat, persist: Bool = false) {
        let clamped = min(max(rawRatio, 0.28), 0.72)
        splitRatio = clamped
        if persist {
            UserDefaults.standard.set(Double(clamped), forKey: splitRatioDefaultsKey)
        }
    }

    private func loadSplitViewPreferences() {
        isSplitViewEnabled = UserDefaults.standard.bool(forKey: splitEnabledDefaultsKey)
        if let rawSec = UserDefaults.standard.string(forKey: splitSecondaryDefaultsKey),
           let parsedSec = SidebarTab(rawValue: rawSec),
           parsedSec != selectedTab {
            secondarySplitTab = parsedSec
        } else {
            secondarySplitTab = SidebarTab.mainBarTabs.first(where: { $0 != selectedTab }) ?? .whatsapp2
        }
        let savedRatio = UserDefaults.standard.double(forKey: splitRatioDefaultsKey)
        if savedRatio >= 0.28 && savedRatio <= 0.72 {
            splitRatio = CGFloat(savedRatio)
        }
        focusedSplitTab = selectedTab
    }

    private func saveSplitViewPreferences() {
        UserDefaults.standard.set(isSplitViewEnabled, forKey: splitEnabledDefaultsKey)
        UserDefaults.standard.set(secondarySplitTab.rawValue, forKey: splitSecondaryDefaultsKey)
        UserDefaults.standard.set(Double(splitRatio), forKey: splitRatioDefaultsKey)
    }

    // MARK: - Incoming wa.me / whatsapp:// Deep Links

    func handleIncomingURL(_ url: URL) {
        var resolvedURL = url
        if url.isFileURL && url.pathExtension.lowercased() == "webloc" {
            if let data = try? Data(contentsOf: url),
               let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
               let rawLink = plist["URL"] as? String,
               let parsedWebloc = URL(string: rawLink) {
                resolvedURL = parsedWebloc
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        if let mainWindow {
            if mainWindow.isMiniaturized {
                mainWindow.deminiaturize(nil)
            }
            mainWindow.makeKeyAndOrderFront(nil)
        }

        guard let deepLink = WhatsAppDeepLink.parse(resolvedURL) else {
            return
        }

        switch settings.linkOpenBehavior {
        case .ask:
            pendingDeepLink = deepLink
        case .active:
            openDeepLink(deepLink, in: activeCommandTab)
        case .whatsapp1, .whatsapp2, .whatsapp3:
            if let fixedTab = settings.linkOpenBehavior.fixedTab {
                openDeepLink(deepLink, in: fixedTab)
            } else {
                pendingDeepLink = deepLink
            }
        }
    }

    func openDeepLink(_ link: WhatsAppDeepLink, in tab: SidebarTab, rememberChoice: Bool = false) {
        if rememberChoice {
            var updated = settings
            switch tab {
            case .whatsapp1: updated.linkOpenBehavior = .whatsapp1
            case .whatsapp2: updated.linkOpenBehavior = .whatsapp2
            case .whatsapp3: updated.linkOpenBehavior = .whatsapp3
            }
            updateSettings(updated)
        }
        pendingDeepLink = nil
        selectTab(tab)
        webControllers[tab]?.openDeepLink(link)
    }

    func dismissPendingDeepLink() {
        pendingDeepLink = nil
    }

    private func ensureTabLoaded(_ tab: SidebarTab) {
        webControllers[tab]?.ensureLoaded()
    }

    // MARK: - Popovers & Global Search

    private func closeUtilityPopovers(except keep: String? = nil) {
        if keep != "search" { showingGlobalSearchPopover = false }
        if keep != "newChat" { showingNewChatPopover = false }
        if keep != "quickReplies" { showingQuickRepliesPopover = false }
    }

    func openGlobalSearchModal() {
        closeUtilityPopovers(except: "search")
        showingGlobalSearchPopover = true
        refreshGlobalSearchChats()
    }

    func openNewChatModal() {
        closeUtilityPopovers(except: "newChat")
        showingNewChatPopover = true
    }

    func openQuickRepliesModal() {
        closeUtilityPopovers(except: "quickReplies")
        showingQuickRepliesPopover = true
    }

    func refreshGlobalSearchChats() {
        let tabs = SidebarTab.mainBarTabs
        isRefreshingGlobalChats = true
        var pending = tabs.count
        for tab in tabs {
            guard let controller = webControllers[tab], controller.isLoadedInMemory else {
                pending -= 1
                if pending <= 0 { isRefreshingGlobalChats = false }
                continue
            }
            controller.fetchVisibleChats { [weak self] hits in
                guard let self else { return }
                if !hits.isEmpty {
                    self.cachedChatsByTab[tab] = hits
                }
                pending -= 1
                if pending <= 0 {
                    self.isRefreshingGlobalChats = false
                }
            }
        }
    }

    func jumpToChatResult(tab: SidebarTab, chatTitle: String) {
        selectTab(tab)
        showingGlobalSearchPopover = false
        let cleaned = chatTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.webControllers[tab]?.focusChatByTitle(cleaned)
        }
    }

    func openUnsavedChat(phone: String, initialText: String, tab: SidebarTab) {
        selectTab(tab)
        webControllers[tab]?.openChatWithPhone(phone, initialText: initialText)
        showingNewChatPopover = false
    }

    func insertQuickReply(_ reply: QuickReplyTemplate, completion: ((Bool) -> Void)? = nil) {
        guard let controller = webControllers[activeCommandTab] else {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(reply.body, forType: .string)
            completion?(false)
            return
        }
        controller.insertTextIntoActiveChat(reply.body) { inserted in
            if !inserted {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(reply.body, forType: .string)
            }
            completion?(inserted)
        }
    }

    func saveQuickReply(_ reply: QuickReplyTemplate) {
        let title = String(reply.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let body = String(reply.body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        guard !title.isEmpty, !body.isEmpty else { return }

        var cleaned = reply
        cleaned.title = title
        cleaned.body = body
        cleaned.updatedAt = Date()

        if let idx = quickReplies.firstIndex(where: { $0.id == cleaned.id }) {
            quickReplies[idx] = cleaned
        } else {
            quickReplies.append(cleaned)
        }
        quickReplies.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        saveLocal()
    }

    func deleteQuickReply(id: String) {
        quickReplies.removeAll { $0.id == id }
        saveLocal()
    }

    // MARK: - RAM Saving & Preload Configuration

    var activeMemoryWebCount: Int {
        webControllers.values.filter(\.isLoadedInMemory).count
    }

    func isTabLoadedInMemory(_ tab: SidebarTab) -> Bool {
        webControllers[tab]?.isLoadedInMemory ?? false
    }

    func isTabCurrentlyVisible(_ tab: SidebarTab) -> Bool {
        selectedTab == tab || (isSplitViewEnabled && secondarySplitTab == tab)
    }

    func suspendWebTab(_ tab: SidebarTab) {
        guard !isTabCurrentlyVisible(tab) else { return }
        webControllers[tab]?.suspend()
        objectWillChange.send()
    }

    @discardableResult
    func suspendAllInactiveWebTabs() -> Int {
        var suspendedCount = 0
        for (tab, controller) in webControllers {
            if controller.isLoadedInMemory && !isTabCurrentlyVisible(tab) {
                controller.suspend()
                suspendedCount += 1
            }
        }
        if suspendedCount > 0 {
            objectWillChange.send()
        }
        return suspendedCount
    }

    private func evaluateAutoSuspendIfNeeded() {
        let minutes = preloadPrefs.autoSuspendMinutes
        guard minutes > 0 else { return }
        let threshold = TimeInterval(minutes * 60)
        let now = Date()
        var changed = false

        for (tab, controller) in webControllers {
            if controller.isLoadedInMemory && !isTabCurrentlyVisible(tab) {
                if now.timeIntervalSince(controller.lastAccessedAt) >= threshold {
                    controller.suspend()
                    changed = true
                }
            }
        }
        if changed {
            objectWillChange.send()
        }
    }

    func isPreloadEnabled(for tab: SidebarTab) -> Bool {
        preloadPrefs.preloadTabs.contains(tab)
    }

    func setPreloadEnabled(_ enabled: Bool, for tab: SidebarTab) {
        if enabled {
            if !preloadPrefs.preloadTabs.contains(tab) {
                preloadPrefs.preloadTabs.append(tab)
            }
        } else {
            preloadPrefs.preloadTabs.removeAll { $0 == tab }
        }
        savePreloadPreferences()
    }

    func setAutoSuspendMinutes(_ minutes: Int) {
        preloadPrefs.autoSuspendMinutes = max(0, minutes)
        savePreloadPreferences()
    }

    private func loadPreloadPreferences() {
        if let data = UserDefaults.standard.data(forKey: preloadPrefsDefaultsKey),
           let decoded = try? JSONDecoder().decode(WebPreloadPreferences.self, from: data) {
            preloadPrefs = decoded
        } else {
            preloadPrefs = .defaults
        }
    }

    private func savePreloadPreferences() {
        if let data = try? JSONEncoder().encode(preloadPrefs) {
            UserDefaults.standard.set(data, forKey: preloadPrefsDefaultsKey)
        }
    }

    // MARK: - Maintenance Lifecycle

    private func setupMaintenanceLifecycle() {
        maintenanceTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.evaluateAutoSuspendIfNeeded()
            }
        }
    }

    // MARK: - Settings

    func updateSettings(_ updated: WorkspaceSettings) {
        settings = updated
        saveLocal()
        applyAccountStatesToControllers()
    }

    // MARK: - Local JSON Cache

    private func saveLocal() {
        let snapshot = WorkspaceSnapshot(settings: settings, quickReplies: quickReplies)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: saveURL, options: .atomic)
        } catch {
            print("Error saving workspace: \(error)")
        }
    }

    private func loadLocal() {
        guard FileManager.default.fileExists(atPath: saveURL.path) else {
            settings = .defaults
            quickReplies = QuickReplyTemplate.defaults
            saveLocal()
            return
        }
        do {
            let data = try Data(contentsOf: saveURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(WorkspaceSnapshot.self, from: data)
            self.settings = snapshot.settings
            self.quickReplies = snapshot.quickReplies ?? QuickReplyTemplate.defaults
        } catch {
            self.settings = .defaults
            self.quickReplies = QuickReplyTemplate.defaults
            saveLocal()
        }
    }
}

import Foundation
import SwiftUI
import AppKit

private struct SyncQueueState: Codable {
    var pendingSettingsUpsert: Bool = false
    var pendingSettingsUpdatedAt: Date? = nil
    var pendingTaskUpserts: Set<String> = []
    var pendingTaskDeletes: Set<String> = []
    var pendingNoteUpserts: Set<String> = []
    var pendingNoteDeletes: Set<String> = []
    var pendingMaintenanceUpserts: Set<String> = []
    var pendingMaintenanceDeletes: Set<String> = []
    var pendingBookmarksSync: Bool = false
    var syncedTaskIDs: Set<String> = []
    var syncedNoteIDs: Set<String> = []
    var syncedMaintenanceIDs: Set<String> = []

    var totalPendingCount: Int {
        (pendingSettingsUpsert ? 1 : 0)
            + pendingTaskUpserts.count
            + pendingTaskDeletes.count
            + pendingNoteUpserts.count
            + pendingNoteDeletes.count
            + pendingMaintenanceUpserts.count
            + pendingMaintenanceDeletes.count
            + (pendingBookmarksSync ? 1 : 0)
    }
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var selectedTab: SidebarTab = .tasks
    @Published var secondaryTab: SidebarTab = .teams
    @Published var isSecondMonitorOpen = false
    @Published var webHostRefreshNonce: Int = 0
    @Published var showYouTubeMusicBrowser = false
    @Published var youtubeMusicDropdownRole: WindowRole? = nil
    @Published var musicState = YouTubeMusicState()

    @Published var tasks: [TaskItem] = []
    @Published var notes: [NoteItem] = []
    @Published var maintenanceJobs: [MaintenanceJob] = []
    @Published var unreadCounts: [SidebarTab: Int] = [:]

    @Published var selectedMailAccount: MailAccount = .gmail
    @Published var mailAccountOrder: [MailAccount] = MailAccount.defaultOrder
    @Published var mailCustomizations: [MailAccount: MailAccountCustomization] = [:]
    @Published var hostingerMailURL: String = UserDefaults.standard.string(forKey: "organiza_hostinger_mail_url") ?? "https://mail.hostinger.com"
    @Published var mailUnreadCounts: [MailAccount: Int] = [:]
    @Published var preloadPrefs: WebPreloadPreferences = .defaults

    private let mailOrderDefaultsKey = "organiza_mail_account_order_v1"
    private let mailCustomizationsDefaultsKey = "organiza_mail_customizations_v1"
    private let preloadPrefsDefaultsKey = "organiza_web_preload_prefs_v1"

    @Published var isSyncing = false
    @Published var syncError: String? = nil
    @Published var lastSyncedAt: Date? = nil
    @Published private(set) var pendingSyncCount: Int = 0

    let firebaseSync = FirebaseSyncService()
    let notificationManager = NotificationManager()
    let safariBrowser = SafariBrowserStore()

    // Deterministic UUIDs per web slot so WKWebsiteDataStore persists sessions independently across launches
    let webSessionUUIDs: [SidebarTab: UUID] = [
        .odoo: UUID(uuidString: "A0000001-0000-0000-0000-000000000001")!,
        .teams: UUID(uuidString: "A0000001-0000-0000-0000-000000000002")!,
        .whatsapp1: UUID(uuidString: "A0000001-0000-0000-0000-000000000003")!,
        .whatsapp2: UUID(uuidString: "A0000001-0000-0000-0000-000000000004")!,
        .whatsapp3: UUID(uuidString: "A0000001-0000-0000-0000-000000000005")!,
        .youtubeMusic: UUID(uuidString: "A0000001-0000-0000-0000-000000000006")!
    ]

    private(set) var webControllers: [SidebarTab: IsolatedWebController] = [:]
    private(set) var mailControllers: [MailAccount: IsolatedWebController] = [:]

    private let saveURL: URL
    private let syncQueueURL: URL
    private var syncQueue = SyncQueueState()
    private var syncTimer: Timer?
    private var noteDebounceTask: Task<Void, Never>?
    private var bookmarkSyncDebounceTask: Task<Void, Never>?
    private var activeObserver: NSObjectProtocol?

    private weak var primaryWindow: NSWindow?
    private weak var secondaryWindow: NSWindow?
    private var isPrimaryOpen = false
    private var isSecondaryOpen = false
    private var pendingPositionRole: WindowRole?
    private weak var pendingSourceWindow: NSWindow?
    private var windowCloseObservers: [ObjectIdentifier: NSObjectProtocol] = [:]
    private var closingWindowIDs: Set<ObjectIdentifier> = []

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("Organiza", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.saveURL = folder.appendingPathComponent("workspace_v3.json")
        self.syncQueueURL = folder.appendingPathComponent("pending_sync_queue.json")

        loadLocal()
        loadSyncQueue()
        loadPreloadPreferences()
        loadMailPreferences()
        setupControllers()
        setupNotifications()
        setupSyncLifecycle()
    }

    var isCloudConnected: Bool {
        firebaseSync.isSignedIn
    }

    var cloudUserEmail: String {
        firebaseSync.session?.email ?? ""
    }

    var sortedTasks: [TaskItem] {
        tasks.sorted { lhs, rhs in
            if lhs.status == .completed && rhs.status != .completed { return false }
            if lhs.status != .completed && rhs.status == .completed { return true }
            return lhs.createdAt > rhs.createdAt
        }
    }

    var sortedNotes: [NoteItem] {
        notes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    var sortedMaintenanceJobs: [MaintenanceJob] {
        maintenanceJobs.sorted { $0.scheduledDate < $1.scheduledDate }
    }

    func label(for tab: SidebarTab) -> String {
        switch tab {
        case .whatsapp1: return settings.whatsapp1Label
        case .whatsapp2: return settings.whatsapp2Label
        case .whatsapp3: return settings.whatsapp3Label
        default: return tab.defaultTitle
        }
    }

    func urlString(for tab: SidebarTab) -> String {
        switch tab {
        case .odoo: return settings.odooURL
        case .teams: return settings.teamsURL
        case .whatsapp1, .whatsapp2, .whatsapp3: return "https://web.whatsapp.com"
        case .youtubeMusic: return "https://music.youtube.com"
        case .tasks, .notes, .maintenance, .browser, .mail: return ""
        }
    }

    func mailURLString(for account: MailAccount) -> String {
        switch account {
        case .hostinger:
            let trimmed = hostingerMailURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? account.defaultURL : trimmed
        default:
            return account.defaultURL
        }
    }

    func updateHostingerMailURL(_ rawURL: String) {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let clean = trimmed.isEmpty ? "https://mail.hostinger.com" : String(trimmed.prefix(500))
        hostingerMailURL = clean
        UserDefaults.standard.set(clean, forKey: "organiza_hostinger_mail_url")
        mailControllers[.hostinger]?.updateConfiguredURLIfNeeded(clean)
    }

    // MARK: - Mail Account Order & Icon Customization

    var isMailOrderDefault: Bool {
        mailAccountOrder == MailAccount.defaultOrder
    }

    func customization(for account: MailAccount) -> MailAccountCustomization {
        mailCustomizations[account] ?? MailAccountCustomization.defaultFor(account)
    }

    func mailTitle(for account: MailAccount) -> String {
        let custom = customization(for: account).customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? account.title : custom
    }

    func updateMailCustomization(_ updated: MailAccountCustomization, for account: MailAccount) {
        var sanitized = updated
        sanitized.customLabel = String(updated.customLabel.prefix(40))
        sanitized.monogram = String(updated.monogram.prefix(3))
        if sanitized.mode == .brand && sanitized.customLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            mailCustomizations.removeValue(forKey: account)
        } else {
            mailCustomizations[account] = sanitized
        }
        saveMailCustomizations()
    }

    func resetMailCustomization(for account: MailAccount) {
        mailCustomizations.removeValue(forKey: account)
        saveMailCustomizations()
    }

    func moveMailAccount(_ dragged: MailAccount, toTarget target: MailAccount) {
        guard dragged != target,
              let fromIdx = mailAccountOrder.firstIndex(of: dragged),
              let toIdx = mailAccountOrder.firstIndex(of: target) else {
            return
        }
        var next = mailAccountOrder
        let item = next.remove(at: fromIdx)
        next.insert(item, at: toIdx)
        mailAccountOrder = next
        saveMailOrder()
    }

    func moveMailAccountStep(_ account: MailAccount, delta: Int) {
        guard let idx = mailAccountOrder.firstIndex(of: account) else { return }
        let targetIdx = idx + delta
        guard targetIdx >= 0 && targetIdx < mailAccountOrder.count else { return }
        var next = mailAccountOrder
        next.swapAt(idx, targetIdx)
        mailAccountOrder = next
        saveMailOrder()
    }

    func resetMailAccountOrder() {
        mailAccountOrder = MailAccount.defaultOrder
        saveMailOrder()
    }

    private func loadMailPreferences() {
        if let rawOrder = UserDefaults.standard.stringArray(forKey: mailOrderDefaultsKey) {
            var seen = Set<MailAccount>()
            var resolved: [MailAccount] = []
            for key in rawOrder {
                if let account = MailAccount(rawValue: key), !seen.contains(account) {
                    seen.insert(account)
                    resolved.append(account)
                }
            }
            for account in MailAccount.defaultOrder where !seen.contains(account) {
                resolved.append(account)
            }
            mailAccountOrder = resolved
        } else {
            mailAccountOrder = MailAccount.defaultOrder
        }

        if let first = mailAccountOrder.first {
            selectedMailAccount = first
        }

        if let data = UserDefaults.standard.data(forKey: mailCustomizationsDefaultsKey),
           let decoded = try? JSONDecoder().decode([String: MailAccountCustomization].self, from: data) {
            var mapped: [MailAccount: MailAccountCustomization] = [:]
            for (rawKey, value) in decoded {
                if let account = MailAccount(rawValue: rawKey) {
                    mapped[account] = value
                }
            }
            mailCustomizations = mapped
        }
    }

    private func saveMailOrder() {
        UserDefaults.standard.set(mailAccountOrder.map(\.rawValue), forKey: mailOrderDefaultsKey)
    }

    private func saveMailCustomizations() {
        let keyed = Dictionary(uniqueKeysWithValues: mailCustomizations.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(keyed) {
            UserDefaults.standard.set(data, forKey: mailCustomizationsDefaultsKey)
        }
    }

    func unreadCount(for tab: SidebarTab) -> Int {
        unreadCounts[tab] ?? 0
    }

    func mailUnreadCount(for account: MailAccount) -> Int {
        mailUnreadCounts[account] ?? 0
    }

    func controller(for tab: SidebarTab) -> IsolatedWebController? {
        webControllers[tab]
    }

    func mailController(for account: MailAccount) -> IsolatedWebController? {
        mailControllers[account]
    }

    private func setupControllers() {
        let webTabs: [SidebarTab] = [.odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3, .youtubeMusic]
        for tab in webTabs {
            guard let uuid = webSessionUUIDs[tab] else { continue }
            let controller = IsolatedWebController(tab: tab, sessionUUID: uuid, initialURL: urlString(for: tab))
            controller.onUnreadCountChange = { [weak self] sourceTab, count in
                guard let self else { return }
                self.unreadCounts[sourceTab] = count
                let total = self.unreadCounts.values.reduce(0, +)
                self.notificationManager.updateDockBadge(totalUnread: total)
            }
            controller.onWebNotification = { [weak self] sourceTab, title, body in
                guard let self else { return }
                let prefix = self.label(for: sourceTab)
                let finalTitle = title.isEmpty ? prefix : "\(prefix) · \(title)"
                self.notificationManager.sendNativeNotification(tab: sourceTab, title: finalTitle, body: body)
            }
            if tab == .youtubeMusic {
                controller.onMusicStateChange = { [weak self] state in
                    self?.musicState = state
                }
            }
            controller.onOpenExternalURL = { url in
                NSWorkspace.shared.open(url)
            }
            controller.onDownloadRecorded = { [weak self] filename in
                guard let self else { return }
                self.notificationManager.sendNativeNotification(
                    tab: tab,
                    subtitle: self.label(for: tab),
                    title: "Descarga completada",
                    body: filename
                )
            }
            webControllers[tab] = controller
        }

        for account in MailAccount.allCases {
            let controller = IsolatedWebController(
                tab: .mail,
                sessionUUID: account.sessionUUID,
                initialURL: mailURLString(for: account)
            )
            controller.onUnreadCountChange = { [weak self] _, count in
                guard let self else { return }
                self.mailUnreadCounts[account] = count
                self.unreadCounts[.mail] = self.mailUnreadCounts.values.reduce(0, +)
                let total = self.unreadCounts.values.reduce(0, +)
                self.notificationManager.updateDockBadge(totalUnread: total)
            }
            controller.onWebNotification = { [weak self] _, title, body in
                guard let self else { return }
                let accountTitle = self.mailTitle(for: account)
                let finalTitle = title.isEmpty ? accountTitle : "\(accountTitle) · \(title)"
                self.notificationManager.sendNativeNotification(
                    tab: .mail,
                    mailAccount: account,
                    mailCustomization: self.customization(for: account),
                    title: finalTitle,
                    body: body
                )
            }
            controller.onOpenExternalURL = { url in
                NSWorkspace.shared.open(url)
            }
            controller.onDownloadRecorded = { [weak self] filename in
                guard let self else { return }
                self.notificationManager.sendNativeNotification(
                    tab: .mail,
                    mailAccount: account,
                    mailCustomization: self.customization(for: account),
                    subtitle: self.mailTitle(for: account),
                    title: "Descarga completada",
                    body: filename
                )
            }
            mailControllers[account] = controller
        }

        safariBrowser.onDownloadRecorded = { [weak self] filename in
            guard let self else { return }
            self.notificationManager.sendNativeNotification(
                tab: .browser,
                subtitle: "Navegador",
                title: "Descarga completada",
                body: filename
            )
        }

        safariBrowser.onBookmarksChanged = { [weak self] in
            self?.handleBrowserBookmarksChanged()
        }

        // Stagger configured background preload tabs gently so WebKit doesn't choke on simultaneous SPA launches
        let preferredOrder: [SidebarTab] = [.whatsapp1, .teams, .whatsapp2, .whatsapp3, .odoo, .youtubeMusic]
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
        notificationManager.onSelectTab = { [weak self] tab, mailAccount in
            guard let self else { return }
            if !self.isPrimaryOpen && self.isSecondaryOpen {
                self.selectSecondaryTab(tab)
            } else {
                self.selectMainTab(tab)
            }
            if tab == .mail, let mailAccount {
                self.selectMailAccount(mailAccount)
            }
        }
    }

    // MARK: - Dual Monitor & Symmetric Window Support

    func activeTab(for role: WindowRole) -> SidebarTab {
        role == .primary ? selectedTab : secondaryTab
    }

    func selectTab(_ tab: SidebarTab, for role: WindowRole) {
        switch role {
        case .primary:
            selectMainTab(tab)
        case .secondary:
            selectSecondaryTab(tab)
        }
    }

    func selectMailAccount(_ account: MailAccount) {
        selectedMailAccount = account
        mailControllers[account]?.ensureLoaded()
    }

    func toggleYouTubeMusicBrowser(from role: WindowRole) {
        if showYouTubeMusicBrowser && youtubeMusicDropdownRole == role {
            showYouTubeMusicBrowser = false
            youtubeMusicDropdownRole = nil
        } else {
            youtubeMusicDropdownRole = role
            showYouTubeMusicBrowser = true
            webControllers[.youtubeMusic]?.ensureLoaded()
        }
    }

    func registerWindow(_ window: NSWindow, role: WindowRole) {
        let key = ObjectIdentifier(window)
        guard !closingWindowIDs.contains(key) else { return }

        switch role {
        case .primary:
            primaryWindow = window
            isPrimaryOpen = true
        case .secondary:
            secondaryWindow = window
            isSecondaryOpen = true
        }
        isSecondMonitorOpen = isPrimaryOpen && isSecondaryOpen

        if windowCloseObservers[key] == nil {
            windowCloseObservers[key] = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.closingWindowIDs.insert(key)
                    self.windowCloseObservers.removeValue(forKey: key)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                        self?.closingWindowIDs.remove(key)
                    }
                    switch role {
                    case .primary:
                        self.primaryWindow = nil
                        self.isPrimaryOpen = false
                    case .secondary:
                        self.secondaryWindow = nil
                        self.isSecondaryOpen = false
                    }
                    self.isSecondMonitorOpen = self.isPrimaryOpen && self.isSecondaryOpen
                    if self.youtubeMusicDropdownRole == role {
                        self.showYouTubeMusicBrowser = false
                        self.youtubeMusicDropdownRole = nil
                    }
                    self.scheduleWebHostRefresh()
                }
            }
        }

        if pendingPositionRole == role {
            pendingPositionRole = nil
            let sourceWin = pendingSourceWindow
            pendingSourceWindow = nil
            positionWindow(window, oppositeTo: sourceWin)
            scheduleWebHostRefresh()
        }
    }

    func toggleDualMonitor(from role: WindowRole, openWindow: OpenWindowAction) {
        let otherRole: WindowRole = (role == .primary) ? .secondary : .primary

        if isSecondMonitorOpen {
            // Close the OTHER window, keeping the window where the user clicked open
            let windowToClose = (otherRole == .primary) ? primaryWindow : secondaryWindow
            if let windowToClose {
                closingWindowIDs.insert(ObjectIdentifier(windowToClose))
            }
            windowToClose?.close()
            scheduleWebHostRefresh()
            return
        }

        closingWindowIDs.removeAll()
        let sourceWindow = (role == .primary ? primaryWindow : secondaryWindow) ?? NSApp.keyWindow

        // Ensure the newly opened window does not collide on the same hosted WebView tab
        if otherRole == .secondary {
            if selectedTab.usesHostedWebViews && secondaryTab == selectedTab {
                secondaryTab = (selectedTab == .teams) ? .whatsapp1 : .teams
            }
        } else {
            if secondaryTab.usesHostedWebViews && selectedTab == secondaryTab {
                selectedTab = (secondaryTab == .tasks) ? .notes : .tasks
            }
        }

        pendingPositionRole = otherRole
        pendingSourceWindow = sourceWindow
        openWindow(id: otherRole == .primary ? "main" : "secondary")
    }

    func selectMainTab(_ tab: SidebarTab) {
        if isSecondMonitorOpen && tab.usesHostedWebViews && secondaryTab == tab {
            let previous = selectedTab
            selectedTab = tab
            secondaryTab = (previous != tab) ? previous : (tab == .teams ? .whatsapp1 : .teams)
            scheduleWebHostRefresh()
        } else {
            selectedTab = tab
            if isSecondMonitorOpen {
                scheduleWebHostRefresh()
            }
        }
        ensureTabLoaded(tab)
    }

    func selectSecondaryTab(_ tab: SidebarTab) {
        if isSecondMonitorOpen && tab.usesHostedWebViews && selectedTab == tab {
            let previous = secondaryTab
            secondaryTab = tab
            selectedTab = (previous != tab) ? previous : (tab == .tasks ? .notes : .tasks)
            scheduleWebHostRefresh()
        } else {
            secondaryTab = tab
            if isSecondMonitorOpen {
                scheduleWebHostRefresh()
            }
        }
        ensureTabLoaded(tab)
    }

    private func scheduleWebHostRefresh() {
        webHostRefreshNonce &+= 1
        DispatchQueue.main.async { [weak self] in
            self?.webHostRefreshNonce &+= 1
        }
    }

    private func ensureTabLoaded(_ tab: SidebarTab) {
        if tab == .mail {
            mailControllers[selectedMailAccount]?.ensureLoaded()
        } else if tab == .browser {
            return
        } else {
            webControllers[tab]?.ensureLoaded()
        }
    }

    // MARK: - RAM Saving & Preload Configuration

    var activeMemoryWebCount: Int {
        let webActive = webControllers.values.filter(\.isLoadedInMemory).count
        let mailActive = mailControllers.values.filter(\.isLoadedInMemory).count
        return webActive + mailActive
    }

    func isTabLoadedInMemory(_ tab: SidebarTab) -> Bool {
        webControllers[tab]?.isLoadedInMemory ?? false
    }

    func isMailLoadedInMemory(_ account: MailAccount) -> Bool {
        mailControllers[account]?.isLoadedInMemory ?? false
    }

    func isTabCurrentlyVisible(_ tab: SidebarTab) -> Bool {
        if tab == .youtubeMusic {
            return showYouTubeMusicBrowser || musicState.isPlaying
        }
        if selectedTab == tab { return true }
        if isSecondMonitorOpen && secondaryTab == tab { return true }
        return false
    }

    func suspendWebTab(_ tab: SidebarTab) {
        guard !isTabCurrentlyVisible(tab) else { return }
        webControllers[tab]?.suspend()
        objectWillChange.send()
    }

    func suspendMailAccount(_ account: MailAccount) {
        let mailVisible = isTabCurrentlyVisible(.mail)
        if mailVisible && selectedMailAccount == account { return }
        mailControllers[account]?.suspend()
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
        let mailVisible = isTabCurrentlyVisible(.mail)
        for (account, controller) in mailControllers {
            if controller.isLoadedInMemory && !(mailVisible && selectedMailAccount == account) {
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
        let mailVisible = isTabCurrentlyVisible(.mail)
        for (account, controller) in mailControllers {
            if controller.isLoadedInMemory && !(mailVisible && selectedMailAccount == account) {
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

    private func positionWindow(_ window: NSWindow, oppositeTo sourceWindow: NSWindow?) {
        let screens = NSScreen.screens
        if screens.count > 1 {
            let sourceScreen = sourceWindow?.screen
            let targetScreen: NSScreen
            if let sourceScreen, let other = screens.first(where: { $0 != sourceScreen }) {
                targetScreen = other
            } else {
                targetScreen = screens[1]
            }
            window.setFrame(targetScreen.visibleFrame, display: true, animate: true)
        } else if let visible = screens.first?.visibleFrame {
            let halfWidth = max(640, visible.width * 0.49)
            let sourceOnRight = (sourceWindow?.frame.midX ?? visible.minX) > visible.midX
            let x = sourceOnRight ? visible.minX : (visible.maxX - halfWidth)
            let frame = NSRect(x: x, y: visible.minY, width: halfWidth, height: visible.height)
            window.setFrame(frame, display: true, animate: true)
        }
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - Cloud Sync Lifecycle

    private func setupSyncLifecycle() {
        if firebaseSync.isSignedIn {
            Task { await syncFromCloud() }
        }

        syncTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.evaluateAutoSuspendIfNeeded()
                if self.firebaseSync.isSignedIn {
                    await self.syncFromCloud()
                }
            }
        }

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                if self.firebaseSync.isSignedIn {
                    await self.syncFromCloud()
                }
            }
        }
    }

    func connectGoogleViaBrowser() async {
        syncError = nil
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await firebaseSync.signInWithGoogleWebBridge()
            try await firebaseSync.ensureUserBootstrap(settings: settings)
            await syncFromCloud()
        } catch {
            syncError = error.localizedDescription
        }
    }

    func connectWithSyncCode(_ code: String) async {
        syncError = nil
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await firebaseSync.importSyncCode(code)
            try await firebaseSync.ensureUserBootstrap(settings: settings)
            await syncFromCloud()
        } catch {
            syncError = error.localizedDescription
        }
    }

    func disconnectCloud() {
        firebaseSync.signOut()
        syncQueue = SyncQueueState()
        saveSyncQueue()
        syncError = nil
        lastSyncedAt = nil
    }

    private func flushPendingMutations() async -> Bool {
        guard firebaseSync.isSignedIn else { return false }
        var hadFailure = false

        if syncQueue.pendingSettingsUpsert {
            do {
                try await firebaseSync.saveSettings(settings)
                syncQueue.pendingSettingsUpsert = false
                syncQueue.pendingSettingsUpdatedAt = nil
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingTaskDeletes) {
            do {
                try await firebaseSync.deleteTask(id)
                syncQueue.pendingTaskDeletes.remove(id)
                syncQueue.syncedTaskIDs.remove(id)
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingTaskUpserts) {
            guard let item = tasks.first(where: { $0.id == id }) else {
                syncQueue.pendingTaskUpserts.remove(id)
                continue
            }
            do {
                try await firebaseSync.upsertTask(item)
                syncQueue.pendingTaskUpserts.remove(id)
                syncQueue.syncedTaskIDs.insert(id)
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingNoteDeletes) {
            do {
                try await firebaseSync.deleteNote(id)
                syncQueue.pendingNoteDeletes.remove(id)
                syncQueue.syncedNoteIDs.remove(id)
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingNoteUpserts) {
            guard let note = notes.first(where: { $0.id == id }) else {
                syncQueue.pendingNoteUpserts.remove(id)
                continue
            }
            do {
                try await firebaseSync.upsertNote(note)
                syncQueue.pendingNoteUpserts.remove(id)
                syncQueue.syncedNoteIDs.insert(id)
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingMaintenanceDeletes) {
            do {
                try await firebaseSync.deleteMaintenanceJob(id)
                syncQueue.pendingMaintenanceDeletes.remove(id)
                syncQueue.syncedMaintenanceIDs.remove(id)
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingMaintenanceUpserts) {
            guard let job = maintenanceJobs.first(where: { $0.id == id }) else {
                syncQueue.pendingMaintenanceUpserts.remove(id)
                continue
            }
            do {
                try await firebaseSync.upsertMaintenanceJob(job)
                syncQueue.pendingMaintenanceUpserts.remove(id)
                syncQueue.syncedMaintenanceIDs.insert(id)
            } catch {
                hadFailure = true
            }
        }

        if syncQueue.pendingBookmarksSync && safariBrowser.syncBookmarksWithCloud {
            do {
                let desired = safariBrowser.flattenedBookmarksForCloud()
                try await firebaseSync.syncBrowserBookmarks(desired: desired)
                syncQueue.pendingBookmarksSync = false
            } catch {
                hadFailure = true
            }
        }

        saveSyncQueue()
        return !hadFailure
    }

    func syncFromCloud() async {
        guard firebaseSync.isSignedIn else { return }
        if isSyncing { return }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        do {
            try await firebaseSync.ensureUserBootstrap(settings: settings)
            _ = await flushPendingMutations()

            let (remoteSettings, remoteTasks, remoteNotes, remoteJobs, remoteBookmarks) = try await firebaseSync.fetchAll()
            var changed = false

            if !syncQueue.pendingSettingsUpsert, let remoteSettings, self.settings != remoteSettings {
                self.settings = remoteSettings
                changed = true
            }

            let taskMerge = mergeItems(
                local: self.tasks,
                remote: remoteTasks,
                pendingUpserts: syncQueue.pendingTaskUpserts,
                pendingDeletes: syncQueue.pendingTaskDeletes,
                previouslySyncedIDs: syncQueue.syncedTaskIDs,
                idOf: \.id,
                updatedAtOf: \.updatedAt
            )
            syncQueue.pendingTaskUpserts = taskMerge.pendingUpserts
            syncQueue.syncedTaskIDs = taskMerge.syncedIDs
            if taskMerge.items != self.tasks {
                self.tasks = taskMerge.items
                changed = true
            }

            let noteMerge = mergeItems(
                local: self.notes,
                remote: remoteNotes,
                pendingUpserts: syncQueue.pendingNoteUpserts,
                pendingDeletes: syncQueue.pendingNoteDeletes,
                previouslySyncedIDs: syncQueue.syncedNoteIDs,
                idOf: \.id,
                updatedAtOf: \.updatedAt
            )
            syncQueue.pendingNoteUpserts = noteMerge.pendingUpserts
            syncQueue.syncedNoteIDs = noteMerge.syncedIDs
            if noteMerge.items != self.notes {
                self.notes = noteMerge.items
                changed = true
            }

            let jobMerge = mergeItems(
                local: self.maintenanceJobs,
                remote: remoteJobs,
                pendingUpserts: syncQueue.pendingMaintenanceUpserts,
                pendingDeletes: syncQueue.pendingMaintenanceDeletes,
                previouslySyncedIDs: syncQueue.syncedMaintenanceIDs,
                idOf: \.id,
                updatedAtOf: \.updatedAt
            )
            syncQueue.pendingMaintenanceUpserts = jobMerge.pendingUpserts
            syncQueue.syncedMaintenanceIDs = jobMerge.syncedIDs
            if jobMerge.items != self.maintenanceJobs {
                self.maintenanceJobs = jobMerge.items
                changed = true
            }

            // Browser bookmarks sync
            if safariBrowser.syncBookmarksWithCloud && !syncQueue.pendingBookmarksSync {
                if !remoteBookmarks.isEmpty {
                    safariBrowser.applySyncedBookmarksFromCloud(remoteBookmarks)
                } else if safariBrowser.hasUserEditedBookmarks && !safariBrowser.bookmarks.isEmpty {
                    syncQueue.pendingBookmarksSync = true
                    _ = await flushPendingMutations()
                }
            }

            // If merge discovered unsynced local-only items, push them immediately
            if syncQueue.totalPendingCount > 0 {
                _ = await flushPendingMutations()
            } else {
                saveSyncQueue()
            }

            self.lastSyncedAt = Date()
            if changed {
                saveLocal()
            }
        } catch {
            self.syncError = error.localizedDescription
        }
    }

    private struct MergeResult<T> {
        let items: [T]
        let pendingUpserts: Set<String>
        let syncedIDs: Set<String>
    }

    private func mergeItems<T: Equatable>(
        local: [T],
        remote: [T],
        pendingUpserts: Set<String>,
        pendingDeletes: Set<String>,
        previouslySyncedIDs: Set<String>,
        idOf: KeyPath<T, String>,
        updatedAtOf: KeyPath<T, Date>
    ) -> MergeResult<T> {
        var result: [T] = []
        var nextPendingUpserts = pendingUpserts
        let localByID = Dictionary(local.map { ($0[keyPath: idOf], $0) }, uniquingKeysWith: { first, _ in first })
        let remoteByID = Dictionary(remote.map { ($0[keyPath: idOf], $0) }, uniquingKeysWith: { first, _ in first })

        // 1. Reconcile remote items (respecting local pending edits/deletes & newer local updatedAt)
        for remoteItem in remote {
            let itemID = remoteItem[keyPath: idOf]
            if pendingDeletes.contains(itemID) {
                continue
            }
            if let localItem = localByID[itemID] {
                if nextPendingUpserts.contains(itemID) {
                    result.append(localItem)
                } else if localItem[keyPath: updatedAtOf] > remoteItem[keyPath: updatedAtOf].addingTimeInterval(2.0) {
                    nextPendingUpserts.insert(itemID)
                    result.append(localItem)
                } else {
                    result.append(remoteItem)
                }
            } else {
                result.append(remoteItem)
            }
        }

        // 2. Preserve locally created items that have not yet been synced (never wiped by pull!)
        for localItem in local {
            let itemID = localItem[keyPath: idOf]
            if pendingDeletes.contains(itemID) || remoteByID[itemID] != nil {
                continue
            }
            if nextPendingUpserts.contains(itemID) || !previouslySyncedIDs.contains(itemID) {
                nextPendingUpserts.insert(itemID)
                result.append(localItem)
            }
            // Otherwise: it WAS previously synced and is now gone from remote -> deleted on another device.
        }

        let nextSyncedIDs = Set(remote.map { $0[keyPath: idOf] })
        return MergeResult(
            items: result,
            pendingUpserts: nextPendingUpserts,
            syncedIDs: nextSyncedIDs
        )
    }

    private func handleBrowserBookmarksChanged() {
        guard safariBrowser.syncBookmarksWithCloud else { return }
        syncQueue.pendingBookmarksSync = true
        saveSyncQueue()
        guard firebaseSync.isSignedIn else { return }
        bookmarkSyncDebounceTask?.cancel()
        bookmarkSyncDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 750_000_000)
            guard let self, !Task.isCancelled else { return }
            do {
                let desired = self.safariBrowser.flattenedBookmarksForCloud()
                try await self.firebaseSync.syncBrowserBookmarks(desired: desired)
                self.syncQueue.pendingBookmarksSync = false
                self.saveSyncQueue()
            } catch {
                // Remains queued in syncQueue for automatic retry
            }
        }
    }

    // MARK: - Settings

    func updateSettings(_ updated: WorkspaceSettings) {
        settings = updated
        saveLocal()
        syncQueue.pendingSettingsUpsert = true
        syncQueue.pendingSettingsUpdatedAt = Date()
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.saveSettings(updated)
                    syncQueue.pendingSettingsUpsert = false
                    syncQueue.pendingSettingsUpdatedAt = nil
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    // MARK: - Tasks

    func addTask(title: String, details: String, priority: TaskPriority, dueDate: String) {
        let trimmed = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !trimmed.isEmpty else { return }
        let now = Date()
        let item = TaskItem(
            id: "task_\(UUID().uuidString)",
            title: trimmed,
            details: String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000)),
            priority: priority,
            status: .pending,
            dueDate: String(dueDate.prefix(32)),
            createdAt: now,
            updatedAt: now
        )
        tasks.insert(item, at: 0)
        saveLocal()
        syncQueue.pendingTaskDeletes.remove(item.id)
        syncQueue.pendingTaskUpserts.insert(item.id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertTask(item)
                    syncQueue.pendingTaskUpserts.remove(item.id)
                    syncQueue.syncedTaskIDs.insert(item.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func updateTaskStatus(_ id: String, status: TaskStatus) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[idx].status = status
        tasks[idx].updatedAt = Date()
        let snapshot = tasks[idx]
        saveLocal()
        syncQueue.pendingTaskDeletes.remove(id)
        syncQueue.pendingTaskUpserts.insert(id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertTask(snapshot)
                    syncQueue.pendingTaskUpserts.remove(id)
                    syncQueue.syncedTaskIDs.insert(id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func toggleTaskCompletion(_ id: String) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        let next: TaskStatus = tasks[idx].status == .completed ? .pending : .completed
        updateTaskStatus(id, status: next)
    }

    func deleteTask(_ id: String) {
        tasks.removeAll { $0.id == id }
        saveLocal()
        let wasQueuedOnlyLocally = syncQueue.pendingTaskUpserts.remove(id) != nil && !syncQueue.syncedTaskIDs.contains(id)
        if !wasQueuedOnlyLocally {
            syncQueue.pendingTaskDeletes.insert(id)
        }
        saveSyncQueue()
        if firebaseSync.isSignedIn && !wasQueuedOnlyLocally {
            Task {
                do {
                    try await firebaseSync.deleteTask(id)
                    syncQueue.pendingTaskDeletes.remove(id)
                    syncQueue.syncedTaskIDs.remove(id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    // MARK: - Notes

    func createNote(title: String = "Nueva nota", content: String = "") -> NoteItem {
        let note = NoteItem(
            id: "note_\(UUID().uuidString)",
            title: String(title.prefix(200)),
            content: String(content.prefix(50000)),
            isPinned: false,
            updatedAt: Date()
        )
        notes.insert(note, at: 0)
        saveLocal()
        syncQueue.pendingNoteDeletes.remove(note.id)
        syncQueue.pendingNoteUpserts.insert(note.id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertNote(note)
                    syncQueue.pendingNoteUpserts.remove(note.id)
                    syncQueue.syncedNoteIDs.insert(note.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
        return note
    }

    func updateNote(_ updated: NoteItem) {
        guard let idx = notes.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        copy.title = String(copy.title.prefix(200))
        copy.content = String(copy.content.prefix(50000))
        copy.updatedAt = Date()
        notes[idx] = copy
        saveLocal()
        syncQueue.pendingNoteDeletes.remove(copy.id)
        syncQueue.pendingNoteUpserts.insert(copy.id)
        saveSyncQueue()

        if firebaseSync.isSignedIn {
            noteDebounceTask?.cancel()
            noteDebounceTask = Task {
                try? await Task.sleep(nanoseconds: 550_000_000)
                if !Task.isCancelled {
                    do {
                        try await firebaseSync.upsertNote(copy)
                        syncQueue.pendingNoteUpserts.remove(copy.id)
                        syncQueue.syncedNoteIDs.insert(copy.id)
                        saveSyncQueue()
                    } catch {
                        // Kept in queue for automatic retry
                    }
                }
            }
        }
    }

    func deleteNote(_ id: String) {
        notes.removeAll { $0.id == id }
        saveLocal()
        let wasQueuedOnlyLocally = syncQueue.pendingNoteUpserts.remove(id) != nil && !syncQueue.syncedNoteIDs.contains(id)
        if !wasQueuedOnlyLocally {
            syncQueue.pendingNoteDeletes.insert(id)
        }
        saveSyncQueue()
        if firebaseSync.isSignedIn && !wasQueuedOnlyLocally {
            Task {
                do {
                    try await firebaseSync.deleteNote(id)
                    syncQueue.pendingNoteDeletes.remove(id)
                    syncQueue.syncedNoteIDs.remove(id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    // MARK: - Maintenance

    func addMaintenanceJob(
        title: String,
        assetName: String,
        type: MaintenanceType,
        assignee: String,
        scheduledDate: String,
        notes: String
    ) {
        let trimmed = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !trimmed.isEmpty else { return }
        let job = MaintenanceJob(
            id: "job_\(UUID().uuidString)",
            title: trimmed,
            assetName: String((assetName.isEmpty ? "Sin especificar" : assetName).prefix(160)),
            type: type,
            status: .scheduled,
            assignee: String((assignee.isEmpty ? "Sin asignar" : assignee).prefix(120)),
            scheduledDate: String(scheduledDate.prefix(32)),
            notes: String(notes.prefix(2000)),
            updatedAt: Date()
        )
        maintenanceJobs.append(job)
        saveLocal()
        syncQueue.pendingMaintenanceDeletes.remove(job.id)
        syncQueue.pendingMaintenanceUpserts.insert(job.id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertMaintenanceJob(job)
                    syncQueue.pendingMaintenanceUpserts.remove(job.id)
                    syncQueue.syncedMaintenanceIDs.insert(job.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func updateMaintenanceStatus(_ id: String, status: MaintenanceStatus) {
        guard let idx = maintenanceJobs.firstIndex(where: { $0.id == id }) else { return }
        maintenanceJobs[idx].status = status
        maintenanceJobs[idx].updatedAt = Date()
        let snapshot = maintenanceJobs[idx]
        saveLocal()
        syncQueue.pendingMaintenanceDeletes.remove(id)
        syncQueue.pendingMaintenanceUpserts.insert(id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertMaintenanceJob(snapshot)
                    syncQueue.pendingMaintenanceUpserts.remove(id)
                    syncQueue.syncedMaintenanceIDs.insert(id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func deleteMaintenanceJob(_ id: String) {
        maintenanceJobs.removeAll { $0.id == id }
        saveLocal()
        let wasQueuedOnlyLocally = syncQueue.pendingMaintenanceUpserts.remove(id) != nil && !syncQueue.syncedMaintenanceIDs.contains(id)
        if !wasQueuedOnlyLocally {
            syncQueue.pendingMaintenanceDeletes.insert(id)
        }
        saveSyncQueue()
        if firebaseSync.isSignedIn && !wasQueuedOnlyLocally {
            Task {
                do {
                    try await firebaseSync.deleteMaintenanceJob(id)
                    syncQueue.pendingMaintenanceDeletes.remove(id)
                    syncQueue.syncedMaintenanceIDs.remove(id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    private func loadSyncQueue() {
        guard let data = try? Data(contentsOf: syncQueueURL),
              let decoded = try? JSONDecoder().decode(SyncQueueState.self, from: data) else {
            syncQueue = SyncQueueState()
            pendingSyncCount = 0
            return
        }
        syncQueue = decoded
        pendingSyncCount = syncQueue.totalPendingCount
    }

    private func saveSyncQueue() {
        pendingSyncCount = syncQueue.totalPendingCount
        if let data = try? JSONEncoder().encode(syncQueue) {
            try? data.write(to: syncQueueURL, options: .atomic)
        }
    }

    // MARK: - Local JSON Cache

    private func saveLocal() {
        let snapshot = WorkspaceSnapshot(
            settings: settings,
            tasks: tasks,
            notes: notes,
            maintenanceJobs: maintenanceJobs
        )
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
            seedInitialData()
            return
        }
        do {
            let data = try Data(contentsOf: saveURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(WorkspaceSnapshot.self, from: data)
            self.settings = snapshot.settings
            self.tasks = snapshot.tasks
            self.notes = snapshot.notes
            self.maintenanceJobs = snapshot.maintenanceJobs
        } catch {
            seedInitialData()
        }
    }

    private func seedInitialData() {
        self.tasks = [
            TaskItem(
                id: "task_\(UUID().uuidString)",
                title: "Revisar órdenes pendientes en Odoo",
                details: "Validar aprobaciones de la semana.",
                priority: .high,
                status: .inProgress,
                dueDate: "2026-11-27",
                createdAt: Date()
            )
        ]
        self.notes = [
            NoteItem(
                id: "note_\(UUID().uuidString)",
                title: "Cuentas activas",
                content: "WhatsApp 1, WhatsApp 2 y WhatsApp 3 mantienen sesiones independientes.",
                isPinned: true,
                updatedAt: Date()
            )
        ]
        self.maintenanceJobs = [
            MaintenanceJob(
                id: "job_\(UUID().uuidString)",
                title: "Inspección de unidad climatizadora principal",
                assetName: "HVAC-01",
                type: .preventive,
                status: .scheduled,
                assignee: "Equipo Técnico",
                scheduledDate: "2026-11-29",
                notes: "Limpieza de filtros y verificación de presión."
            )
        ]
        saveLocal()
    }
}

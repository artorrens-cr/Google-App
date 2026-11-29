import Foundation
import SwiftUI
import AppKit

private struct SyncQueueState: Codable {
    var pendingSettingsUpsert: Bool = false
    var pendingSettingsUpdatedAt: Date? = nil

    init() {}

    enum CodingKeys: String, CodingKey {
        case pendingSettingsUpsert, pendingSettingsUpdatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pendingSettingsUpsert = try c.decodeIfPresent(Bool.self, forKey: .pendingSettingsUpsert) ?? false
        pendingSettingsUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .pendingSettingsUpdatedAt)
    }

    var totalPendingCount: Int {
        pendingSettingsUpsert ? 1 : 0
    }
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var selectedTab: SidebarTab = .whatsapp1
    @Published var secondaryTab: SidebarTab = .whatsapp2
    @Published var isSecondMonitorOpen = false
    @Published var webHostRefreshNonce: Int = 0
    @Published var unreadCounts: [SidebarTab: Int] = [:]
    @Published var downloadHistory: [DownloadHistoryItem] = []

    @Published var preloadPrefs: WebPreloadPreferences = .defaults

    private let preloadPrefsDefaultsKey = "organiza_web_preload_prefs_v1"

    @Published var isSyncing = false
    @Published var syncError: String? = nil
    @Published var lastSyncedAt: Date? = nil
    @Published private(set) var pendingSyncCount: Int = 0

    let firebaseSync = FirebaseSyncService()
    let notificationManager = NotificationManager()

    // Deterministic UUIDs per WhatsApp slot so WKWebsiteDataStore persists sessions independently across launches
    let webSessionUUIDs: [SidebarTab: UUID] = [
        .whatsapp1: UUID(uuidString: "A0000001-0000-0000-0000-000000000003")!,
        .whatsapp2: UUID(uuidString: "A0000001-0000-0000-0000-000000000004")!,
        .whatsapp3: UUID(uuidString: "A0000001-0000-0000-0000-000000000005")!
    ]

    private(set) var webControllers: [SidebarTab: IsolatedWebController] = [:]

    private let saveURL: URL
    private let syncQueueURL: URL
    private let downloadsHistoryURL: URL
    private var syncQueue = SyncQueueState()
    private var syncTimer: Timer?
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
        self.downloadsHistoryURL = folder.appendingPathComponent("download_history.json")

        loadLocal()
        loadSyncQueue()
        loadDownloadHistory()
        loadPreloadPreferences()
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

    var totalUnreadCount: Int {
        unreadCounts.values.reduce(0, +)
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
                let prefix = self.label(for: sourceTab)
                let finalTitle = title.isEmpty ? prefix : "\(prefix) · \(title)"
                self.notificationManager.sendNativeNotification(
                    tab: sourceTab,
                    colorKey: self.accountColor(for: sourceTab),
                    title: finalTitle,
                    body: body
                )
            }
            controller.onOpenExternalURL = { url in
                NSWorkspace.shared.open(url)
            }
            controller.onDownloadRecorded = { [weak self] sourceTab, fileURL in
                guard let self else { return }
                self.recordDownload(tab: sourceTab, fileURL: fileURL)
                self.notificationManager.sendNativeNotification(
                    tab: sourceTab,
                    colorKey: self.accountColor(for: sourceTab),
                    subtitle: self.label(for: sourceTab),
                    title: "Descarga completada",
                    body: fileURL.lastPathComponent
                )
            }
            webControllers[tab] = controller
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
            if !self.isPrimaryOpen && self.isSecondaryOpen {
                self.selectSecondaryTab(tab)
            } else {
                self.selectMainTab(tab)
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

    // MARK: - Menu Bar Activation & Window Focus

    func activateOrOpenMainWindow(openWindow: OpenWindowAction) {
        NSApp.activate(ignoringOtherApps: true)
        if let window = primaryWindow ?? secondaryWindow {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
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

    private func fallbackOtherTab(avoiding tab: SidebarTab) -> SidebarTab {
        switch tab {
        case .whatsapp1: return .whatsapp2
        case .whatsapp2: return .whatsapp3
        case .whatsapp3: return .whatsapp1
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

        if otherRole == .secondary {
            if secondaryTab == selectedTab {
                secondaryTab = fallbackOtherTab(avoiding: selectedTab)
            }
        } else {
            if selectedTab == secondaryTab {
                selectedTab = fallbackOtherTab(avoiding: secondaryTab)
            }
        }

        pendingPositionRole = otherRole
        pendingSourceWindow = sourceWindow
        openWindow(id: otherRole == .primary ? "main" : "secondary")
    }

    func selectMainTab(_ tab: SidebarTab) {
        if isSecondMonitorOpen && secondaryTab == tab {
            let previous = selectedTab
            selectedTab = tab
            secondaryTab = (previous != tab) ? previous : fallbackOtherTab(avoiding: tab)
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
        if isSecondMonitorOpen && selectedTab == tab {
            let previous = secondaryTab
            secondaryTab = tab
            selectedTab = (previous != tab) ? previous : fallbackOtherTab(avoiding: tab)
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
        webControllers[tab]?.ensureLoaded()
    }

    // MARK: - RAM Saving & Preload Configuration

    var activeMemoryWebCount: Int {
        webControllers.values.filter(\.isLoadedInMemory).count
    }

    func isTabLoadedInMemory(_ tab: SidebarTab) -> Bool {
        webControllers[tab]?.isLoadedInMemory ?? false
    }

    func isTabCurrentlyVisible(_ tab: SidebarTab) -> Bool {
        if selectedTab == tab { return true }
        if isSecondMonitorOpen && secondaryTab == tab { return true }
        return false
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

            let remote = try await firebaseSync.fetchAll()
            var changed = false

            if !syncQueue.pendingSettingsUpsert, let remoteSettings = remote.settings, self.settings != remoteSettings {
                self.settings = remoteSettings
                changed = true
            }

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
        let snapshot = WorkspaceSnapshot(settings: settings)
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
            saveLocal()
            return
        }
        do {
            let data = try Data(contentsOf: saveURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(WorkspaceSnapshot.self, from: data)
            self.settings = snapshot.settings
        } catch {
            self.settings = .defaults
            saveLocal()
        }
    }
}

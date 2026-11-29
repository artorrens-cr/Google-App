import Foundation
import SwiftUI
import AppKit

private struct SyncQueueState: Codable {
    var pendingSettingsUpsert: Bool = false
    var pendingSettingsUpdatedAt: Date? = nil
    var pendingTaskUpserts: Set<String> = []
    var pendingTaskDeletes: Set<String> = []
    var pendingFolderUpserts: Set<String> = []
    var pendingFolderDeletes: Set<String> = []
    var pendingNoteUpserts: Set<String> = []
    var pendingNoteDeletes: Set<String> = []
    var pendingMaintenanceUpserts: Set<String> = []
    var pendingMaintenanceDeletes: Set<String> = []
    var syncedTaskIDs: Set<String> = []
    var syncedFolderIDs: Set<String> = []
    var syncedNoteIDs: Set<String> = []
    var syncedMaintenanceIDs: Set<String> = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case pendingSettingsUpsert, pendingSettingsUpdatedAt
        case pendingTaskUpserts, pendingTaskDeletes
        case pendingFolderUpserts, pendingFolderDeletes
        case pendingNoteUpserts, pendingNoteDeletes
        case pendingMaintenanceUpserts, pendingMaintenanceDeletes
        case syncedTaskIDs, syncedFolderIDs, syncedNoteIDs, syncedMaintenanceIDs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pendingSettingsUpsert = try c.decodeIfPresent(Bool.self, forKey: .pendingSettingsUpsert) ?? false
        pendingSettingsUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .pendingSettingsUpdatedAt)
        pendingTaskUpserts = try c.decodeIfPresent(Set<String>.self, forKey: .pendingTaskUpserts) ?? []
        pendingTaskDeletes = try c.decodeIfPresent(Set<String>.self, forKey: .pendingTaskDeletes) ?? []
        pendingFolderUpserts = try c.decodeIfPresent(Set<String>.self, forKey: .pendingFolderUpserts) ?? []
        pendingFolderDeletes = try c.decodeIfPresent(Set<String>.self, forKey: .pendingFolderDeletes) ?? []
        pendingNoteUpserts = try c.decodeIfPresent(Set<String>.self, forKey: .pendingNoteUpserts) ?? []
        pendingNoteDeletes = try c.decodeIfPresent(Set<String>.self, forKey: .pendingNoteDeletes) ?? []
        pendingMaintenanceUpserts = try c.decodeIfPresent(Set<String>.self, forKey: .pendingMaintenanceUpserts) ?? []
        pendingMaintenanceDeletes = try c.decodeIfPresent(Set<String>.self, forKey: .pendingMaintenanceDeletes) ?? []
        syncedTaskIDs = try c.decodeIfPresent(Set<String>.self, forKey: .syncedTaskIDs) ?? []
        syncedFolderIDs = try c.decodeIfPresent(Set<String>.self, forKey: .syncedFolderIDs) ?? []
        syncedNoteIDs = try c.decodeIfPresent(Set<String>.self, forKey: .syncedNoteIDs) ?? []
        syncedMaintenanceIDs = try c.decodeIfPresent(Set<String>.self, forKey: .syncedMaintenanceIDs) ?? []
    }

    var totalPendingCount: Int {
        (pendingSettingsUpsert ? 1 : 0)
            + pendingTaskUpserts.count
            + pendingTaskDeletes.count
            + pendingFolderUpserts.count
            + pendingFolderDeletes.count
            + pendingNoteUpserts.count
            + pendingNoteDeletes.count
            + pendingMaintenanceUpserts.count
            + pendingMaintenanceDeletes.count
    }
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var selectedTab: SidebarTab = .tasks
    @Published var secondaryTab: SidebarTab = .whatsapp1
    @Published var isSecondMonitorOpen = false
    @Published var webHostRefreshNonce: Int = 0
    @Published var showYouTubeMusicBrowser = false
    @Published var youtubeMusicDropdownRole: WindowRole? = nil
    @Published var musicState = YouTubeMusicState()

    @Published var tasks: [TaskItem] = []
    @Published var noteFolders: [NoteFolder] = []
    @Published var notes: [NoteItem] = []
    @Published var unlockedNoteIDs: Set<String> = []
    @Published var maintenanceJobs: [MaintenanceJob] = []
    @Published var unreadCounts: [SidebarTab: Int] = [:]

    @Published var preloadPrefs: WebPreloadPreferences = .defaults

    private let preloadPrefsDefaultsKey = "organiza_web_preload_prefs_v1"

    @Published var isSyncing = false
    @Published var syncError: String? = nil
    @Published var lastSyncedAt: Date? = nil
    @Published private(set) var pendingSyncCount: Int = 0

    let firebaseSync = FirebaseSyncService()
    let notificationManager = NotificationManager()

    // Deterministic UUIDs per web slot so WKWebsiteDataStore persists sessions independently across launches
    let webSessionUUIDs: [SidebarTab: UUID] = [
        .whatsapp1: UUID(uuidString: "A0000001-0000-0000-0000-000000000003")!,
        .whatsapp2: UUID(uuidString: "A0000001-0000-0000-0000-000000000004")!,
        .whatsapp3: UUID(uuidString: "A0000001-0000-0000-0000-000000000005")!,
        .youtubeMusic: UUID(uuidString: "A0000001-0000-0000-0000-000000000006")!
    ]

    private(set) var webControllers: [SidebarTab: IsolatedWebController] = [:]

    private let saveURL: URL
    private let syncQueueURL: URL
    private var syncQueue = SyncQueueState()
    private var syncTimer: Timer?
    private var noteDebounceTasks: [String: Task<Void, Never>] = [:]
    private var localSaveDebounceTask: Task<Void, Never>?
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
        notes
            .filter { !$0.isTrashed }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                return lhs.updatedAt > rhs.updatedAt
            }
    }

    var trashedNotes: [NoteItem] {
        notes
            .filter { $0.isTrashed }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var sortedNoteFolders: [NoteFolder] {
        noteFolders.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    var allNoteTags: [String] {
        var counts: [String: Int] = [:]
        for note in notes where !note.isTrashed {
            for tag in NoteMarkdownHelper.mergedTags(for: note) {
                counts[tag, default: 0] += 1
            }
        }
        return counts.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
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
        case .whatsapp1, .whatsapp2, .whatsapp3: return "https://web.whatsapp.com"
        case .youtubeMusic: return "https://music.youtube.com"
        case .tasks, .notes, .maintenance: return ""
        }
    }

    func unreadCount(for tab: SidebarTab) -> Int {
        unreadCounts[tab] ?? 0
    }

    func controller(for tab: SidebarTab) -> IsolatedWebController? {
        webControllers[tab]
    }

    private func setupControllers() {
        let webTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3, .youtubeMusic]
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

        // Stagger configured background preload tabs gently so WebKit doesn't choke on simultaneous SPA launches
        let preferredOrder: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3, .youtubeMusic]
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
                secondaryTab = (selectedTab == .whatsapp1) ? .whatsapp2 : .whatsapp1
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
            secondaryTab = (previous != tab) ? previous : (tab == .whatsapp1 ? .whatsapp2 : .whatsapp1)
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

        for id in Array(syncQueue.pendingFolderDeletes) {
            do {
                try await firebaseSync.deleteNoteFolder(id)
                syncQueue.pendingFolderDeletes.remove(id)
                syncQueue.syncedFolderIDs.remove(id)
            } catch {
                hadFailure = true
            }
        }

        for id in Array(syncQueue.pendingFolderUpserts) {
            guard let folder = noteFolders.first(where: { $0.id == id }) else {
                syncQueue.pendingFolderUpserts.remove(id)
                continue
            }
            do {
                try await firebaseSync.upsertNoteFolder(folder)
                syncQueue.pendingFolderUpserts.remove(id)
                syncQueue.syncedFolderIDs.insert(id)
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

            let taskMerge = mergeItems(
                local: self.tasks,
                remote: remote.tasks,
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

            let folderMerge = mergeItems(
                local: self.noteFolders,
                remote: remote.noteFolders,
                pendingUpserts: syncQueue.pendingFolderUpserts,
                pendingDeletes: syncQueue.pendingFolderDeletes,
                previouslySyncedIDs: syncQueue.syncedFolderIDs,
                idOf: \.id,
                updatedAtOf: \.updatedAt
            )
            syncQueue.pendingFolderUpserts = folderMerge.pendingUpserts
            syncQueue.syncedFolderIDs = folderMerge.syncedIDs
            if folderMerge.items != self.noteFolders {
                self.noteFolders = folderMerge.items
                changed = true
            }

            let noteMerge = mergeItems(
                local: self.notes,
                remote: remote.notes,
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
                remote: remote.maintenanceJobs,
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

    // MARK: - Note Folders

    @discardableResult
    func createNoteFolder(
        name: String,
        parentId: String = "",
        color: NoteFolderColor = .blue,
        icon: String = "folder"
    ) -> NoteFolder? {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !trimmed.isEmpty else { return nil }
        let now = Date()
        let nextOrder = (noteFolders.map(\.sortOrder).max() ?? -1) + 1
        let folder = NoteFolder(
            id: "folder_\(UUID().uuidString)",
            name: trimmed,
            parentId: String(parentId.prefix(128)),
            color: color,
            icon: String(icon.prefix(40)),
            sortOrder: nextOrder,
            createdAt: now,
            updatedAt: now
        )
        noteFolders.append(folder)
        saveLocal()
        syncQueue.pendingFolderDeletes.remove(folder.id)
        syncQueue.pendingFolderUpserts.insert(folder.id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertNoteFolder(folder)
                    syncQueue.pendingFolderUpserts.remove(folder.id)
                    syncQueue.syncedFolderIDs.insert(folder.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue
                }
            }
        }
        return folder
    }

    func updateNoteFolder(_ updated: NoteFolder) {
        guard let idx = noteFolders.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        let clean = String(copy.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        copy.name = clean.isEmpty ? "Carpeta" : clean
        copy.updatedAt = Date()
        noteFolders[idx] = copy
        saveLocal()
        syncQueue.pendingFolderDeletes.remove(copy.id)
        syncQueue.pendingFolderUpserts.insert(copy.id)
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.upsertNoteFolder(copy)
                    syncQueue.pendingFolderUpserts.remove(copy.id)
                    syncQueue.syncedFolderIDs.insert(copy.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue
                }
            }
        }
    }

    func deleteNoteFolder(_ id: String) {
        let childFolderIDs = noteFolders.filter { $0.parentId == id }.map(\.id)
        for childId in childFolderIDs {
            if let idx = noteFolders.firstIndex(where: { $0.id == childId }) {
                noteFolders[idx].parentId = ""
                noteFolders[idx].updatedAt = Date()
                syncQueue.pendingFolderUpserts.insert(childId)
            }
        }
        for i in notes.indices where notes[i].folderId == id {
            notes[i].folderId = ""
            notes[i].updatedAt = Date()
            syncQueue.pendingNoteUpserts.insert(notes[i].id)
        }
        noteFolders.removeAll { $0.id == id }
        saveLocal()
        let wasQueuedOnlyLocally = syncQueue.pendingFolderUpserts.remove(id) != nil && !syncQueue.syncedFolderIDs.contains(id)
        if !wasQueuedOnlyLocally {
            syncQueue.pendingFolderDeletes.insert(id)
        }
        saveSyncQueue()
        if firebaseSync.isSignedIn {
            Task {
                if !wasQueuedOnlyLocally {
                    do {
                        try await firebaseSync.deleteNoteFolder(id)
                        syncQueue.pendingFolderDeletes.remove(id)
                        syncQueue.syncedFolderIDs.remove(id)
                        saveSyncQueue()
                    } catch {
                        // Kept in queue
                    }
                }
                _ = await flushPendingMutations()
            }
        }
    }

    // MARK: - Notes

    func createNote(
        title: String = "Nueva nota",
        content: String = "",
        folderId: String = "",
        tags: [String] = []
    ) -> NoteItem {
        let now = Date()
        let note = NoteItem(
            id: "note_\(UUID().uuidString)",
            title: String(title.prefix(200)),
            content: String(content.prefix(50000)),
            isPinned: false,
            folderId: String(folderId.prefix(128)),
            tags: Array(tags.prefix(20)),
            isTrashed: false,
            trashedAt: "",
            isLocked: false,
            createdAt: now,
            updatedAt: now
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

    func updateNote(_ updated: NoteItem, immediateRemote: Bool = false) {
        guard let idx = notes.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        copy.title = String(copy.title.prefix(200))
        copy.content = String(copy.content.prefix(50000))
        copy.folderId = String(copy.folderId.prefix(128))
        copy.tags = Array(copy.tags.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }.filter { !$0.isEmpty }.prefix(20))
        copy.updatedAt = Date()
        notes[idx] = copy
        if immediateRemote {
            saveLocal()
        } else {
            scheduleLocalSave()
        }
        syncQueue.pendingNoteDeletes.remove(copy.id)
        syncQueue.pendingNoteUpserts.insert(copy.id)
        saveSyncQueue()

        if firebaseSync.isSignedIn {
            noteDebounceTasks[copy.id]?.cancel()
            let noteId = copy.id
            let delayNs: UInt64 = immediateRemote ? 0 : 550_000_000
            noteDebounceTasks[noteId] = Task {
                if delayNs > 0 {
                    try? await Task.sleep(nanoseconds: delayNs)
                }
                guard !Task.isCancelled else { return }
                guard let latest = self.notes.first(where: { $0.id == noteId }) else { return }
                do {
                    try await firebaseSync.upsertNote(latest)
                    syncQueue.pendingNoteUpserts.remove(noteId)
                    syncQueue.syncedNoteIDs.insert(noteId)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func toggleNotePin(_ id: String) {
        guard var note = notes.first(where: { $0.id == id }) else { return }
        note.isPinned.toggle()
        updateNote(note, immediateRemote: true)
    }

    func moveNote(_ id: String, toFolderId folderId: String) {
        guard var note = notes.first(where: { $0.id == id }) else { return }
        note.folderId = folderId
        updateNote(note, immediateRemote: true)
    }

    func addTag(_ rawTag: String, toNoteId id: String) {
        let clean = String(rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .lowercased()
            .prefix(40))
        guard !clean.isEmpty, var note = notes.first(where: { $0.id == id }) else { return }
        if !note.tags.contains(where: { $0.lowercased() == clean }) {
            note.tags.append(clean)
            updateNote(note, immediateRemote: true)
        }
    }

    func removeTag(_ tag: String, fromNoteId id: String) {
        guard var note = notes.first(where: { $0.id == id }) else { return }
        note.tags.removeAll { $0.lowercased() == tag.lowercased() }
        updateNote(note, immediateRemote: true)
    }

    func moveNoteToTrash(_ id: String) {
        guard var note = notes.first(where: { $0.id == id }) else { return }
        note.isTrashed = true
        note.isPinned = false
        note.trashedAt = ISO8601DateFormatter().string(from: Date())
        unlockedNoteIDs.remove(id)
        updateNote(note, immediateRemote: true)
    }

    func restoreNoteFromTrash(_ id: String) {
        guard var note = notes.first(where: { $0.id == id }) else { return }
        note.isTrashed = false
        note.trashedAt = ""
        updateNote(note, immediateRemote: true)
    }

    func duplicateNote(_ id: String) -> NoteItem? {
        guard let src = notes.first(where: { $0.id == id }) else { return nil }
        let title = src.title.isEmpty ? "Copia de nota" : "\(src.title) (copia)"
        return createNote(
            title: title,
            content: src.content,
            folderId: src.folderId,
            tags: src.tags
        )
    }

    func toggleNoteLock(_ id: String) async -> Bool {
        guard var note = notes.first(where: { $0.id == id }) else { return false }
        if note.isLocked {
            let ok = await NoteBiometricAuth.unlock(reason: "Desbloquear y quitar protección de \"\(note.title.isEmpty ? "nota" : note.title)\"")
            guard ok else { return false }
            note.isLocked = false
            unlockedNoteIDs.remove(id)
            updateNote(note, immediateRemote: true)
            return true
        } else {
            note.isLocked = true
            unlockedNoteIDs.insert(id)
            updateNote(note, immediateRemote: true)
            return true
        }
    }

    func authenticateAndUnlockNote(_ id: String) async -> Bool {
        guard let note = notes.first(where: { $0.id == id }) else { return false }
        if !note.isLocked || unlockedNoteIDs.contains(id) {
            return true
        }
        let ok = await NoteBiometricAuth.unlock(reason: "Desbloquear \"\(note.title.isEmpty ? "Nota protegida" : note.title)\"")
        if ok {
            unlockedNoteIDs.insert(id)
        }
        return ok
    }

    func lockNoteSession(_ id: String) {
        unlockedNoteIDs.remove(id)
    }

    func deleteNote(_ id: String) {
        noteDebounceTasks[id]?.cancel()
        noteDebounceTasks.removeValue(forKey: id)
        unlockedNoteIDs.remove(id)
        notes.removeAll { $0.id == id }
        NoteAttachmentManager.deleteAllAttachments(for: id)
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

    func emptyNotesTrash() {
        let ids = trashedNotes.map(\.id)
        for id in ids {
            deleteNote(id)
        }
    }

    func createTaskFromNote(title: String, details: String, priority: TaskPriority = .medium) {
        addTask(title: title, details: details, priority: priority, dueDate: "")
    }

    func createMaintenanceFromNote(title: String, assetName: String, notes: String) {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        addMaintenanceJob(
            title: title,
            assetName: assetName,
            type: .preventive,
            assignee: "Sin asignar",
            scheduledDate: df.string(from: Date()),
            notes: notes
        )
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

    private func scheduleLocalSave() {
        localSaveDebounceTask?.cancel()
        localSaveDebounceTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            self.saveLocal()
        }
    }

    private func saveLocal() {
        localSaveDebounceTask?.cancel()
        let snapshot = WorkspaceSnapshot(
            settings: settings,
            tasks: tasks,
            noteFolders: noteFolders,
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
            self.noteFolders = snapshot.noteFolders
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
                title: "Revisar pendientes de la semana",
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

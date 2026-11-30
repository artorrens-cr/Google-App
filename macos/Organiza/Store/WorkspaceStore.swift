import Foundation
import SwiftUI
import AppKit

private struct SyncQueueState: Codable {
    var pendingSettingsUpsert: Bool = false
    var pendingSettingsUpdatedAt: Date? = nil
    var pendingQuickReplyUpserts: [String: Date] = [:]
    var pendingQuickReplyDeletes: [String: Date] = [:]

    init() {}

    enum CodingKeys: String, CodingKey {
        case pendingSettingsUpsert, pendingSettingsUpdatedAt
        case pendingQuickReplyUpserts, pendingQuickReplyDeletes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pendingSettingsUpsert = try c.decodeIfPresent(Bool.self, forKey: .pendingSettingsUpsert) ?? false
        pendingSettingsUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .pendingSettingsUpdatedAt)
        pendingQuickReplyUpserts = try c.decodeIfPresent([String: Date].self, forKey: .pendingQuickReplyUpserts) ?? [:]
        pendingQuickReplyDeletes = try c.decodeIfPresent([String: Date].self, forKey: .pendingQuickReplyDeletes) ?? [:]
    }

    var totalPendingCount: Int {
        (pendingSettingsUpsert ? 1 : 0) + pendingQuickReplyUpserts.count + pendingQuickReplyDeletes.count
    }
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var quickReplies: [QuickReplyTemplate] = QuickReplyTemplate.defaults
    @Published var selectedTab: SidebarTab = .whatsapp1
    @Published var unreadCounts: [SidebarTab: Int] = [:]
    @Published var downloadHistory: [DownloadHistoryItem] = []
    @Published var isPrivacyModeEnabled: Bool = false

    @Published var showingNewChatPopover: Bool = false
    @Published var showingQuickRepliesPopover: Bool = false

    @Published var preloadPrefs: WebPreloadPreferences = .defaults

    private let preloadPrefsDefaultsKey = "organiza_web_preload_prefs_v1"
    private let privacyModeDefaultsKey = "organiza_privacy_mode_v1"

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

    private weak var mainWindow: NSWindow?
    private var mainWindowCloseObserver: NSObjectProtocol?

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
        isPrivacyModeEnabled = UserDefaults.standard.bool(forKey: privacyModeDefaultsKey)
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

    func selectTab(_ tab: SidebarTab) {
        selectedTab = tab
        ensureTabLoaded(tab)
    }

    private func ensureTabLoaded(_ tab: SidebarTab) {
        webControllers[tab]?.ensureLoaded()
    }

    // MARK: - Unsaved Chat & Quick Replies

    func openNewChatModal() {
        showingQuickRepliesPopover = false
        showingNewChatPopover = true
    }

    func openQuickRepliesModal() {
        showingNewChatPopover = false
        showingQuickRepliesPopover = true
    }

    func openUnsavedChat(phone: String, initialText: String, tab: SidebarTab) {
        selectTab(tab)
        webControllers[tab]?.openChatWithPhone(phone, initialText: initialText)
        showingNewChatPopover = false
    }

    func insertQuickReply(_ reply: QuickReplyTemplate, completion: ((Bool) -> Void)? = nil) {
        guard let controller = webControllers[selectedTab] else {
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

        syncQueue.pendingQuickReplyDeletes.removeValue(forKey: cleaned.id)
        syncQueue.pendingQuickReplyUpserts[cleaned.id] = cleaned.updatedAt
        saveSyncQueue()

        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.saveQuickReply(cleaned)
                    syncQueue.pendingQuickReplyUpserts.removeValue(forKey: cleaned.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func deleteQuickReply(id: String) {
        quickReplies.removeAll { $0.id == id }
        saveLocal()

        syncQueue.pendingQuickReplyUpserts.removeValue(forKey: id)
        syncQueue.pendingQuickReplyDeletes[id] = Date()
        saveSyncQueue()

        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.deleteQuickReply(id: id)
                    syncQueue.pendingQuickReplyDeletes.removeValue(forKey: id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    // MARK: - RAM Saving & Preload Configuration

    var activeMemoryWebCount: Int {
        webControllers.values.filter(\.isLoadedInMemory).count
    }

    func isTabLoadedInMemory(_ tab: SidebarTab) -> Bool {
        webControllers[tab]?.isLoadedInMemory ?? false
    }

    func isTabCurrentlyVisible(_ tab: SidebarTab) -> Bool {
        selectedTab == tab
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

        for id in Array(syncQueue.pendingQuickReplyUpserts.keys) {
            if let reply = quickReplies.first(where: { $0.id == id }) {
                do {
                    try await firebaseSync.saveQuickReply(reply)
                    syncQueue.pendingQuickReplyUpserts.removeValue(forKey: id)
                } catch {
                    hadFailure = true
                }
            } else {
                syncQueue.pendingQuickReplyUpserts.removeValue(forKey: id)
            }
        }

        for id in Array(syncQueue.pendingQuickReplyDeletes.keys) {
            do {
                try await firebaseSync.deleteQuickReply(id: id)
                syncQueue.pendingQuickReplyDeletes.removeValue(forKey: id)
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

            let pendingUpsertIDs = Set(syncQueue.pendingQuickReplyUpserts.keys)
            let pendingDeleteIDs = Set(syncQueue.pendingQuickReplyDeletes.keys)
            var mergedReplies = remote.quickReplies.filter {
                !pendingDeleteIDs.contains($0.id) && !pendingUpsertIDs.contains($0.id)
            }
            for pendingId in pendingUpsertIDs {
                if let localReply = quickReplies.first(where: { $0.id == pendingId }) {
                    mergedReplies.append(localReply)
                }
            }
            mergedReplies.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            if mergedReplies != self.quickReplies {
                self.quickReplies = mergedReplies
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
                applyAccountStatesToControllers()
            }
        } catch {
            self.syncError = error.localizedDescription
        }
    }

    // MARK: - Settings

    func updateSettings(_ updated: WorkspaceSettings) {
        settings = updated
        saveLocal()
        applyAccountStatesToControllers()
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

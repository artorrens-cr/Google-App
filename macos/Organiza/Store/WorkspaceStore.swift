import Foundation
import SwiftUI
import AppKit

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var selectedTab: SidebarTab = .tasks
    @Published var secondaryTab: SidebarTab? = nil
    @Published var isSecondMonitorOpen = false
    @Published var showYouTubeMusicBrowser = false
    @Published var musicState = YouTubeMusicState()

    @Published var tasks: [TaskItem] = []
    @Published var notes: [NoteItem] = []
    @Published var maintenanceJobs: [MaintenanceJob] = []
    @Published var unreadCounts: [SidebarTab: Int] = [:]

    @Published var isSyncing = false
    @Published var syncError: String? = nil
    @Published var lastSyncedAt: Date? = nil

    let firebaseSync = FirebaseSyncService()
    let notificationManager = NotificationManager()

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

    private let saveURL: URL
    private var syncTimer: Timer?
    private var noteDebounceTask: Task<Void, Never>?
    private var activeObserver: NSObjectProtocol?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("Organiza", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.saveURL = folder.appendingPathComponent("workspace_v3.json")

        loadLocal()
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
            webControllers[tab] = controller
        }
    }

    private func setupNotifications() {
        notificationManager.requestAuthorization()
        notificationManager.onSelectTab = { [weak self] tab in
            self?.selectMainTab(tab)
        }
    }

    // MARK: - Dual Monitor Support

    func selectMainTab(_ tab: SidebarTab) {
        if isSecondMonitorOpen && tab.isWebTab && secondaryTab == tab {
            let previous = selectedTab
            selectedTab = tab
            secondaryTab = (previous != tab) ? previous : (tab == .teams ? .whatsapp1 : .teams)
        } else {
            selectedTab = tab
        }
    }

    func selectSecondaryTab(_ tab: SidebarTab) {
        if tab.isWebTab && selectedTab == tab {
            let previous = secondaryTab ?? .tasks
            secondaryTab = tab
            selectedTab = (previous != tab) ? previous : .tasks
        } else {
            secondaryTab = tab
        }
    }

    func openOrFocusSecondMonitor() {
        if secondaryTab == nil || (secondaryTab?.isWebTab == true && secondaryTab == selectedTab) {
            secondaryTab = (selectedTab == .teams) ? .whatsapp1 : .teams
        }
        isSecondMonitorOpen = true
    }

    func positionSecondaryWindow(_ window: NSWindow) {
        let screens = NSScreen.screens
        if screens.count > 1 {
            let secondFrame = screens[1].visibleFrame
            window.setFrame(secondFrame, display: true, animate: true)
        } else if let mainFrame = screens.first?.visibleFrame {
            let halfWidth = max(620, mainFrame.width * 0.48)
            let frame = NSRect(
                x: mainFrame.maxX - halfWidth,
                y: mainFrame.minY,
                width: halfWidth,
                height: mainFrame.height
            )
            window.setFrame(frame, display: true, animate: true)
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
        syncError = nil
        lastSyncedAt = nil
    }

    func syncFromCloud() async {
        guard firebaseSync.isSignedIn else { return }
        if isSyncing { return }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }

        do {
            try await firebaseSync.ensureUserBootstrap(settings: settings)
            let (remoteSettings, remoteTasks, remoteNotes, remoteJobs) = try await firebaseSync.fetchAll()
            if let remoteSettings {
                self.settings = remoteSettings
            }
            self.tasks = remoteTasks
            self.notes = remoteNotes
            self.maintenanceJobs = remoteJobs
            self.lastSyncedAt = Date()
            saveLocal()
        } catch {
            self.syncError = error.localizedDescription
        }
    }

    // MARK: - Settings

    func updateSettings(_ updated: WorkspaceSettings) {
        settings = updated
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.saveSettings(updated)
            }
        }
    }

    // MARK: - Tasks

    func addTask(title: String, details: String, priority: TaskPriority, dueDate: String) {
        let trimmed = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        guard !trimmed.isEmpty else { return }
        let item = TaskItem(
            id: "task_\(UUID().uuidString)",
            title: trimmed,
            details: String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000)),
            priority: priority,
            status: .pending,
            dueDate: String(dueDate.prefix(32)),
            createdAt: Date()
        )
        tasks.insert(item, at: 0)
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.createTask(item)
            }
        }
    }

    func updateTaskStatus(_ id: String, status: TaskStatus) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[idx].status = status
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.updateTaskStatus(id, status: status)
            }
        }
    }

    func toggleTaskCompletion(_ id: String) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        let next: TaskStatus = tasks[idx].status == .completed ? .pending : .completed
        tasks[idx].status = next
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.updateTaskStatus(id, status: next)
            }
        }
    }

    func deleteTask(_ id: String) {
        tasks.removeAll { $0.id == id }
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.deleteTask(id)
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
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.createNote(note)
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

        if firebaseSync.isSignedIn {
            noteDebounceTask?.cancel()
            noteDebounceTask = Task {
                try? await Task.sleep(nanoseconds: 550_000_000)
                if !Task.isCancelled {
                    try? await firebaseSync.updateNote(copy)
                }
            }
        }
    }

    func deleteNote(_ id: String) {
        notes.removeAll { $0.id == id }
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.deleteNote(id)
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
            notes: String(notes.prefix(2000))
        )
        maintenanceJobs.append(job)
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.createMaintenanceJob(job)
            }
        }
    }

    func updateMaintenanceStatus(_ id: String, status: MaintenanceStatus) {
        guard let idx = maintenanceJobs.firstIndex(where: { $0.id == id }) else { return }
        maintenanceJobs[idx].status = status
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.updateMaintenanceStatus(id, status: status)
            }
        }
    }

    func deleteMaintenanceJob(_ id: String) {
        maintenanceJobs.removeAll { $0.id == id }
        saveLocal()
        if firebaseSync.isSignedIn {
            Task {
                try? await firebaseSync.deleteMaintenanceJob(id)
            }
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

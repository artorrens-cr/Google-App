import Foundation
import SwiftUI
import AppKit

private struct SyncQueueState: Codable {
    var pendingSettingsUpsert: Bool = false
    var pendingSettingsUpdatedAt: Date? = nil
    var pendingQuickReplyUpserts: [String: Date] = [:]
    var pendingQuickReplyDeletes: [String: Date] = [:]
    var pendingNoteUpserts: [String: Date] = [:]
    var pendingNoteDeletes: [String: Date] = [:]

    init() {}

    enum CodingKeys: String, CodingKey {
        case pendingSettingsUpsert, pendingSettingsUpdatedAt
        case pendingQuickReplyUpserts, pendingQuickReplyDeletes
        case pendingNoteUpserts, pendingNoteDeletes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pendingSettingsUpsert = try c.decodeIfPresent(Bool.self, forKey: .pendingSettingsUpsert) ?? false
        pendingSettingsUpdatedAt = try c.decodeIfPresent(Date.self, forKey: .pendingSettingsUpdatedAt)
        pendingQuickReplyUpserts = try c.decodeIfPresent([String: Date].self, forKey: .pendingQuickReplyUpserts) ?? [:]
        pendingQuickReplyDeletes = try c.decodeIfPresent([String: Date].self, forKey: .pendingQuickReplyDeletes) ?? [:]
        pendingNoteUpserts = try c.decodeIfPresent([String: Date].self, forKey: .pendingNoteUpserts) ?? [:]
        pendingNoteDeletes = try c.decodeIfPresent([String: Date].self, forKey: .pendingNoteDeletes) ?? [:]
    }

    var totalPendingCount: Int {
        (pendingSettingsUpsert ? 1 : 0)
            + pendingQuickReplyUpserts.count
            + pendingQuickReplyDeletes.count
            + pendingNoteUpserts.count
            + pendingNoteDeletes.count
    }
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var settings: WorkspaceSettings = .defaults
    @Published var quickReplies: [QuickReplyTemplate] = QuickReplyTemplate.defaults
    @Published var notes: [WorkspaceNote] = []
    @Published var selectedTab: SidebarTab = .whatsapp1
    @Published var unreadCounts: [SidebarTab: Int] = [:]
    @Published var downloadHistory: [DownloadHistoryItem] = []
    @Published var isPrivacyModeEnabled: Bool = false

    @Published var showingGlobalSearchPopover: Bool = false
    @Published var showingVoiceTranscribePopover: Bool = false
    @Published var showingNewChatPopover: Bool = false
    @Published var showingQuickRepliesPopover: Bool = false
    @Published var showingNotesPopover: Bool = false
    @Published var activeChatTitleForSelectedTab: String = ""

    @Published var cachedChatsByTab: [SidebarTab: [GlobalChatSearchHit]] = [:]
    @Published var isRefreshingGlobalChats: Bool = false

    @Published var autoTranscribeOnPlay: Bool = false
    @Published var isTranscribingVoice: Bool = false
    @Published var voiceTranscribeError: String? = nil
    @Published var voiceTranscripts: [VoiceTranscriptEntry] = []

    @Published var preloadPrefs: WebPreloadPreferences = .defaults

    private let preloadPrefsDefaultsKey = "organiza_web_preload_prefs_v1"
    private let privacyModeDefaultsKey = "organiza_privacy_mode_v1"
    private let autoTranscribeDefaultsKey = "organiza_auto_transcribe_v1"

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
        autoTranscribeOnPlay = UserDefaults.standard.bool(forKey: autoTranscribeDefaultsKey)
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

    var pendingNotesCount: Int {
        notes.filter { !$0.isDone }.count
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

    func setAutoTranscribeOnPlay(_ enabled: Bool) {
        autoTranscribeOnPlay = enabled
        UserDefaults.standard.set(enabled, forKey: autoTranscribeDefaultsKey)
        for controller in webControllers.values {
            controller.setAutoTranscribe(enabled)
        }
    }

    private func applyAccountStatesToControllers() {
        for (tab, controller) in webControllers {
            controller.setDnd(isDnd(for: tab))
            controller.setPrivacyMode(isPrivacyModeEnabled)
            controller.setAutoTranscribe(autoTranscribeOnPlay)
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
            controller.onVoiceAudioCaptured = { [weak self] sourceTab, data, mimeType, chatTitle, isAuto in
                guard let self else { return }
                Task { @MainActor in
                    await self.transcribeAudioData(
                        data,
                        mimeType: mimeType,
                        tab: sourceTab,
                        contactName: chatTitle,
                        autoTriggered: isAuto
                    )
                }
            }
            controller.setDnd(isDnd(for: tab))
            controller.setPrivacyMode(isPrivacyModeEnabled)
            controller.setAutoTranscribe(autoTranscribeOnPlay)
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

    // MARK: - Popovers, Global Search & Voice Transcription

    private func closeUtilityPopovers(except keep: String? = nil) {
        if keep != "search" { showingGlobalSearchPopover = false }
        if keep != "voice" { showingVoiceTranscribePopover = false }
        if keep != "newChat" { showingNewChatPopover = false }
        if keep != "quickReplies" { showingQuickRepliesPopover = false }
        if keep != "notes" { showingNotesPopover = false }
    }

    func openGlobalSearchModal() {
        closeUtilityPopovers(except: "search")
        showingGlobalSearchPopover = true
        refreshGlobalSearchChats()
    }

    func openVoiceTranscribeModal() {
        closeUtilityPopovers(except: "voice")
        refreshActiveChatTitle()
        showingVoiceTranscribePopover = true
    }

    func openNewChatModal() {
        closeUtilityPopovers(except: "newChat")
        showingNewChatPopover = true
    }

    func openQuickRepliesModal() {
        closeUtilityPopovers(except: "quickReplies")
        showingQuickRepliesPopover = true
    }

    func openNotesModal() {
        closeUtilityPopovers(except: "notes")
        refreshActiveChatTitle()
        showingNotesPopover = true
    }

    func refreshActiveChatTitle() {
        let currentTab = selectedTab
        webControllers[currentTab]?.fetchActiveChatTitle { [weak self] title in
            guard let self, self.selectedTab == currentTab else { return }
            self.activeChatTitleForSelectedTab = title
        }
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

    private var transcribeEndpointURL: URL? {
        if let bridge = URL(string: firebaseSync.authBridgeURL),
           let scheme = bridge.scheme,
           let host = bridge.host {
            var comps = URLComponents()
            comps.scheme = scheme
            comps.host = host
            comps.port = bridge.port
            comps.path = "/api/transcribe"
            if let url = comps.url {
                return url
            }
        }
        return URL(string: "https://ais-pre-cm7kbllugsst365inbmzvj-334700713672.us-east1.run.app/api/transcribe")
    }

    func transcribeLatestVoiceNote() {
        voiceTranscribeError = nil
        guard let controller = webControllers[selectedTab] else {
            voiceTranscribeError = "Activa una cuenta de WhatsApp primero."
            return
        }
        controller.captureLastPlayedVoiceNote { [weak self] captured in
            guard let self else { return }
            if !captured {
                self.voiceTranscribeError = "Reproduce una nota de voz o usa el botón Transcribir junto al audio."
            }
        }
    }

    func transcribeAudioData(
        _ data: Data,
        mimeType: String,
        tab: SidebarTab,
        contactName: String,
        autoTriggered: Bool
    ) async {
        guard !data.isEmpty else { return }
        guard let endpoint = transcribeEndpointURL else {
            voiceTranscribeError = "URL de transcripción inválida."
            return
        }

        if !autoTriggered {
            openVoiceTranscribeModal()
        }

        isTranscribingVoice = true
        voiceTranscribeError = nil
        defer { isTranscribingVoice = false }

        do {
            var req = URLRequest(url: endpoint)
            req.httpMethod = "POST"
            req.timeoutInterval = 45
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: [
                "audioBase64": data.base64EncodedString(),
                "mimeType": mimeType.isEmpty ? "audio/ogg" : mimeType,
                "contactName": contactName
            ])

            let (respData, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw NSError(domain: "OrganizaTranscribe", code: -1, userInfo: [NSLocalizedDescriptionKey: "Respuesta inválida del servidor."])
            }
            let json = (try? JSONSerialization.jsonObject(with: respData) as? [String: Any]) ?? [:]
            guard (200...299).contains(http.statusCode),
                  let transcript = (json["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !transcript.isEmpty else {
                let fallbackMsg = http.statusCode == 404
                    ? "Falta republicar/desplegar la app Web en Google AI Studio para activar /api/transcribe (404)."
                    : "No se pudo transcribir el audio (\(http.statusCode))."
                let errMsg = (json["error"] as? String) ?? fallbackMsg
                throw NSError(domain: "OrganizaTranscribe", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: errMsg])
            }

            let entry = VoiceTranscriptEntry(
                tab: tab,
                contactName: contactName.trimmingCharacters(in: .whitespacesAndNewlines),
                text: transcript,
                mimeType: mimeType
            )
            voiceTranscripts.insert(entry, at: 0)
            if voiceTranscripts.count > 25 {
                voiceTranscripts = Array(voiceTranscripts.prefix(25))
            }

            if autoTriggered && !showingVoiceTranscribePopover {
                let header = entry.contactName.isEmpty
                    ? "Nota de voz · \(label(for: tab))"
                    : "Nota de voz · \(entry.contactName)"
                notificationManager.sendNativeNotification(
                    tab: tab,
                    colorKey: accountColor(for: tab),
                    subtitle: "",
                    contactTitle: entry.contactName,
                    title: header,
                    body: transcript,
                    allowsActions: false
                )
            }
            if !showingVoiceTranscribePopover {
                openVoiceTranscribeModal()
            }
        } catch {
            voiceTranscribeError = error.localizedDescription
            if !showingVoiceTranscribePopover {
                openVoiceTranscribeModal()
            }
        }
    }

    func saveTranscriptAsNote(_ entry: VoiceTranscriptEntry) {
        let scope: QuickReplyScope = {
            switch entry.tab {
            case .whatsapp1: return .whatsapp1
            case .whatsapp2: return .whatsapp2
            case .whatsapp3: return .whatsapp3
            }
        }()
        let note = WorkspaceNote(
            text: entry.text,
            contactName: entry.contactName,
            scope: scope
        )
        saveNote(note)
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

    // MARK: - Notes & Reminders

    private static func sortNotes(_ list: [WorkspaceNote]) -> [WorkspaceNote] {
        list.sorted { a, b in
            if a.isDone != b.isDone { return !a.isDone }
            switch (a.reminderAt, b.reminderAt) {
            case let (da?, db?):
                return da < db
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return a.updatedAt > b.updatedAt
            }
        }
    }

    func saveNote(_ note: WorkspaceNote) {
        let text = String(note.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard !text.isEmpty else { return }
        let contactName = String(note.contactName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))

        var cleaned = note
        cleaned.text = text
        cleaned.contactName = contactName
        cleaned.updatedAt = Date()

        if let idx = notes.firstIndex(where: { $0.id == cleaned.id }) {
            notes[idx] = cleaned
        } else {
            notes.append(cleaned)
        }
        notes = Self.sortNotes(notes)
        saveLocal()

        syncQueue.pendingNoteDeletes.removeValue(forKey: cleaned.id)
        syncQueue.pendingNoteUpserts[cleaned.id] = cleaned.updatedAt
        saveSyncQueue()

        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.saveNote(cleaned)
                    syncQueue.pendingNoteUpserts.removeValue(forKey: cleaned.id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func toggleNoteDone(_ note: WorkspaceNote) {
        var updated = note
        updated.isDone.toggle()
        saveNote(updated)
    }

    func deleteNote(id: String) {
        notes.removeAll { $0.id == id }
        saveLocal()

        syncQueue.pendingNoteUpserts.removeValue(forKey: id)
        syncQueue.pendingNoteDeletes[id] = Date()
        saveSyncQueue()

        if firebaseSync.isSignedIn {
            Task {
                do {
                    try await firebaseSync.deleteNote(id: id)
                    syncQueue.pendingNoteDeletes.removeValue(forKey: id)
                    saveSyncQueue()
                } catch {
                    // Kept in queue for automatic retry
                }
            }
        }
    }

    func jumpToNoteChat(_ note: WorkspaceNote) {
        let targetTab: SidebarTab = {
            switch note.scope {
            case .whatsapp1: return .whatsapp1
            case .whatsapp2: return .whatsapp2
            case .whatsapp3: return .whatsapp3
            case .all: return selectedTab
            }
        }()
        selectTab(targetTab)
        let contact = note.contactName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !contact.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                self?.webControllers[targetTab]?.focusChatByTitle(contact)
            }
        }
        showingNotesPopover = false
    }

    private func checkDueNoteReminders() {
        let now = Date()
        let dueNotes = notes.filter { note in
            !note.isDone && !note.reminderFired && (note.reminderAt.map { $0 <= now } ?? false)
        }
        guard !dueNotes.isEmpty else { return }

        for due in dueNotes {
            var updated = due
            updated.reminderFired = true
            saveNote(updated)

            let targetTab: SidebarTab = {
                switch due.scope {
                case .whatsapp1: return .whatsapp1
                case .whatsapp2: return .whatsapp2
                case .whatsapp3: return .whatsapp3
                case .all: return selectedTab
                }
            }()
            let header = due.contactName.isEmpty
                ? "Recordatorio · \(label(for: targetTab))"
                : "Recordatorio · \(due.contactName)"
            notificationManager.sendNativeNotification(
                tab: targetTab,
                colorKey: accountColor(for: targetTab),
                subtitle: "",
                contactTitle: due.contactName,
                title: header,
                body: due.text,
                allowsActions: !due.contactName.isEmpty
            )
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
        checkDueNoteReminders()
        if firebaseSync.isSignedIn {
            Task { await syncFromCloud() }
        }

        syncTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.evaluateAutoSuspendIfNeeded()
                self.checkDueNoteReminders()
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
                self.checkDueNoteReminders()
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

        for id in Array(syncQueue.pendingNoteUpserts.keys) {
            if let note = notes.first(where: { $0.id == id }) {
                do {
                    try await firebaseSync.saveNote(note)
                    syncQueue.pendingNoteUpserts.removeValue(forKey: id)
                } catch {
                    hadFailure = true
                }
            } else {
                syncQueue.pendingNoteUpserts.removeValue(forKey: id)
            }
        }

        for id in Array(syncQueue.pendingNoteDeletes.keys) {
            do {
                try await firebaseSync.deleteNote(id: id)
                syncQueue.pendingNoteDeletes.removeValue(forKey: id)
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

            let pendingNoteUpsertIDs = Set(syncQueue.pendingNoteUpserts.keys)
            let pendingNoteDeleteIDs = Set(syncQueue.pendingNoteDeletes.keys)
            var mergedNotes = remote.notes.filter {
                !pendingNoteDeleteIDs.contains($0.id) && !pendingNoteUpsertIDs.contains($0.id)
            }
            for pendingId in pendingNoteUpsertIDs {
                if let localNote = notes.first(where: { $0.id == pendingId }) {
                    mergedNotes.append(localNote)
                }
            }
            mergedNotes = Self.sortNotes(mergedNotes)
            if mergedNotes != self.notes {
                self.notes = mergedNotes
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
            checkDueNoteReminders()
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
        let snapshot = WorkspaceSnapshot(settings: settings, quickReplies: quickReplies, notes: notes)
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
            notes = []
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
            self.notes = Self.sortNotes(snapshot.notes ?? [])
        } catch {
            self.settings = .defaults
            self.quickReplies = QuickReplyTemplate.defaults
            self.notes = []
            saveLocal()
        }
    }
}

import Foundation
import AuthenticationServices
import AppKit
import Security

struct FirebaseSession: Codable {
    var refreshToken: String
    var uid: String
    var email: String
    var displayName: String
    var authBridgeURL: String
}

private struct FirebaseSessionMetadata: Codable {
    var uid: String
    var email: String
    var displayName: String
    var authBridgeURL: String
}

struct FlatBrowserBookmark: Equatable {
    var id: String
    var parentId: String
    var order: Int
    var title: String
    var urlString: String
    var isPinnedFavorite: Bool
    var isFolder: Bool
    var updatedAt: Date
}

enum FirebaseSyncError: LocalizedError {
    case notSignedIn
    case invalidURL
    case authFailed(String)
    case httpError(Int, String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return "No hay sesión de Firebase activa."
        case .invalidURL:
            return "URL de autenticación inválida."
        case .authFailed(let msg):
            return "Error de autenticación: \(msg)"
        case .httpError(let code, let msg):
            return "Error Firestore (\(code)): \(msg)"
        }
    }
}

@MainActor
final class FirebaseSyncService: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let projectId = "gen-lang-client-0294800150"
    static let databaseId = "ai-studio-d97a1341-82d1-456b-bbd6-bdbd7ab6d1fa"
    static let apiKey = "AIzaSyBaH4rGjRA_U3TCvVL3BS2d3jT8EPof1DI"
    static let defaultAuthBridgeURL = "https://ais-pre-cm7kbllugsst365inbmzvj-334700713672.us-east1.run.app/?macos_auth=1"

    @Published var session: FirebaseSession?
    @Published var authBridgeURL: String = FirebaseSyncService.defaultAuthBridgeURL

    private var cachedIdToken: String?
    private var idTokenExpiresAt: Date = .distantPast
    private var authSession: ASWebAuthenticationSession?

    private let legacySessionFileURL: URL
    private let metadataFileURL: URL
    private let keychainService = "com.personal.organiza.firebase.auth"
    private let keychainAccount = "firebase_refresh_token"

    private var baseDocumentsURL: String {
        "https://firestore.googleapis.com/v1/projects/\(Self.projectId)/databases/\(Self.databaseId)/documents"
    }

    private var commitURL: String {
        "https://firestore.googleapis.com/v1/projects/\(Self.projectId)/databases/\(Self.databaseId)/documents:commit"
    }

    override init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("Organiza", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.legacySessionFileURL = folder.appendingPathComponent("firebase_session.json")
        self.metadataFileURL = folder.appendingPathComponent("firebase_session_meta.json")
        super.init()
        loadSession()
    }

    var isSignedIn: Bool {
        session != nil
    }

    // MARK: - Presentation Context

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? ASPresentationAnchor()
    }

    // MARK: - Sign In & Session Management

    func signInWithGoogleWebBridge() async throws {
        guard let url = URL(string: authBridgeURL) else {
            throw FirebaseSyncError.invalidURL
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let webAuth = ASWebAuthenticationSession(url: url, callbackURLScheme: "organiza") { callback, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let callback else {
                    continuation.resume(throwing: FirebaseSyncError.authFailed("No se recibió respuesta."))
                    return
                }
                continuation.resume(returning: callback)
            }
            webAuth.presentationContextProvider = self
            webAuth.prefersEphemeralWebBrowserSession = false
            self.authSession = webAuth
            if !webAuth.start() {
                continuation.resume(throwing: FirebaseSyncError.authFailed("No se pudo iniciar la ventana de autenticación."))
            }
        }

        guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let items = components.queryItems else {
            throw FirebaseSyncError.authFailed("Respuesta de inicio de sesión incompleta.")
        }

        let refreshToken = items.first(where: { $0.name == "refreshToken" })?.value ?? ""
        let uid = items.first(where: { $0.name == "uid" })?.value ?? ""
        let email = items.first(where: { $0.name == "email" })?.value ?? ""
        let displayName = items.first(where: { $0.name == "displayName" })?.value ?? "Usuario"

        guard !refreshToken.isEmpty, !uid.isEmpty else {
            throw FirebaseSyncError.authFailed("Falta el token de actualización de Firebase.")
        }

        let newSession = FirebaseSession(
            refreshToken: refreshToken,
            uid: uid,
            email: email,
            displayName: displayName,
            authBridgeURL: authBridgeURL
        )
        self.session = newSession
        self.cachedIdToken = nil
        self.idTokenExpiresAt = .distantPast
        _ = try await validIdToken()
        saveSession()
    }

    func importSyncCode(_ rawJSON: String) async throws {
        let trimmed = rawJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let refreshToken = dict["refreshToken"] as? String, !refreshToken.isEmpty,
              let uid = dict["uid"] as? String, !uid.isEmpty else {
            throw FirebaseSyncError.authFailed("El código de enlace no tiene un formato válido.")
        }

        let email = (dict["email"] as? String) ?? ""
        let displayName = (dict["displayName"] as? String) ?? "Usuario"

        let newSession = FirebaseSession(
            refreshToken: refreshToken,
            uid: uid,
            email: email,
            displayName: displayName,
            authBridgeURL: authBridgeURL
        )
        self.session = newSession
        self.cachedIdToken = nil
        self.idTokenExpiresAt = .distantPast
        _ = try await validIdToken()
        saveSession()
    }

    func signOut() {
        session = nil
        cachedIdToken = nil
        idTokenExpiresAt = .distantPast
        deleteRefreshTokenFromKeychain()
        try? FileManager.default.removeItem(at: metadataFileURL)
        try? FileManager.default.removeItem(at: legacySessionFileURL)
    }

    private func validIdToken() async throws -> String {
        if let token = cachedIdToken, Date() < idTokenExpiresAt {
            return token
        }
        guard let session else {
            throw FirebaseSyncError.notSignedIn
        }

        let endpoint = URL(string: "https://securetoken.googleapis.com/v1/token?key=\(Self.apiKey)")!
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "grant_type": "refresh_token",
            "refresh_token": session.refreshToken
        ])

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw FirebaseSyncError.authFailed("Respuesta inválida del servidor.")
        }
        guard (200...299).contains(http.statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idToken = json["id_token"] as? String else {
            let errText = String(data: data, encoding: .utf8) ?? ""
            throw FirebaseSyncError.authFailed(errText)
        }

        let expiresSec = Double((json["expires_in"] as? String) ?? "3600") ?? 3600
        self.cachedIdToken = idToken
        self.idTokenExpiresAt = Date().addingTimeInterval(max(60, expiresSec - 120))
        return idToken
    }

    // MARK: - Firestore Sync Operations

    func ensureUserBootstrap(settings: WorkspaceSettings) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid

        if try await getDocument(path: "users/\(uid)") == nil {
            let fields: [String: Any] = [
                "uid": ["stringValue": uid],
                "displayName": ["stringValue": String(session.displayName.prefix(120))]
            ]
            try await commitWrites([
                makeWrite(
                    docPath: "users/\(uid)",
                    fields: fields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }

        if try await getDocument(path: "users/\(uid)/settings/workspace") == nil {
            let fields: [String: Any] = [
                "ownerId": ["stringValue": uid],
                "odooURL": ["stringValue": String(settings.odooURL.prefix(500))],
                "teamsURL": ["stringValue": String(settings.teamsURL.prefix(500))],
                "whatsapp1Label": ["stringValue": String(settings.whatsapp1Label.prefix(60))],
                "whatsapp2Label": ["stringValue": String(settings.whatsapp2Label.prefix(60))],
                "whatsapp3Label": ["stringValue": String(settings.whatsapp3Label.prefix(60))]
            ]
            try await commitWrites([
                makeWrite(
                    docPath: "users/\(uid)/settings/workspace",
                    fields: fields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }
    }

    func fetchAll() async throws -> (WorkspaceSettings?, [TaskItem], [NoteItem], [MaintenanceJob], [FlatBrowserBookmark]) {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid

        var fetchedSettings: WorkspaceSettings? = nil
        if let settingsDoc = try await getDocument(path: "users/\(uid)/settings/workspace"),
           let fields = settingsDoc["fields"] as? [String: Any] {
            fetchedSettings = WorkspaceSettings(
                odooURL: stringField(fields, "odooURL", default: "https://www.odoo.com"),
                teamsURL: stringField(fields, "teamsURL", default: "https://teams.microsoft.com"),
                whatsapp1Label: stringField(fields, "whatsapp1Label", default: "WhatsApp 1"),
                whatsapp2Label: stringField(fields, "whatsapp2Label", default: "WhatsApp 2"),
                whatsapp3Label: stringField(fields, "whatsapp3Label", default: "WhatsApp 3")
            )
        }

        let taskDocs = try await runOwnerQuery(uid: uid, collectionId: "tasks")
        let tasks: [TaskItem] = taskDocs.compactMap { doc in
            guard let name = doc["name"] as? String,
                  let id = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else { return nil }
            let priorityRaw = stringField(fields, "priority", default: "Media")
            let statusRaw = stringField(fields, "status", default: "Pendiente")
            let created = timestampField(fields, "createdAt")
            let updated = timestampField(fields, "updatedAt", fallback: created)
            return TaskItem(
                id: id,
                title: stringField(fields, "title"),
                details: stringField(fields, "details"),
                priority: TaskPriority(rawValue: priorityRaw) ?? .medium,
                status: TaskStatus(rawValue: statusRaw) ?? .pending,
                dueDate: stringField(fields, "dueDate"),
                createdAt: created,
                updatedAt: updated
            )
        }

        let noteDocs = try await runOwnerQuery(uid: uid, collectionId: "notes")
        let notes: [NoteItem] = noteDocs.compactMap { doc in
            guard let name = doc["name"] as? String,
                  let id = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else { return nil }
            return NoteItem(
                id: id,
                title: stringField(fields, "title"),
                content: stringField(fields, "content"),
                isPinned: boolField(fields, "isPinned"),
                updatedAt: timestampField(fields, "updatedAt")
            )
        }

        let jobDocs = try await runOwnerQuery(uid: uid, collectionId: "maintenanceJobs")
        let jobs: [MaintenanceJob] = jobDocs.compactMap { doc in
            guard let name = doc["name"] as? String,
                  let id = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else { return nil }
            let typeRaw = stringField(fields, "type", default: "Preventivo")
            let statusRaw = stringField(fields, "status", default: "Programado")
            return MaintenanceJob(
                id: id,
                title: stringField(fields, "title"),
                assetName: stringField(fields, "assetName"),
                type: MaintenanceType(rawValue: typeRaw) ?? .preventive,
                status: MaintenanceStatus(rawValue: statusRaw) ?? .scheduled,
                assignee: stringField(fields, "assignee"),
                scheduledDate: stringField(fields, "scheduledDate"),
                notes: stringField(fields, "notes"),
                updatedAt: timestampField(fields, "updatedAt")
            )
        }

        let bookmarkDocs = try await runOwnerQuery(uid: uid, collectionId: "browserBookmarks")
        let bookmarks: [FlatBrowserBookmark] = bookmarkDocs.compactMap { doc in
            guard let name = doc["name"] as? String,
                  let id = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else { return nil }
            return FlatBrowserBookmark(
                id: id,
                parentId: stringField(fields, "parentId"),
                order: intField(fields, "order"),
                title: stringField(fields, "title"),
                urlString: stringField(fields, "urlString"),
                isPinnedFavorite: boolField(fields, "isPinnedFavorite", default: true),
                isFolder: boolField(fields, "isFolder"),
                updatedAt: timestampField(fields, "updatedAt")
            )
        }

        return (fetchedSettings, tasks, notes, jobs, bookmarks)
    }

    func saveSettings(_ settings: WorkspaceSettings) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let updateFields: [String: Any] = [
            "odooURL": ["stringValue": String(settings.odooURL.prefix(500))],
            "teamsURL": ["stringValue": String(settings.teamsURL.prefix(500))],
            "whatsapp1Label": ["stringValue": String(settings.whatsapp1Label.prefix(60))],
            "whatsapp2Label": ["stringValue": String(settings.whatsapp2Label.prefix(60))],
            "whatsapp3Label": ["stringValue": String(settings.whatsapp3Label.prefix(60))]
        ]
        do {
            try await commitWrites([
                makeWrite(
                    docPath: "users/\(uid)/settings/workspace",
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: ["odooURL", "teamsURL", "whatsapp1Label", "whatsapp2Label", "whatsapp3Label"]
                )
            ])
        } catch let FirebaseSyncError.httpError(code, _) where code == 404 || code == 400 {
            try await ensureUserBootstrap(settings: settings)
        }
    }

    func upsertTask(_ item: TaskItem) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let path = "users/\(uid)/tasks/\(item.id)"
        let updateFields: [String: Any] = [
            "title": ["stringValue": String(item.title.prefix(200))],
            "details": ["stringValue": String(item.details.prefix(2000))],
            "priority": ["stringValue": item.priority.rawValue],
            "status": ["stringValue": item.status.rawValue],
            "dueDate": ["stringValue": String(item.dueDate.prefix(32))]
        ]
        do {
            try await commitWrites([
                makeWrite(
                    docPath: path,
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: ["title", "details", "priority", "status", "dueDate"]
                )
            ])
        } catch let FirebaseSyncError.httpError(code, msg) where code == 404 || (code == 400 && msg.contains("NOT_FOUND")) {
            var createFields = updateFields
            createFields["ownerId"] = ["stringValue": uid]
            try await commitWrites([
                makeWrite(
                    docPath: path,
                    fields: createFields,
                    serverTimestampFields: ["createdAt", "updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }
    }

    func createTask(_ item: TaskItem) async throws {
        try await upsertTask(item)
    }

    func updateTaskStatus(_ id: String, status: TaskStatus) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let fields: [String: Any] = [
            "status": ["stringValue": status.rawValue]
        ]
        try await commitWrites([
            makeWrite(
                docPath: "users/\(uid)/tasks/\(id)",
                fields: fields,
                serverTimestampFields: ["updatedAt"],
                existsPrecondition: true,
                updateMaskFields: ["status"]
            )
        ])
    }

    func deleteTask(_ id: String) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        try await deleteDocument(path: "users/\(session.uid)/tasks/\(id)")
    }

    func upsertNote(_ note: NoteItem) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let path = "users/\(uid)/notes/\(note.id)"
        let updateFields: [String: Any] = [
            "title": ["stringValue": String(note.title.prefix(200))],
            "content": ["stringValue": String(note.content.prefix(50000))],
            "isPinned": ["booleanValue": note.isPinned]
        ]
        do {
            try await commitWrites([
                makeWrite(
                    docPath: path,
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: ["title", "content", "isPinned"]
                )
            ])
        } catch let FirebaseSyncError.httpError(code, msg) where code == 404 || (code == 400 && msg.contains("NOT_FOUND")) {
            var createFields = updateFields
            createFields["ownerId"] = ["stringValue": uid]
            try await commitWrites([
                makeWrite(
                    docPath: path,
                    fields: createFields,
                    serverTimestampFields: ["createdAt", "updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }
    }

    func createNote(_ note: NoteItem) async throws {
        try await upsertNote(note)
    }

    func updateNote(_ note: NoteItem) async throws {
        try await upsertNote(note)
    }

    func deleteNote(_ id: String) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        try await deleteDocument(path: "users/\(session.uid)/notes/\(id)")
    }

    func upsertMaintenanceJob(_ job: MaintenanceJob) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let path = "users/\(uid)/maintenanceJobs/\(job.id)"
        let updateFields: [String: Any] = [
            "title": ["stringValue": String(job.title.prefix(200))],
            "assetName": ["stringValue": String(job.assetName.prefix(160))],
            "type": ["stringValue": job.type.rawValue],
            "status": ["stringValue": job.status.rawValue],
            "assignee": ["stringValue": String(job.assignee.prefix(120))],
            "scheduledDate": ["stringValue": String(job.scheduledDate.prefix(32))],
            "notes": ["stringValue": String(job.notes.prefix(2000))]
        ]
        do {
            try await commitWrites([
                makeWrite(
                    docPath: path,
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: ["title", "assetName", "type", "status", "assignee", "scheduledDate", "notes"]
                )
            ])
        } catch let FirebaseSyncError.httpError(code, msg) where code == 404 || (code == 400 && msg.contains("NOT_FOUND")) {
            var createFields = updateFields
            createFields["ownerId"] = ["stringValue": uid]
            try await commitWrites([
                makeWrite(
                    docPath: path,
                    fields: createFields,
                    serverTimestampFields: ["createdAt", "updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }
    }

    func createMaintenanceJob(_ job: MaintenanceJob) async throws {
        try await upsertMaintenanceJob(job)
    }

    func updateMaintenanceStatus(_ id: String, status: MaintenanceStatus) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let fields: [String: Any] = [
            "status": ["stringValue": status.rawValue]
        ]
        try await commitWrites([
            makeWrite(
                docPath: "users/\(uid)/maintenanceJobs/\(id)",
                fields: fields,
                serverTimestampFields: ["updatedAt"],
                existsPrecondition: true,
                updateMaskFields: ["status"]
            )
        ])
    }

    func deleteMaintenanceJob(_ id: String) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        try await deleteDocument(path: "users/\(session.uid)/maintenanceJobs/\(id)")
    }

    // MARK: - Browser Bookmarks Sync

    func syncBrowserBookmarks(desired: [FlatBrowserBookmark]) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid

        let remoteDocs = try await runOwnerQuery(uid: uid, collectionId: "browserBookmarks")
        var remoteById: [String: FlatBrowserBookmark] = [:]
        for doc in remoteDocs {
            guard let name = doc["name"] as? String,
                  let id = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else { continue }
            remoteById[id] = FlatBrowserBookmark(
                id: id,
                parentId: stringField(fields, "parentId"),
                order: intField(fields, "order"),
                title: stringField(fields, "title"),
                urlString: stringField(fields, "urlString"),
                isPinnedFavorite: boolField(fields, "isPinnedFavorite", default: true),
                isFolder: boolField(fields, "isFolder"),
                updatedAt: timestampField(fields, "updatedAt")
            )
        }

        let desiredIDs = Set(desired.map(\.id))
        var writes: [[String: Any]] = []

        // Deletes
        for existingID in remoteById.keys where !desiredIDs.contains(existingID) {
            writes.append([
                "delete": fullDocName("users/\(uid)/browserBookmarks/\(existingID)")
            ])
        }

        // Creates / Updates
        for item in desired {
            let safeTitle = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let boundedTitle = safeTitle.isEmpty ? (item.isFolder ? "Carpeta" : "Favorito") : String(safeTitle.prefix(200))
            let boundedURL = String(item.urlString.prefix(2000))
            let boundedOrder = max(0, min(100000, item.order))

            if let remote = remoteById[item.id] {
                if remote.parentId == item.parentId &&
                    remote.order == boundedOrder &&
                    remote.title == boundedTitle &&
                    remote.urlString == boundedURL &&
                    remote.isPinnedFavorite == item.isPinnedFavorite &&
                    remote.isFolder == item.isFolder {
                    continue
                }
                let updateFields: [String: Any] = [
                    "parentId": ["stringValue": String(item.parentId.prefix(128))],
                    "order": ["integerValue": "\(boundedOrder)"],
                    "title": ["stringValue": boundedTitle],
                    "urlString": ["stringValue": boundedURL],
                    "isPinnedFavorite": ["booleanValue": item.isPinnedFavorite],
                    "isFolder": ["booleanValue": item.isFolder]
                ]
                writes.append(
                    makeWrite(
                        docPath: "users/\(uid)/browserBookmarks/\(item.id)",
                        fields: updateFields,
                        serverTimestampFields: ["updatedAt"],
                        existsPrecondition: true,
                        updateMaskFields: ["parentId", "order", "title", "urlString", "isPinnedFavorite", "isFolder"]
                    )
                )
            } else {
                let createFields: [String: Any] = [
                    "ownerId": ["stringValue": uid],
                    "parentId": ["stringValue": String(item.parentId.prefix(128))],
                    "order": ["integerValue": "\(boundedOrder)"],
                    "title": ["stringValue": boundedTitle],
                    "urlString": ["stringValue": boundedURL],
                    "isPinnedFavorite": ["booleanValue": item.isPinnedFavorite],
                    "isFolder": ["booleanValue": item.isFolder]
                ]
                writes.append(
                    makeWrite(
                        docPath: "users/\(uid)/browserBookmarks/\(item.id)",
                        fields: createFields,
                        serverTimestampFields: ["createdAt", "updatedAt"],
                        existsPrecondition: false,
                        updateMaskFields: nil
                    )
                )
            }
        }

        guard !writes.isEmpty else { return }

        // Firestore commit supports max 500 writes per request; chunk conservatively at 350
        let chunkSize = 350
        var offset = 0
        while offset < writes.count {
            let end = min(offset + chunkSize, writes.count)
            try await commitWrites(Array(writes[offset..<end]))
            offset = end
        }
    }

    // MARK: - Low-level REST helpers

    private func fullDocName(_ path: String) -> String {
        "projects/\(Self.projectId)/databases/\(Self.databaseId)/documents/\(path)"
    }

    private func getDocument(path: String) async throws -> [String: Any]? {
        let token = try await validIdToken()
        let url = URL(string: "\(baseDocumentsURL)/\(path)")!
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { return nil }
        if http.statusCode == 404 { return nil }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw FirebaseSyncError.httpError(http.statusCode, msg)
        }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func runOwnerQuery(uid: String, collectionId: String) async throws -> [[String: Any]] {
        let token = try await validIdToken()
        let url = URL(string: "\(baseDocumentsURL)/users/\(uid):runQuery")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let queryBody: [String: Any] = [
            "structuredQuery": [
                "from": [["collectionId": collectionId]],
                "where": [
                    "fieldFilter": [
                        "field": ["fieldPath": "ownerId"],
                        "op": "EQUAL",
                        "value": ["stringValue": uid]
                    ]
                ]
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: queryBody)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { return [] }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw FirebaseSyncError.httpError(http.statusCode, msg)
        }

        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { $0["document"] as? [String: Any] }
    }

    private func makeWrite(
        docPath: String,
        fields: [String: Any],
        serverTimestampFields: [String],
        existsPrecondition: Bool,
        updateMaskFields: [String]?
    ) -> [String: Any] {
        var write: [String: Any] = [
            "update": [
                "name": fullDocName(docPath),
                "fields": fields
            ],
            "currentDocument": [
                "exists": existsPrecondition
            ],
            "updateTransforms": serverTimestampFields.map { fieldPath in
                [
                    "fieldPath": fieldPath,
                    "setToServerValue": "REQUEST_TIME"
                ]
            }
        ]
        if let updateMaskFields {
            write["updateMask"] = ["fieldPaths": updateMaskFields]
        }
        return write
    }

    private func commitWrites(_ writes: [[String: Any]]) async throws {
        guard !writes.isEmpty else { return }
        let token = try await validIdToken()
        let url = URL(string: commitURL)!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: Any] = ["writes": writes]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw FirebaseSyncError.httpError(http.statusCode, msg)
        }
    }

    private func deleteDocument(path: String) async throws {
        let token = try await validIdToken()
        let url = URL(string: "\(baseDocumentsURL)/\(path)")!
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { return }
        if http.statusCode == 404 { return }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw FirebaseSyncError.httpError(http.statusCode, msg)
        }
    }

    // MARK: - Field Decoders

    private func stringField(_ fields: [String: Any], _ key: String, default fallback: String = "") -> String {
        (fields[key] as? [String: Any])?["stringValue"] as? String ?? fallback
    }

    private func boolField(_ fields: [String: Any], _ key: String, default fallback: Bool = false) -> Bool {
        (fields[key] as? [String: Any])?["booleanValue"] as? Bool ?? fallback
    }

    private func intField(_ fields: [String: Any], _ key: String, default fallback: Int = 0) -> Int {
        if let str = (fields[key] as? [String: Any])?["integerValue"] as? String,
           let parsed = Int(str) {
            return parsed
        }
        if let num = (fields[key] as? [String: Any])?["integerValue"] as? Int {
            return num
        }
        return fallback
    }

    private func timestampField(_ fields: [String: Any], _ key: String, fallback: Date = Date()) -> Date {
        guard let str = (fields[key] as? [String: Any])?["timestampValue"] as? String else {
            return fallback
        }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: str) { return d }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: str) ?? fallback
    }

    // MARK: - Keychain & Metadata Persistence

    private func saveSession() {
        guard let session else { return }
        _ = saveRefreshTokenToKeychain(session.refreshToken)
        let meta = FirebaseSessionMetadata(
            uid: session.uid,
            email: session.email,
            displayName: session.displayName,
            authBridgeURL: session.authBridgeURL
        )
        if let data = try? JSONEncoder().encode(meta) {
            try? data.write(to: metadataFileURL, options: .atomic)
        }
        if FileManager.default.fileExists(atPath: legacySessionFileURL.path) {
            try? FileManager.default.removeItem(at: legacySessionFileURL)
        }
    }

    private func loadSession() {
        // Migrate legacy plaintext firebase_session.json -> Keychain + metadata-only file
        if let legacyData = try? Data(contentsOf: legacySessionFileURL),
           let legacy = try? JSONDecoder().decode(FirebaseSession.self, from: legacyData),
           !legacy.refreshToken.isEmpty,
           !legacy.uid.isEmpty {
            self.session = legacy
            if !legacy.authBridgeURL.isEmpty {
                self.authBridgeURL = legacy.authBridgeURL
            }
            saveSession()
            return
        }

        guard let metaData = try? Data(contentsOf: metadataFileURL),
              let meta = try? JSONDecoder().decode(FirebaseSessionMetadata.self, from: metaData),
              let token = readRefreshTokenFromKeychain(),
              !token.isEmpty else {
            return
        }

        self.session = FirebaseSession(
            refreshToken: token,
            uid: meta.uid,
            email: meta.email,
            displayName: meta.displayName,
            authBridgeURL: meta.authBridgeURL
        )
        if !meta.authBridgeURL.isEmpty {
            self.authBridgeURL = meta.authBridgeURL
        }
    }

    @discardableResult
    private func saveRefreshTokenToKeychain(_ token: String) -> Bool {
        guard let data = token.data(using: .utf8) else { return false }
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrLabel as String] = "Organiza Firebase Sync Session"
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    private func readRefreshTokenFromKeychain() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func deleteRefreshTokenFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}

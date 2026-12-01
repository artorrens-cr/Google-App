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
            let webAuth = ASWebAuthenticationSession(url: url, callbackURLScheme: "whatsappplus") { callback, error in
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
                "whatsapp1Label": ["stringValue": String(settings.whatsapp1Label.prefix(60))],
                "whatsapp2Label": ["stringValue": String(settings.whatsapp2Label.prefix(60))],
                "whatsapp3Label": ["stringValue": String(settings.whatsapp3Label.prefix(60))],
                "whatsapp1Color": ["stringValue": settings.whatsapp1Color.rawValue],
                "whatsapp2Color": ["stringValue": settings.whatsapp2Color.rawValue],
                "whatsapp3Color": ["stringValue": settings.whatsapp3Color.rawValue],
                "whatsapp1Dnd": ["booleanValue": settings.whatsapp1Dnd],
                "whatsapp2Dnd": ["booleanValue": settings.whatsapp2Dnd],
                "whatsapp3Dnd": ["booleanValue": settings.whatsapp3Dnd]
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

    struct RemoteWorkspaceData {
        let settings: WorkspaceSettings?
        let quickReplies: [QuickReplyTemplate]
        let notes: [WorkspaceNote]
    }

    func fetchAll() async throws -> RemoteWorkspaceData {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid

        var fetchedSettings: WorkspaceSettings? = nil
        if let settingsDoc = try await getDocument(path: "users/\(uid)/settings/workspace"),
           let fields = settingsDoc["fields"] as? [String: Any] {
            let c1 = AccountColorKey(rawValue: stringField(fields, "whatsapp1Color", default: "green")) ?? .green
            let c2 = AccountColorKey(rawValue: stringField(fields, "whatsapp2Color", default: "blue")) ?? .blue
            let c3 = AccountColorKey(rawValue: stringField(fields, "whatsapp3Color", default: "amber")) ?? .amber
            fetchedSettings = WorkspaceSettings(
                whatsapp1Label: stringField(fields, "whatsapp1Label", default: "WhatsApp 1"),
                whatsapp2Label: stringField(fields, "whatsapp2Label", default: "WhatsApp 2"),
                whatsapp3Label: stringField(fields, "whatsapp3Label", default: "WhatsApp 3"),
                whatsapp1Color: c1,
                whatsapp2Color: c2,
                whatsapp3Color: c3,
                whatsapp1Dnd: booleanField(fields, "whatsapp1Dnd", default: false),
                whatsapp2Dnd: booleanField(fields, "whatsapp2Dnd", default: false),
                whatsapp3Dnd: booleanField(fields, "whatsapp3Dnd", default: false)
            )
        }

        async let fetchedReplies = fetchQuickReplies(uid: uid)
        async let fetchedNotes = fetchNotes(uid: uid)

        return RemoteWorkspaceData(
            settings: fetchedSettings,
            quickReplies: try await fetchedReplies,
            notes: try await fetchedNotes
        )
    }

    private func fetchQuickReplies(uid: String) async throws -> [QuickReplyTemplate] {
        let docs = try await runOwnerFilteredQuery(parentPath: "users/\(uid)", collectionId: "quickReplies", uid: uid)
        var results: [QuickReplyTemplate] = []
        for doc in docs {
            guard let name = doc["name"] as? String,
                  let docId = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else {
                continue
            }
            let title = stringField(fields, "title", default: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let body = stringField(fields, "body", default: "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !body.isEmpty else { continue }
            let scope = QuickReplyScope(rawValue: stringField(fields, "scope", default: "all")) ?? .all
            let updatedAt = timestampField(fields, "updatedAt") ?? Date()
            results.append(
                QuickReplyTemplate(
                    id: docId,
                    title: String(title.prefix(60)),
                    body: String(body.prefix(2000)),
                    scope: scope,
                    updatedAt: updatedAt
                )
            )
        }
        results.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        return results
    }

    func saveQuickReply(_ reply: QuickReplyTemplate) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let safeId = sanitizedDocId(reply.id)
        let title = String(reply.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let body = String(reply.body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        guard !title.isEmpty, !body.isEmpty else { return }

        let docPath = "users/\(uid)/quickReplies/\(safeId)"
        let exists = try await getDocument(path: docPath) != nil

        if exists {
            let updateFields: [String: Any] = [
                "title": ["stringValue": title],
                "body": ["stringValue": body],
                "scope": ["stringValue": reply.scope.rawValue]
            ]
            try await commitWrites([
                makeWrite(
                    docPath: docPath,
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: ["title", "body", "scope"]
                )
            ])
        } else {
            let createFields: [String: Any] = [
                "ownerId": ["stringValue": uid],
                "title": ["stringValue": title],
                "body": ["stringValue": body],
                "scope": ["stringValue": reply.scope.rawValue]
            ]
            try await commitWrites([
                makeWrite(
                    docPath: docPath,
                    fields: createFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }
    }

    func deleteQuickReply(id: String) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let safeId = sanitizedDocId(id)
        let docPath = "users/\(uid)/quickReplies/\(safeId)"
        do {
            try await commitWrites([
                ["delete": fullDocName(docPath)]
            ])
        } catch let FirebaseSyncError.httpError(code, _) where code == 404 {
            return
        }
    }

    private func fetchNotes(uid: String) async throws -> [WorkspaceNote] {
        let docs = try await runOwnerFilteredQuery(parentPath: "users/\(uid)", collectionId: "notes", uid: uid)
        var results: [WorkspaceNote] = []
        for doc in docs {
            guard let name = doc["name"] as? String,
                  let docId = name.split(separator: "/").last.map(String.init),
                  let fields = doc["fields"] as? [String: Any] else {
                continue
            }
            let text = stringField(fields, "text", default: "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let contactName = stringField(fields, "contactName", default: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let scope = QuickReplyScope(rawValue: stringField(fields, "scope", default: "all")) ?? .all
            let isDone = booleanField(fields, "isDone", default: false)
            let reminderAtMs = integerField(fields, "reminderAtMs", default: 0)
            let reminderAt: Date? = reminderAtMs > 0 ? Date(timeIntervalSince1970: Double(reminderAtMs) / 1000.0) : nil
            let reminderFired = booleanField(fields, "reminderFired", default: false)
            let updatedAt = timestampField(fields, "updatedAt") ?? Date()
            results.append(
                WorkspaceNote(
                    id: docId,
                    text: String(text.prefix(1000)),
                    contactName: String(contactName.prefix(120)),
                    scope: scope,
                    isDone: isDone,
                    reminderAt: reminderAt,
                    reminderFired: reminderFired,
                    updatedAt: updatedAt
                )
            )
        }
        return results
    }

    func saveNote(_ note: WorkspaceNote) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let safeId = sanitizedDocId(note.id, fallbackPrefix: "note")
        let text = String(note.text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard !text.isEmpty else { return }
        let contactName = String(note.contactName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        let rawMs = note.reminderAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) } ?? 0
        let reminderAtMs = max(0, min(4_102_444_800_000, rawMs))

        let docPath = "users/\(uid)/notes/\(safeId)"
        let exists = try await getDocument(path: docPath) != nil

        if exists {
            let updateFields: [String: Any] = [
                "text": ["stringValue": text],
                "contactName": ["stringValue": contactName],
                "scope": ["stringValue": note.scope.rawValue],
                "isDone": ["booleanValue": note.isDone],
                "reminderAtMs": ["integerValue": String(reminderAtMs)],
                "reminderFired": ["booleanValue": note.reminderFired]
            ]
            try await commitWrites([
                makeWrite(
                    docPath: docPath,
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: ["text", "contactName", "scope", "isDone", "reminderAtMs", "reminderFired"]
                )
            ])
        } else {
            let createFields: [String: Any] = [
                "ownerId": ["stringValue": uid],
                "text": ["stringValue": text],
                "contactName": ["stringValue": contactName],
                "scope": ["stringValue": note.scope.rawValue],
                "isDone": ["booleanValue": note.isDone],
                "reminderAtMs": ["integerValue": String(reminderAtMs)],
                "reminderFired": ["booleanValue": note.reminderFired]
            ]
            try await commitWrites([
                makeWrite(
                    docPath: docPath,
                    fields: createFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: false,
                    updateMaskFields: nil
                )
            ])
        }
    }

    func deleteNote(id: String) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let safeId = sanitizedDocId(id, fallbackPrefix: "note")
        let docPath = "users/\(uid)/notes/\(safeId)"
        do {
            try await commitWrites([
                ["delete": fullDocName(docPath)]
            ])
        } catch let FirebaseSyncError.httpError(code, _) where code == 404 {
            return
        }
    }

    func saveSettings(_ settings: WorkspaceSettings) async throws {
        guard let session else { throw FirebaseSyncError.notSignedIn }
        let uid = session.uid
        let updateFields: [String: Any] = [
            "whatsapp1Label": ["stringValue": String(settings.whatsapp1Label.prefix(60))],
            "whatsapp2Label": ["stringValue": String(settings.whatsapp2Label.prefix(60))],
            "whatsapp3Label": ["stringValue": String(settings.whatsapp3Label.prefix(60))],
            "whatsapp1Color": ["stringValue": settings.whatsapp1Color.rawValue],
            "whatsapp2Color": ["stringValue": settings.whatsapp2Color.rawValue],
            "whatsapp3Color": ["stringValue": settings.whatsapp3Color.rawValue],
            "whatsapp1Dnd": ["booleanValue": settings.whatsapp1Dnd],
            "whatsapp2Dnd": ["booleanValue": settings.whatsapp2Dnd],
            "whatsapp3Dnd": ["booleanValue": settings.whatsapp3Dnd]
        ]
        do {
            try await commitWrites([
                makeWrite(
                    docPath: "users/\(uid)/settings/workspace",
                    fields: updateFields,
                    serverTimestampFields: ["updatedAt"],
                    existsPrecondition: true,
                    updateMaskFields: [
                        "whatsapp1Label", "whatsapp2Label", "whatsapp3Label",
                        "whatsapp1Color", "whatsapp2Color", "whatsapp3Color",
                        "whatsapp1Dnd", "whatsapp2Dnd", "whatsapp3Dnd"
                    ]
                )
            ])
        } catch let FirebaseSyncError.httpError(code, _) where code == 404 || code == 400 {
            try await ensureUserBootstrap(settings: settings)
        }
    }

    // MARK: - Low-level REST helpers

    private func sanitizedDocId(_ raw: String, fallbackPrefix: String = "qr") -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        let filtered = String(raw.unicodeScalars.filter { allowed.contains($0) }.prefix(128))
        return filtered.isEmpty ? "\(fallbackPrefix)_\(Int(Date().timeIntervalSince1970 * 1000))" : filtered
    }

    private func runOwnerFilteredQuery(parentPath: String, collectionId: String, uid: String) async throws -> [[String: Any]] {
        let token = try await validIdToken()
        let url = URL(string: "\(baseDocumentsURL)/\(parentPath):runQuery")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let queryPayload: [String: Any] = [
            "structuredQuery": [
                "from": [
                    ["collectionId": collectionId]
                ],
                "where": [
                    "fieldFilter": [
                        "field": ["fieldPath": "ownerId"],
                        "op": "EQUAL",
                        "value": ["stringValue": uid]
                    ]
                ]
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: queryPayload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { return [] }
        if http.statusCode == 404 { return [] }
        guard (200...299).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? ""
            throw FirebaseSyncError.httpError(http.statusCode, msg)
        }
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { $0["document"] as? [String: Any] }
    }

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

    // MARK: - Field Decoders

    private func stringField(_ fields: [String: Any], _ key: String, default fallback: String = "") -> String {
        (fields[key] as? [String: Any])?["stringValue"] as? String ?? fallback
    }

    private func booleanField(_ fields: [String: Any], _ key: String, default fallback: Bool = false) -> Bool {
        (fields[key] as? [String: Any])?["booleanValue"] as? Bool ?? fallback
    }

    private func integerField(_ fields: [String: Any], _ key: String, default fallback: Int64 = 0) -> Int64 {
        if let raw = (fields[key] as? [String: Any])?["integerValue"] as? String, let parsed = Int64(raw) {
            return parsed
        }
        if let num = (fields[key] as? [String: Any])?["integerValue"] as? Int64 {
            return num
        }
        return fallback
    }

    private func timestampField(_ fields: [String: Any], _ key: String) -> Date? {
        guard let raw = (fields[key] as? [String: Any])?["timestampValue"] as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: raw) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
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
        addQuery[kSecAttrLabel as String] = "WhatsApp + Firebase Sync Session"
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

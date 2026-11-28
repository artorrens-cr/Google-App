import Foundation
import SwiftUI
import Security
import LocalAuthentication
import AppKit
import UniformTypeIdentifiers

struct SafariSavedCredential: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var host: String
    var urlString: String
    var username: String
    var updatedAt: Date

    var displaySite: String {
        host.isEmpty ? urlString : host
    }
}

struct SafariPendingPasswordSave: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let urlString: String
    let host: String
    let username: String
    let password: String
    let isUpdate: Bool
}

@MainActor
final class SafariPasswordVault: ObservableObject {
    @Published private(set) var credentials: [SafariSavedCredential] = []

    private let metadataDefaultsKey = "organiza_safari_password_entries_v1"
    private let keychainService = "com.personal.organiza.browser.passwords"

    init() {
        loadMetadata()
    }

    func matchingCredentials(for urlString: String) -> [SafariSavedCredential] {
        let pageHost = Self.normalizeHost(from: urlString)
        guard !pageHost.isEmpty else { return [] }
        return credentials.filter { cred in
            let credHost = cred.host.lowercased()
            guard !credHost.isEmpty else { return false }
            return credHost == pageHost
                || pageHost.hasSuffix("." + credHost)
                || credHost.hasSuffix("." + pageHost)
        }
    }

    func hasExactCredential(urlString: String, username: String, password: String) -> Bool {
        let host = Self.normalizeHost(from: urlString)
        let userLower = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !host.isEmpty, !userLower.isEmpty else { return false }
        guard let existing = credentials.first(where: {
            $0.host == host && $0.username.lowercased() == userLower
        }) else {
            return false
        }
        return readPasswordFromKeychain(for: existing.id) == password
    }

    func hasMatchingUsername(urlString: String, username: String) -> Bool {
        let host = Self.normalizeHost(from: urlString)
        let userLower = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !host.isEmpty, !userLower.isEmpty else { return false }
        return credentials.contains {
            $0.host == host && $0.username.lowercased() == userLower
        }
    }

    @discardableResult
    func upsertCredential(title: String, urlString: String, username: String, password: String) -> Bool {
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty, !password.isEmpty else { return false }

        let resolvedURL = Self.ensureURLScheme(urlString)
        let host = Self.normalizeHost(from: resolvedURL)
        guard !host.isEmpty else { return false }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? host : String(cleanTitle.prefix(80))

        if let index = credentials.firstIndex(where: {
            $0.host == host && $0.username.lowercased() == cleanUser.lowercased()
        }) {
            let existingID = credentials[index].id
            guard writePasswordToKeychain(password, for: existingID, label: "Organiza (\(finalTitle))") else { return false }
            credentials[index].title = finalTitle
            credentials[index].urlString = resolvedURL
            credentials[index].username = cleanUser
            credentials[index].updatedAt = Date()
            let updated = credentials.remove(at: index)
            credentials.insert(updated, at: 0)
            saveMetadata()
            return true
        }

        let newID = UUID()
        guard writePasswordToKeychain(password, for: newID, label: "Organiza (\(finalTitle))") else { return false }
        let entry = SafariSavedCredential(
            id: newID,
            title: finalTitle,
            host: host,
            urlString: resolvedURL,
            username: cleanUser,
            updatedAt: Date()
        )
        credentials.insert(entry, at: 0)
        saveMetadata()
        return true
    }

    func deleteCredential(_ id: UUID) {
        deletePasswordFromKeychain(for: id)
        credentials.removeAll { $0.id == id }
        saveMetadata()
    }

    func clearAllCredentials() {
        for cred in credentials {
            deletePasswordFromKeychain(for: cred.id)
        }
        credentials.removeAll()
        saveMetadata()
    }

    func readPassword(for id: UUID) -> String? {
        readPasswordFromKeychain(for: id)
    }

    func authenticateUser(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancelar"
        var error: NSError?

        let policy: LAPolicy = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics

        guard context.canEvaluatePolicy(policy, error: &error) else {
            return true
        }

        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(policy, localizedReason: reason) { success, _ in
                Task { @MainActor in
                    continuation.resume(returning: success)
                }
            }
        }
    }

    // MARK: - Safari / Chrome CSV Import & Export

    func importPasswordsCSVWithPanel(completion: @escaping (String) -> Void = { _ in }) {
        let panel = NSOpenPanel()
        panel.title = "Importar contraseñas"
        panel.message = "Selecciona un archivo .csv exportado desde Safari, Contraseñas de macOS o Chrome."
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let data = try Data(contentsOf: url)
                    guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                        completion("No se pudo decodificar el archivo CSV")
                        return
                    }
                    let imported = self.importPasswords(fromCSV: text)
                    if imported.totalFound == 0 {
                        completion("No se encontraron contraseñas válidas en el CSV")
                    } else if imported.addedOrUpdated == 0 {
                        completion("No hubo cambios que importar")
                    } else if imported.addedOrUpdated == 1 {
                        completion("1 contraseña guardada en el Llavero")
                    } else {
                        completion("\(imported.addedOrUpdated) contraseñas guardadas en el Llavero")
                    }
                } catch {
                    completion("No se pudo leer el archivo CSV")
                }
            }
        }
    }

    func exportPasswordsCSVWithPanel(completion: @escaping (String) -> Void = { _ in }) {
        guard !credentials.isEmpty else {
            completion("No hay contraseñas para exportar")
            return
        }
        Task { @MainActor in
            let verified = await authenticateUser(reason: "Autoriza exportar tus contraseñas guardadas")
            guard verified else {
                completion("Exportación cancelada")
                return
            }

            let panel = NSSavePanel()
            panel.title = "Exportar contraseñas"
            panel.message = "Guarda tus contraseñas en formato CSV compatible con Safari y Chrome."
            panel.allowedContentTypes = [.commaSeparatedText]
            panel.nameFieldStringValue = "Contrasenas Organiza.csv"

            NSApp.activate(ignoringOtherApps: true)
            panel.begin { [weak self] response in
                guard let self, response == .OK, let url = panel.url else { return }
                Task { @MainActor in
                    do {
                        let csv = self.buildExportCSV()
                        try csv.write(to: url, atomically: true, encoding: .utf8)
                        let count = self.credentials.count
                        completion(count == 1 ? "1 contraseña exportada" : "\(count) contraseñas exportadas")
                    } catch {
                        completion("No se pudo guardar el archivo CSV")
                    }
                }
            }
        }
    }

    private func importPasswords(fromCSV text: String) -> (totalFound: Int, addedOrUpdated: Int) {
        let rows = Self.parseCSV(text)
        guard rows.count >= 2 else { return (0, 0) }

        let headers = rows[0].map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
                .folding(options: .diacriticInsensitive, locale: .current)
        }

        let titleIdx = headers.firstIndex { $0 == "title" || $0 == "name" || $0 == "titulo" || $0 == "nombre" }
        let urlIdx = headers.firstIndex { $0 == "url" || $0 == "website" || $0 == "sitio web" || $0 == "origen" }
        let userIdx = headers.firstIndex { $0 == "username" || $0 == "user" || $0 == "usuario" || $0 == "nombre de usuario" }
        let passIdx = headers.firstIndex { $0 == "password" || $0 == "contrasena" || $0 == "clave" }

        guard let uIdx = urlIdx, let nIdx = userIdx, let pIdx = passIdx else {
            return (0, 0)
        }

        var totalFound = 0
        var savedCount = 0

        for row in rows.dropFirst() {
            let maxIdx = max(uIdx, max(nIdx, pIdx))
            guard row.count > maxIdx else { continue }

            let rawURL = row[uIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            let username = row[nIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            let password = row[pIdx]
            let rawTitle = titleIdx.flatMap { $0 < row.count ? row[$0] : nil } ?? ""

            guard !rawURL.isEmpty, !username.isEmpty, !password.isEmpty else { continue }
            totalFound += 1

            if upsertCredential(title: rawTitle, urlString: rawURL, username: username, password: password) {
                savedCount += 1
            }
        }

        return (totalFound, savedCount)
    }

    private func buildExportCSV() -> String {
        var lines: [String] = ["Title,URL,Username,Password"]
        for cred in credentials {
            let password = readPasswordFromKeychain(for: cred.id) ?? ""
            let row = [
                Self.escapeCSV(cred.title),
                Self.escapeCSV(cred.urlString),
                Self.escapeCSV(cred.username),
                Self.escapeCSV(password)
            ].joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Keychain Storage

    private func writePasswordToKeychain(_ password: String, for id: UUID, label: String) -> Bool {
        guard let data = password.data(using: .utf8) else { return false }
        let account = id.uuidString

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account
        ]

        let existingStatus = SecItemCopyMatching(query as CFDictionary, nil)
        if existingStatus == errSecSuccess {
            let attributesToUpdate: [String: Any] = [
                kSecValueData as String: data,
                kSecAttrLabel as String: label
            ]
            return SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary) == errSecSuccess
        } else {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrLabel as String] = label
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }
    }

    private func readPasswordFromKeychain(for id: UUID) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: id.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func deletePasswordFromKeychain(for id: UUID) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: id.uuidString
        ]
        SecItemDelete(query as CFDictionary)
    }

    // MARK: - Metadata Persistence & Helpers

    private func loadMetadata() {
        if let data = UserDefaults.standard.data(forKey: metadataDefaultsKey),
           let decoded = try? JSONDecoder().decode([SafariSavedCredential].self, from: data) {
            credentials = decoded
        }
    }

    private func saveMetadata() {
        if let data = try? JSONEncoder().encode(credentials) {
            UserDefaults.standard.set(data, forKey: metadataDefaultsKey)
        }
    }

    static func ensureURLScheme(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            return trimmed
        }
        return "https://" + trimmed
    }

    static func normalizeHost(from rawURL: String) -> String {
        let withScheme = ensureURLScheme(rawURL)
        guard let url = URL(string: withScheme), let host = url.host?.lowercased() else {
            return ""
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func escapeCSV(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        if escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") || escaped.contains("\r") {
            return "\"\(escaped)\""
        }
        return escaped
    }

    private static func parseCSV(_ input: String) -> [[String]] {
        var text = input
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }

        let firstLine = text.split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: { $0 == "\n" || $0 == "\r" }).first ?? Substring(text)
        let delimiter: Character = (!firstLine.contains(",") && firstLine.contains(";")) ? ";" : ","

        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        var i = text.startIndex
        while i < text.endIndex {
            let ch = text[i]
            if inQuotes {
                if ch == "\"" {
                    let next = text.index(after: i)
                    if next < text.endIndex && text[next] == "\"" {
                        currentField.append("\"")
                        i = next
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" {
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\r" {
                    let next = text.index(after: i)
                    if next < text.endIndex && text[next] == "\n" {
                        i = next
                    }
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else if ch == "\n" {
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            i = text.index(after: i)
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }
}

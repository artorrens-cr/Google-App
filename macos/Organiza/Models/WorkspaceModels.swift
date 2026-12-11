import Foundation
import SwiftUI

enum OrganizaTheme {
    // Authentic macOS Dark Mode neutral graphite/charcoal palette
    static let canvasBg = Color(red: 0.086, green: 0.090, blue: 0.102)      // #16171A (macOS window canvas)
    static let surfaceBg = Color(red: 0.114, green: 0.122, blue: 0.137)     // #1D1F23 (sidebar / panel surface)
    static let elevatedBg = Color(red: 0.165, green: 0.176, blue: 0.200)    // #2A2D33 (hover / active control)
    static let border = Color.white.opacity(0.08)                            // macOS hairline separator
    static let borderStrong = Color.white.opacity(0.16)                      // macOS active control stroke
    static let primaryBlue = Color(red: 0.039, green: 0.518, blue: 1.000)   // #0A84FF (macOS systemBlue)
    static let whatsappGreen = Color(red: 0.145, green: 0.827, blue: 0.400) // #25D366
    static let textPrimary = Color(red: 0.961, green: 0.961, blue: 0.969)   // #F5F5F7 (macOS label)
    static let textSecondary = Color(red: 0.596, green: 0.596, blue: 0.624) // #98989F (macOS secondaryLabel)
}

enum AccountColorKey: String, CaseIterable, Codable, Identifiable {
    case green
    case blue
    case amber
    case purple
    case rose
    case cyan

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .green: return "Verde"
        case .blue: return "Azul"
        case .amber: return "Ámbar"
        case .purple: return "Morado"
        case .rose: return "Rosa"
        case .cyan: return "Turquesa"
        }
    }

    var accentColor: Color {
        switch self {
        case .green: return Color(red: 0.145, green: 0.827, blue: 0.400)
        case .blue: return Color(red: 0.039, green: 0.518, blue: 1.000)
        case .amber: return Color(red: 1.000, green: 0.624, blue: 0.039)
        case .purple: return Color(red: 0.749, green: 0.353, blue: 0.949)
        case .rose: return Color(red: 1.000, green: 0.216, blue: 0.373)
        case .cyan: return Color(red: 0.196, green: 0.678, blue: 0.902)
        }
    }

    var topColor: Color {
        switch self {
        case .green: return Color(red: 0.247, green: 0.875, blue: 0.475)
        case .blue: return Color(red: 0.247, green: 0.725, blue: 1.000)
        case .amber: return Color(red: 1.000, green: 0.702, blue: 0.251)
        case .purple: return Color(red: 0.820, green: 0.498, blue: 0.976)
        case .rose: return Color(red: 1.000, green: 0.392, blue: 0.510)
        case .cyan: return Color(red: 0.392, green: 0.824, blue: 1.000)
        }
    }

    var bottomColor: Color {
        switch self {
        case .green: return Color(red: 0.075, green: 0.651, blue: 0.290)
        case .blue: return Color(red: 0.039, green: 0.455, blue: 0.902)
        case .amber: return Color(red: 0.878, green: 0.478, blue: 0.000)
        case .purple: return Color(red: 0.557, green: 0.196, blue: 0.788)
        case .rose: return Color(red: 0.839, green: 0.122, blue: 0.271)
        case .cyan: return Color(red: 0.059, green: 0.533, blue: 0.761)
        }
    }
}

enum SidebarTab: String, CaseIterable, Identifiable, Codable {
    case whatsapp1
    case whatsapp2
    case whatsapp3

    var id: String { rawValue }

    static var mainBarTabs: [SidebarTab] {
        [.whatsapp1, .whatsapp2, .whatsapp3]
    }

    var defaultTitle: String {
        switch self {
        case .whatsapp1: return "WhatsApp 1"
        case .whatsapp2: return "WhatsApp 2"
        case .whatsapp3: return "WhatsApp 3"
        }
    }

    var defaultColor: AccountColorKey {
        switch self {
        case .whatsapp1: return .green
        case .whatsapp2: return .blue
        case .whatsapp3: return .amber
        }
    }

    var systemImage: String {
        "message.fill"
    }

    var whatsappIndex: String? {
        switch self {
        case .whatsapp1: return "1"
        case .whatsapp2: return "2"
        case .whatsapp3: return "3"
        }
    }

    var isWebTab: Bool {
        true
    }

    var usesHostedWebViews: Bool {
        true
    }

    var supportsUnreadBadge: Bool {
        true
    }
}

enum MacLinkOpenBehavior: String, CaseIterable, Codable, Identifiable {
    case ask
    case active
    case whatsapp1
    case whatsapp2
    case whatsapp3

    var id: String { rawValue }

    func displayName(using settings: WorkspaceSettings) -> String {
        switch self {
        case .ask: return "Preguntar con qué cuenta abrir"
        case .active: return "Cuenta activa actual"
        case .whatsapp1: return "Siempre en \(settings.whatsapp1Label)"
        case .whatsapp2: return "Siempre en \(settings.whatsapp2Label)"
        case .whatsapp3: return "Siempre en \(settings.whatsapp3Label)"
        }
    }

    var fixedTab: SidebarTab? {
        switch self {
        case .whatsapp1: return .whatsapp1
        case .whatsapp2: return .whatsapp2
        case .whatsapp3: return .whatsapp3
        case .ask, .active: return nil
        }
    }
}

struct WorkspaceSettings: Codable, Equatable {
    var whatsapp1Label: String
    var whatsapp2Label: String
    var whatsapp3Label: String
    var whatsapp1Color: AccountColorKey
    var whatsapp2Color: AccountColorKey
    var whatsapp3Color: AccountColorKey
    var whatsapp1Dnd: Bool
    var whatsapp2Dnd: Bool
    var whatsapp3Dnd: Bool
    var linkOpenBehavior: MacLinkOpenBehavior

    init(
        whatsapp1Label: String = "WhatsApp 1",
        whatsapp2Label: String = "WhatsApp 2",
        whatsapp3Label: String = "WhatsApp 3",
        whatsapp1Color: AccountColorKey = .green,
        whatsapp2Color: AccountColorKey = .blue,
        whatsapp3Color: AccountColorKey = .amber,
        whatsapp1Dnd: Bool = false,
        whatsapp2Dnd: Bool = false,
        whatsapp3Dnd: Bool = false,
        linkOpenBehavior: MacLinkOpenBehavior = .ask
    ) {
        self.whatsapp1Label = whatsapp1Label
        self.whatsapp2Label = whatsapp2Label
        self.whatsapp3Label = whatsapp3Label
        self.whatsapp1Color = whatsapp1Color
        self.whatsapp2Color = whatsapp2Color
        self.whatsapp3Color = whatsapp3Color
        self.whatsapp1Dnd = whatsapp1Dnd
        self.whatsapp2Dnd = whatsapp2Dnd
        self.whatsapp3Dnd = whatsapp3Dnd
        self.linkOpenBehavior = linkOpenBehavior
    }

    enum CodingKeys: String, CodingKey {
        case whatsapp1Label, whatsapp2Label, whatsapp3Label
        case whatsapp1Color, whatsapp2Color, whatsapp3Color
        case whatsapp1Dnd, whatsapp2Dnd, whatsapp3Dnd
        case linkOpenBehavior
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        whatsapp1Label = try c.decodeIfPresent(String.self, forKey: .whatsapp1Label) ?? "WhatsApp 1"
        whatsapp2Label = try c.decodeIfPresent(String.self, forKey: .whatsapp2Label) ?? "WhatsApp 2"
        whatsapp3Label = try c.decodeIfPresent(String.self, forKey: .whatsapp3Label) ?? "WhatsApp 3"
        whatsapp1Color = try c.decodeIfPresent(AccountColorKey.self, forKey: .whatsapp1Color) ?? .green
        whatsapp2Color = try c.decodeIfPresent(AccountColorKey.self, forKey: .whatsapp2Color) ?? .blue
        whatsapp3Color = try c.decodeIfPresent(AccountColorKey.self, forKey: .whatsapp3Color) ?? .amber
        whatsapp1Dnd = try c.decodeIfPresent(Bool.self, forKey: .whatsapp1Dnd) ?? false
        whatsapp2Dnd = try c.decodeIfPresent(Bool.self, forKey: .whatsapp2Dnd) ?? false
        whatsapp3Dnd = try c.decodeIfPresent(Bool.self, forKey: .whatsapp3Dnd) ?? false
        linkOpenBehavior = try c.decodeIfPresent(MacLinkOpenBehavior.self, forKey: .linkOpenBehavior) ?? .ask
    }

    static let defaults = WorkspaceSettings(
        whatsapp1Label: "WhatsApp 1",
        whatsapp2Label: "WhatsApp 2",
        whatsapp3Label: "WhatsApp 3",
        whatsapp1Color: .green,
        whatsapp2Color: .blue,
        whatsapp3Color: .amber,
        whatsapp1Dnd: false,
        whatsapp2Dnd: false,
        whatsapp3Dnd: false,
        linkOpenBehavior: .ask
    )
}

struct DownloadHistoryItem: Identifiable, Codable, Equatable {
    var id: String
    var tab: SidebarTab
    var filename: String
    var filePath: String
    var fileSizeBytes: Int64
    var downloadedAt: Date

    var fileURL: URL {
        URL(fileURLWithPath: filePath)
    }

    var fileExists: Bool {
        FileManager.default.fileExists(atPath: filePath)
    }

    var formattedSize: String {
        guard fileSizeBytes > 0 else { return "Archivo" }
        return ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }
}

enum QuickReplyScope: String, CaseIterable, Codable, Identifiable {
    case all
    case whatsapp1
    case whatsapp2
    case whatsapp3

    var id: String { rawValue }

    func applies(to tab: SidebarTab) -> Bool {
        switch self {
        case .all: return true
        case .whatsapp1: return tab == .whatsapp1
        case .whatsapp2: return tab == .whatsapp2
        case .whatsapp3: return tab == .whatsapp3
        }
    }

    func displayName(using settings: WorkspaceSettings) -> String {
        switch self {
        case .all: return "Todas las cuentas"
        case .whatsapp1: return settings.whatsapp1Label
        case .whatsapp2: return settings.whatsapp2Label
        case .whatsapp3: return settings.whatsapp3Label
        }
    }
}

struct QuickReplyTemplate: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var body: String
    var scope: QuickReplyScope
    var updatedAt: Date

    init(
        id: String = "qr_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))",
        title: String,
        body: String,
        scope: QuickReplyScope = .all,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.scope = scope
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, body, scope, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "qr_\(UUID().uuidString.prefix(10))"
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Plantilla"
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        scope = try c.decodeIfPresent(QuickReplyScope.self, forKey: .scope) ?? .all
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    static let defaults: [QuickReplyTemplate] = [
        QuickReplyTemplate(
            id: "qr_saludo_inicial",
            title: "Saludo inicial",
            body: "¡Hola! Gracias por comunicarte con nosotros. ¿En qué podemos ayudarte hoy?",
            scope: .all
        ),
        QuickReplyTemplate(
            id: "qr_horario",
            title: "Horario de atención",
            body: "Nuestro horario de atención es de lunes a viernes de 8:00 a.m. a 5:30 p.m.",
            scope: .all
        ),
        QuickReplyTemplate(
            id: "qr_confirmacion",
            title: "Confirmación de recibido",
            body: "Recibido, muchas gracias. Lo estamos revisando y te confirmamos a la brevedad.",
            scope: .all
        )
    ]
}

struct WorkspaceSnapshot: Codable {
    var settings: WorkspaceSettings
    var quickReplies: [QuickReplyTemplate]?

    init(settings: WorkspaceSettings, quickReplies: [QuickReplyTemplate]? = nil) {
        self.settings = settings
        self.quickReplies = quickReplies
    }

    enum CodingKeys: String, CodingKey {
        case settings, quickReplies
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        settings = try c.decodeIfPresent(WorkspaceSettings.self, forKey: .settings) ?? .defaults
        quickReplies = try c.decodeIfPresent([QuickReplyTemplate].self, forKey: .quickReplies)
    }
}

struct WebPreloadPreferences: Codable, Equatable {
    var preloadTabs: [SidebarTab]
    var autoSuspendMinutes: Int

    init(preloadTabs: [SidebarTab], autoSuspendMinutes: Int) {
        self.preloadTabs = preloadTabs
        self.autoSuspendMinutes = autoSuspendMinutes
    }

    enum CodingKeys: String, CodingKey {
        case preloadTabs, autoSuspendMinutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawTabs = try c.decodeIfPresent([String].self, forKey: .preloadTabs) ?? []
        preloadTabs = rawTabs.compactMap { SidebarTab(rawValue: $0) }
        autoSuspendMinutes = try c.decodeIfPresent(Int.self, forKey: .autoSuspendMinutes) ?? 0
    }

    static let defaults = WebPreloadPreferences(
        preloadTabs: [.whatsapp1, .whatsapp2, .whatsapp3],
        autoSuspendMinutes: 0
    )

    static let configurableTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]
}

struct GlobalChatSearchHit: Identifiable, Equatable {
    let id: String
    let tab: SidebarTab
    let chatTitle: String
    let snippet: String
    let timeLabel: String
    let unreadCount: Int
}

struct WhatsAppDeepLink: Identifiable, Equatable {
    let id = UUID()
    let rawURL: String
    let phone: String
    let text: String
    let directWebURL: String?

    var formattedPhone: String {
        phone.isEmpty ? "" : "+\(phone)"
    }

    var targetWebURL: String {
        if let directWebURL, !directWebURL.isEmpty {
            return directWebURL
        }
        var components = URLComponents(string: "https://web.whatsapp.com/send")!
        var items: [URLQueryItem] = []
        if !phone.isEmpty {
            items.append(URLQueryItem(name: "phone", value: phone))
        }
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedText.isEmpty {
            items.append(URLQueryItem(name: "text", value: trimmedText))
        }
        components.queryItems = items.isEmpty ? nil : items
        return components.url?.absoluteString ?? "https://web.whatsapp.com"
    }

    static func parse(string rawString: String) -> WhatsAppDeepLink? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized: String = {
            let lower = trimmed.lowercased()
            if lower.hasPrefix("wa.me/") || lower.hasPrefix("www.wa.me/") || lower.hasPrefix("api.whatsapp.com/") || lower.hasPrefix("web.whatsapp.com/") {
                return "https://" + trimmed
            }
            return trimmed
        }()
        guard let url = URL(string: normalized) else { return nil }
        return parse(url)
    }

    static func parse(_ url: URL) -> WhatsAppDeepLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let scheme = (components.scheme ?? "").lowercased()
        let host = (components.host ?? "").lowercased()
        let queryItems = components.queryItems ?? []

        func queryValue(_ name: String) -> String {
            queryItems.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value ?? ""
        }

        let queryPhone = queryValue("phone").filter(\.isNumber)
        let queryText = queryValue("text")

        // Custom / system WhatsApp URI schemes: whatsapp://, whatsappplus://, organiza://
        if scheme == "whatsapp" || scheme == "whatsappplus" || scheme == "organiza" {
            let action = host
            let pathDigits = components.path.filter(\.isNumber)
            let resolvedPhone = !queryPhone.isEmpty ? queryPhone : pathDigits
            if action == "send" || action.isEmpty || !resolvedPhone.isEmpty || !queryText.isEmpty {
                if resolvedPhone.isEmpty && queryText.isEmpty {
                    // Bare whatsapp:// URL -> just activate/focus without redirecting away from active chats
                    return nil
                }
                return WhatsAppDeepLink(
                    rawURL: url.absoluteString,
                    phone: resolvedPhone,
                    text: queryText,
                    directWebURL: nil
                )
            }
            return nil
        }

        guard scheme == "http" || scheme == "https" else {
            return nil
        }

        // wa.me/<phone> or wa.me/message/<code...> or wa.me/qr/<code...>
        if host == "wa.me" || host == "www.wa.me" {
            let pathSegments = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
            if let first = pathSegments.first {
                let lowerFirst = first.lowercased()
                if lowerFirst == "message" || lowerFirst == "qr" || lowerFirst == "c" {
                    let suffix = pathSegments.joined(separator: "/")
                    var webComponents = URLComponents(string: "https://web.whatsapp.com/\(suffix)")
                    webComponents?.queryItems = components.queryItems
                    return WhatsAppDeepLink(
                        rawURL: url.absoluteString,
                        phone: "",
                        text: queryText,
                        directWebURL: webComponents?.url?.absoluteString ?? url.absoluteString
                    )
                }
                if lowerFirst == "send" {
                    return WhatsAppDeepLink(
                        rawURL: url.absoluteString,
                        phone: queryPhone,
                        text: queryText,
                        directWebURL: nil
                    )
                }
                let digits = first.filter(\.isNumber)
                if digits.count >= 6 {
                    return WhatsAppDeepLink(
                        rawURL: url.absoluteString,
                        phone: digits,
                        text: queryText,
                        directWebURL: nil
                    )
                }
            }
            if !queryPhone.isEmpty || !queryText.isEmpty {
                return WhatsAppDeepLink(
                    rawURL: url.absoluteString,
                    phone: queryPhone,
                    text: queryText,
                    directWebURL: nil
                )
            }
            return nil
        }

        // api.whatsapp.com/send or web.whatsapp.com/send
        if host == "api.whatsapp.com" || host == "web.whatsapp.com" {
            let lowerPath = url.path.lowercased()
            if lowerPath.hasPrefix("/send") && (!queryPhone.isEmpty || !queryText.isEmpty) {
                return WhatsAppDeepLink(
                    rawURL: url.absoluteString,
                    phone: queryPhone,
                    text: queryText,
                    directWebURL: nil
                )
            }
            if host == "api.whatsapp.com" && (lowerPath.hasPrefix("/message") || lowerPath.hasPrefix("/qr")) {
                var webComponents = URLComponents(string: "https://web.whatsapp.com\(url.path)")
                webComponents?.queryItems = components.queryItems
                return WhatsAppDeepLink(
                    rawURL: url.absoluteString,
                    phone: "",
                    text: queryText,
                    directWebURL: webComponents?.url?.absoluteString
                )
            }
        }

        return nil
    }
}

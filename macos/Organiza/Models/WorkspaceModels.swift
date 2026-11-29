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
    static let musicRed = Color(red: 0.937, green: 0.137, blue: 0.157)      // #EF2328 (YouTube Music red)
    static let textPrimary = Color(red: 0.961, green: 0.961, blue: 0.969)   // #F5F5F7 (macOS label)
    static let textSecondary = Color(red: 0.596, green: 0.596, blue: 0.624) // #98989F (macOS secondaryLabel)
}

enum WindowRole: Equatable {
    case primary
    case secondary
}

enum SidebarTab: String, CaseIterable, Identifiable, Codable {
    case tasks
    case notes
    case maintenance
    case browser
    case mail
    case odoo
    case teams
    case whatsapp1
    case whatsapp2
    case whatsapp3
    case youtubeMusic

    var id: String { rawValue }

    static var mainBarTabs: [SidebarTab] {
        [.tasks, .notes, .maintenance, .browser, .mail, .odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3]
    }

    var defaultTitle: String {
        switch self {
        case .tasks: return "Tareas"
        case .notes: return "Notas"
        case .maintenance: return "Mantenimiento"
        case .browser: return "Navegador"
        case .mail: return "Correo"
        case .odoo: return "Odoo"
        case .teams: return "Teams"
        case .whatsapp1: return "WhatsApp 1"
        case .whatsapp2: return "WhatsApp 2"
        case .whatsapp3: return "WhatsApp 3"
        case .youtubeMusic: return "YouTube Music"
        }
    }

    var systemImage: String {
        switch self {
        case .tasks: return "checklist"
        case .notes: return "note.text"
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .browser: return "safari.fill"
        case .mail: return "envelope.fill"
        case .odoo: return "building.2.fill"
        case .teams: return "video.fill"
        case .whatsapp1, .whatsapp2, .whatsapp3: return "message.fill"
        case .youtubeMusic: return "music.note"
        }
    }

    var whatsappIndex: String? {
        switch self {
        case .whatsapp1: return "1"
        case .whatsapp2: return "2"
        case .whatsapp3: return "3"
        default: return nil
        }
    }

    var isWebTab: Bool {
        switch self {
        case .odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3, .youtubeMusic:
            return true
        case .tasks, .notes, .maintenance, .browser, .mail:
            return false
        }
    }

    var usesHostedWebViews: Bool {
        isWebTab || self == .mail || self == .browser
    }

    var supportsUnreadBadge: Bool {
        switch self {
        case .mail, .teams, .whatsapp1, .whatsapp2, .whatsapp3:
            return true
        default:
            return false
        }
    }
}

enum MailAccount: String, CaseIterable, Identifiable, Codable {
    case gmail
    case outlookPersonal
    case microsoft365
    case icloud
    case hostinger

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gmail: return "Gmail"
        case .outlookPersonal: return "Outlook personal"
        case .microsoft365: return "Microsoft 365"
        case .icloud: return "iCloud Mail"
        case .hostinger: return "Hostinger"
        }
    }

    var subtitle: String {
        switch self {
        case .gmail: return "mail.google.com"
        case .outlookPersonal: return "outlook.live.com"
        case .microsoft365: return "outlook.office.com"
        case .icloud: return "icloud.com/mail"
        case .hostinger: return "Webmail corporativo"
        }
    }

    var defaultURL: String {
        switch self {
        case .gmail: return "https://mail.google.com"
        case .outlookPersonal: return "https://outlook.live.com/mail/"
        case .microsoft365: return "https://outlook.office.com/mail/"
        case .icloud: return "https://www.icloud.com/mail"
        case .hostinger: return "https://mail.hostinger.com"
        }
    }

    var sessionUUID: UUID {
        switch self {
        case .gmail: return UUID(uuidString: "B0000001-0000-0000-0000-000000000001")!
        case .outlookPersonal: return UUID(uuidString: "B0000001-0000-0000-0000-000000000002")!
        case .microsoft365: return UUID(uuidString: "B0000001-0000-0000-0000-000000000003")!
        case .icloud: return UUID(uuidString: "B0000001-0000-0000-0000-000000000004")!
        case .hostinger: return UUID(uuidString: "B0000001-0000-0000-0000-000000000005")!
        }
    }

    static var defaultOrder: [MailAccount] {
        [.gmail, .outlookPersonal, .microsoft365, .icloud, .hostinger]
    }
}

enum MailIconMode: String, CaseIterable, Codable, Identifiable {
    case brand
    case symbol
    case monogram
    case image

    var id: String { rawValue }

    var label: String {
        switch self {
        case .brand: return "Original"
        case .symbol: return "Símbolo"
        case .monogram: return "Texto / Emoji"
        case .image: return "Imagen"
        }
    }
}

enum MailIconColorPreset: String, CaseIterable, Codable, Identifiable {
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case emerald
    case teal
    case graphite
    case white

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blue: return "Azul"
        case .indigo: return "Índigo"
        case .purple: return "Púrpura"
        case .pink: return "Rosa"
        case .red: return "Rojo"
        case .orange: return "Naranja"
        case .emerald: return "Verde"
        case .teal: return "Turquesa"
        case .graphite: return "Grafito"
        case .white: return "Blanco"
        }
    }

    var topColor: Color {
        switch self {
        case .blue: return Color(red: 0.247, green: 0.729, blue: 1.000)
        case .indigo: return Color(red: 0.451, green: 0.478, blue: 0.945)
        case .purple: return Color(red: 0.620, green: 0.388, blue: 1.000)
        case .pink: return Color(red: 1.000, green: 0.271, blue: 0.431)
        case .red: return Color(red: 1.000, green: 0.329, blue: 0.286)
        case .orange: return Color(red: 1.000, green: 0.624, blue: 0.039)
        case .emerald: return Color(red: 0.247, green: 0.875, blue: 0.475)
        case .teal: return Color(red: 0.251, green: 0.820, blue: 0.788)
        case .graphite: return Color(red: 0.278, green: 0.298, blue: 0.337)
        case .white: return Color.white
        }
    }

    var bottomColor: Color {
        switch self {
        case .blue: return Color(red: 0.039, green: 0.518, blue: 1.000)
        case .indigo: return Color(red: 0.278, green: 0.255, blue: 0.765)
        case .purple: return Color(red: 0.427, green: 0.157, blue: 0.851)
        case .pink: return Color(red: 0.820, green: 0.094, blue: 0.286)
        case .red: return Color(red: 0.851, green: 0.176, blue: 0.125)
        case .orange: return Color(red: 0.878, green: 0.353, blue: 0.047)
        case .emerald: return Color(red: 0.075, green: 0.651, blue: 0.290)
        case .teal: return Color(red: 0.055, green: 0.580, blue: 0.549)
        case .graphite: return Color(red: 0.153, green: 0.165, blue: 0.188)
        case .white: return Color(red: 0.925, green: 0.937, blue: 0.957)
        }
    }

    var foregroundColor: Color {
        self == .white ? Color(red: 0.114, green: 0.122, blue: 0.137) : .white
    }
}

struct MailAccountCustomization: Codable, Equatable {
    var mode: MailIconMode = .brand
    var symbolName: String = "envelope.fill"
    var monogram: String = ""
    var colorPreset: MailIconColorPreset = .blue
    var customImageBase64: String? = nil
    var customLabel: String = ""

    static let curatedSymbols: [(symbol: String, label: String)] = [
        ("envelope.fill", "Sobre"),
        ("tray.full.fill", "Bandeja"),
        ("paperplane.fill", "Envío"),
        ("briefcase.fill", "Trabajo"),
        ("building.2.fill", "Empresa"),
        ("person.fill", "Personal"),
        ("star.fill", "VIP"),
        ("globe", "Web"),
        ("icloud.fill", "Nube"),
        ("lock.fill", "Privado"),
        ("bolt.fill", "Rápido"),
        ("tag.fill", "Etiqueta")
    ]

    static func defaultPreset(for account: MailAccount) -> MailIconColorPreset {
        switch account {
        case .gmail: return .red
        case .outlookPersonal: return .blue
        case .microsoft365: return .indigo
        case .icloud: return .teal
        case .hostinger: return .purple
        }
    }

    static func defaultFor(_ account: MailAccount) -> MailAccountCustomization {
        MailAccountCustomization(
            mode: .brand,
            symbolName: "envelope.fill",
            monogram: String(account.title.prefix(2)).uppercased(),
            colorPreset: defaultPreset(for: account),
            customImageBase64: nil,
            customLabel: ""
        )
    }
}

enum TaskPriority: String, CaseIterable, Codable, Identifiable {
    case low = "Baja"
    case medium = "Media"
    case high = "Alta"
    case urgent = "Urgente"

    var id: String { rawValue }
}

enum TaskStatus: String, CaseIterable, Codable, Identifiable {
    case pending = "Pendiente"
    case inProgress = "En progreso"
    case completed = "Completada"

    var id: String { rawValue }
}

enum MaintenanceType: String, CaseIterable, Codable, Identifiable {
    case preventive = "Preventivo"
    case corrective = "Correctivo"
    case inspection = "Inspección"

    var id: String { rawValue }
}

enum MaintenanceStatus: String, CaseIterable, Codable, Identifiable {
    case scheduled = "Programado"
    case active = "En ejecución"
    case completed = "Completado"
    case deferred = "Pospuesto"

    var id: String { rawValue }
}

struct WorkspaceSettings: Codable, Equatable {
    var odooURL: String
    var teamsURL: String
    var whatsapp1Label: String
    var whatsapp2Label: String
    var whatsapp3Label: String

    static let defaults = WorkspaceSettings(
        odooURL: "https://www.odoo.com",
        teamsURL: "https://teams.microsoft.com",
        whatsapp1Label: "WhatsApp 1",
        whatsapp2Label: "WhatsApp 2",
        whatsapp3Label: "WhatsApp 3"
    )
}

struct TaskItem: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var details: String
    var priority: TaskPriority
    var status: TaskStatus
    var dueDate: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String,
        title: String,
        details: String,
        priority: TaskPriority,
        status: TaskStatus,
        dueDate: String,
        createdAt: Date,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.priority = priority
        self.status = status
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, details, priority, status, dueDate, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        details = try c.decode(String.self, forKey: .details)
        priority = try c.decode(TaskPriority.self, forKey: .priority)
        status = try c.decode(TaskStatus.self, forKey: .status)
        dueDate = try c.decode(String.self, forKey: .dueDate)
        let created = try c.decode(Date.self, forKey: .createdAt)
        createdAt = created
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? created
    }
}

struct NoteItem: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var content: String
    var isPinned: Bool
    var updatedAt: Date
}

struct MaintenanceJob: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var assetName: String
    var type: MaintenanceType
    var status: MaintenanceStatus
    var assignee: String
    var scheduledDate: String
    var notes: String
    var updatedAt: Date

    init(
        id: String,
        title: String,
        assetName: String,
        type: MaintenanceType,
        status: MaintenanceStatus,
        assignee: String,
        scheduledDate: String,
        notes: String,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.assetName = assetName
        self.type = type
        self.status = status
        self.assignee = assignee
        self.scheduledDate = scheduledDate
        self.notes = notes
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, assetName, type, status, assignee, scheduledDate, notes, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        assetName = try c.decode(String.self, forKey: .assetName)
        type = try c.decode(MaintenanceType.self, forKey: .type)
        status = try c.decode(MaintenanceStatus.self, forKey: .status)
        assignee = try c.decode(String.self, forKey: .assignee)
        scheduledDate = try c.decode(String.self, forKey: .scheduledDate)
        notes = try c.decode(String.self, forKey: .notes)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
    }
}

struct WorkspaceSnapshot: Codable {
    var settings: WorkspaceSettings
    var tasks: [TaskItem]
    var notes: [NoteItem]
    var maintenanceJobs: [MaintenanceJob]
}

struct WebPreloadPreferences: Codable, Equatable {
    var preloadTabs: [SidebarTab]
    var autoSuspendMinutes: Int

    static let defaults = WebPreloadPreferences(
        preloadTabs: [.whatsapp1, .teams, .whatsapp2, .whatsapp3],
        autoSuspendMinutes: 0
    )

    static let configurableTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3, .teams, .odoo, .youtubeMusic]
}

struct YouTubeMusicState: Equatable {
    var title: String = "YouTube Music"
    var artist: String = "Listo para reproducir"
    var artworkURL: String = ""
    var isPlaying: Bool = false
    var elapsedSeconds: Double = 0
    var durationSeconds: Double = 0
    var hasTrack: Bool = false

    var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(1, max(0, elapsedSeconds / durationSeconds))
    }

    var formattedElapsed: String {
        Self.formatTime(elapsedSeconds)
    }

    var formattedDuration: String {
        Self.formatTime(durationSeconds)
    }

    private static func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

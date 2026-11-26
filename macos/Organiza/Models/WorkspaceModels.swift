import Foundation
import SwiftUI

enum OrganizaTheme {
    static let canvasBg = Color(red: 0.008, green: 0.024, blue: 0.090)      // #020617 (slate-950)
    static let surfaceBg = Color(red: 0.059, green: 0.090, blue: 0.165)     // #0F172A (slate-900)
    static let elevatedBg = Color(red: 0.118, green: 0.161, blue: 0.231)    // #1E293B (slate-800)
    static let border = Color(red: 0.118, green: 0.161, blue: 0.231)        // #1E293B (slate-800)
    static let borderStrong = Color(red: 0.278, green: 0.333, blue: 0.412)  // #475569 (slate-600)
    static let primaryBlue = Color(red: 0.145, green: 0.388, blue: 0.922)   // #2563EB (blue-600)
    static let pinkAccent = Color(red: 0.859, green: 0.153, blue: 0.467)    // #DB2777 (pink-600)
    static let textPrimary = Color(red: 0.945, green: 0.961, blue: 0.976)   // #F1F5F9 (slate-100)
    static let textSecondary = Color(red: 0.580, green: 0.639, blue: 0.722) // #94A3B8 (slate-400)
}

enum WindowRole: Equatable {
    case primary
    case secondary
}

enum SidebarTab: String, CaseIterable, Identifiable, Codable {
    case tasks
    case notes
    case maintenance
    case mail
    case browser
    case odoo
    case teams
    case whatsapp1
    case whatsapp2
    case whatsapp3
    case youtubeMusic

    var id: String { rawValue }

    static var mainBarTabs: [SidebarTab] {
        [.tasks, .notes, .maintenance, .mail, .browser, .odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3]
    }

    var defaultTitle: String {
        switch self {
        case .tasks: return "Tareas"
        case .notes: return "Notas"
        case .maintenance: return "Mantenimiento"
        case .mail: return "Correo"
        case .browser: return "Navegador"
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
        case .maintenance: return "wrench.and.screwdriver"
        case .mail: return "envelope"
        case .browser: return "globe"
        case .odoo: return "building.2"
        case .teams: return "video"
        case .whatsapp1, .whatsapp2, .whatsapp3: return "message"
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
        case .tasks, .notes, .maintenance, .mail, .browser:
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
}

struct WorkspaceSnapshot: Codable {
    var settings: WorkspaceSettings
    var tasks: [TaskItem]
    var notes: [NoteItem]
    var maintenanceJobs: [MaintenanceJob]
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

import Foundation

enum SidebarTab: String, CaseIterable, Identifiable, Codable {
    case tasks
    case notes
    case maintenance
    case odoo
    case teams
    case whatsapp1
    case whatsapp2
    case whatsapp3
    case youtubeMusic

    var id: String { rawValue }

    static var mainBarTabs: [SidebarTab] {
        [.tasks, .notes, .maintenance, .odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3]
    }

    var defaultTitle: String {
        switch self {
        case .tasks: return "Tareas"
        case .notes: return "Notas"
        case .maintenance: return "Mantenimiento"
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
        case .tasks, .notes, .maintenance:
            return false
        }
    }

    var supportsUnreadBadge: Bool {
        switch self {
        case .teams, .whatsapp1, .whatsapp2, .whatsapp3:
            return true
        default:
            return false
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

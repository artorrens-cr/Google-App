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
    case whatsapp1
    case whatsapp2
    case whatsapp3
    case youtubeMusic

    var id: String { rawValue }

    static var mainBarTabs: [SidebarTab] {
        [.tasks, .notes, .maintenance, .whatsapp1, .whatsapp2, .whatsapp3]
    }

    var defaultTitle: String {
        switch self {
        case .tasks: return "Tareas"
        case .notes: return "Notas"
        case .maintenance: return "Mantenimiento"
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
        case .whatsapp1, .whatsapp2, .whatsapp3, .youtubeMusic:
            return true
        case .tasks, .notes, .maintenance:
            return false
        }
    }

    var usesHostedWebViews: Bool {
        isWebTab
    }

    var supportsUnreadBadge: Bool {
        switch self {
        case .whatsapp1, .whatsapp2, .whatsapp3:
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
    var whatsapp1Label: String
    var whatsapp2Label: String
    var whatsapp3Label: String

    init(
        whatsapp1Label: String = "WhatsApp 1",
        whatsapp2Label: String = "WhatsApp 2",
        whatsapp3Label: String = "WhatsApp 3"
    ) {
        self.whatsapp1Label = whatsapp1Label
        self.whatsapp2Label = whatsapp2Label
        self.whatsapp3Label = whatsapp3Label
    }

    enum CodingKeys: String, CodingKey {
        case whatsapp1Label, whatsapp2Label, whatsapp3Label
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        whatsapp1Label = try c.decodeIfPresent(String.self, forKey: .whatsapp1Label) ?? "WhatsApp 1"
        whatsapp2Label = try c.decodeIfPresent(String.self, forKey: .whatsapp2Label) ?? "WhatsApp 2"
        whatsapp3Label = try c.decodeIfPresent(String.self, forKey: .whatsapp3Label) ?? "WhatsApp 3"
    }

    static let defaults = WorkspaceSettings(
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

enum NoteFolderColor: String, CaseIterable, Codable, Identifiable {
    case slate
    case blue
    case amber
    case emerald
    case purple
    case rose

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .slate: return "Grafito"
        case .blue: return "Azul"
        case .amber: return "Ámbar"
        case .emerald: return "Esmeralda"
        case .purple: return "Morado"
        case .rose: return "Rosa"
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .slate: return Color(red: 0.596, green: 0.596, blue: 0.624)
        case .blue: return Color(red: 0.039, green: 0.518, blue: 1.000)
        case .amber: return Color(red: 0.984, green: 0.749, blue: 0.141)
        case .emerald: return Color(red: 0.204, green: 0.827, blue: 0.600)
        case .purple: return Color(red: 0.686, green: 0.322, blue: 0.871)
        case .rose: return Color(red: 0.973, green: 0.443, blue: 0.443)
        }
    }
}

enum NoteSortOption: String, CaseIterable, Identifiable {
    case updatedDesc = "Editadas recientemente"
    case updatedAsc = "Editadas más antiguas"
    case createdDesc = "Creación más reciente"
    case titleAsc = "Título (A–Z)"

    var id: String { rawValue }
}

struct NoteFolder: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var parentId: String
    var color: NoteFolderColor
    var icon: String
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String,
        name: String,
        parentId: String = "",
        color: NoteFolderColor = .blue,
        icon: String = "folder",
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.parentId = parentId
        self.color = color
        self.icon = icon
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, parentId, color, icon, sortOrder, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        parentId = try c.decodeIfPresent(String.self, forKey: .parentId) ?? ""
        color = try c.decodeIfPresent(NoteFolderColor.self, forKey: .color) ?? .blue
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "folder"
        sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        let created = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        createdAt = created
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? created
    }
}

struct NoteItem: Identifiable, Codable, Equatable {
    var id: String
    var title: String
    var content: String
    var isPinned: Bool
    var folderId: String
    var tags: [String]
    var isTrashed: Bool
    var trashedAt: String
    var isLocked: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String,
        title: String,
        content: String,
        isPinned: Bool = false,
        folderId: String = "",
        tags: [String] = [],
        isTrashed: Bool = false,
        trashedAt: String = "",
        isLocked: Bool = false,
        createdAt: Date? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.isPinned = isPinned
        self.folderId = folderId
        self.tags = tags
        self.isTrashed = isTrashed
        self.trashedAt = trashedAt
        self.isLocked = isLocked
        self.createdAt = createdAt ?? updatedAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, content, isPinned, folderId, tags, isTrashed, trashedAt, isLocked, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        content = try c.decodeIfPresent(String.self, forKey: .content) ?? ""
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        folderId = try c.decodeIfPresent(String.self, forKey: .folderId) ?? ""
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        isTrashed = try c.decodeIfPresent(Bool.self, forKey: .isTrashed) ?? false
        trashedAt = try c.decodeIfPresent(String.self, forKey: .trashedAt) ?? ""
        isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        let updated = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        updatedAt = updated
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? updated
    }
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
    var noteFolders: [NoteFolder]
    var notes: [NoteItem]
    var maintenanceJobs: [MaintenanceJob]

    init(
        settings: WorkspaceSettings,
        tasks: [TaskItem],
        noteFolders: [NoteFolder] = [],
        notes: [NoteItem],
        maintenanceJobs: [MaintenanceJob]
    ) {
        self.settings = settings
        self.tasks = tasks
        self.noteFolders = noteFolders
        self.notes = notes
        self.maintenanceJobs = maintenanceJobs
    }

    enum CodingKeys: String, CodingKey {
        case settings, tasks, noteFolders, notes, maintenanceJobs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        settings = try c.decode(WorkspaceSettings.self, forKey: .settings)
        tasks = try c.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        noteFolders = try c.decodeIfPresent([NoteFolder].self, forKey: .noteFolders) ?? []
        notes = try c.decodeIfPresent([NoteItem].self, forKey: .notes) ?? []
        maintenanceJobs = try c.decodeIfPresent([MaintenanceJob].self, forKey: .maintenanceJobs) ?? []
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

    static let configurableTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3, .youtubeMusic]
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

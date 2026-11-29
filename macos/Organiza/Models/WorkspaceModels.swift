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

enum WindowRole: Equatable {
    case primary
    case secondary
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

struct WorkspaceSnapshot: Codable {
    var settings: WorkspaceSettings

    init(settings: WorkspaceSettings) {
        self.settings = settings
    }

    enum CodingKeys: String, CodingKey {
        case settings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        settings = try c.decodeIfPresent(WorkspaceSettings.self, forKey: .settings) ?? .defaults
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

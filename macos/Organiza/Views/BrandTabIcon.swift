import SwiftUI
import AppKit

struct BrandTabIcon: View {
    let tab: SidebarTab
    let isSelected: Bool
    var colorKey: AccountColorKey = .green
    var size: CGFloat = 24

    var body: some View {
        WhatsAppTileIcon(colorKey: colorKey, size: size)
    }
}

private struct MacTileSurface<Content: View>: View {
    let size: CGFloat
    let topColor: Color
    let bottomColor: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        let radius = size * 0.265
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [topColor, bottomColor],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            content()

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.30), radius: 1.8, x: 0, y: 1)
    }
}

private struct GradientSymbolTileIcon: View {
    let size: CGFloat
    let topColor: Color
    let bottomColor: Color
    let symbolName: String
    let symbolScale: CGFloat

    var body: some View {
        MacTileSurface(size: size, topColor: topColor, bottomColor: bottomColor) {
            Image(systemName: symbolName)
                .font(.system(size: size * symbolScale, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: Color.black.opacity(0.18), radius: 0.8, y: 0.5)
        }
    }
}

private struct WhatsAppTileIcon: View {
    let colorKey: AccountColorKey
    let size: CGFloat

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: colorKey.topColor,
            bottomColor: colorKey.bottomColor
        ) {
            ZStack {
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: size * 0.56, weight: .medium))
                    .foregroundStyle(.white)
                Image(systemName: "phone.fill")
                    .font(.system(size: size * 0.25, weight: .bold))
                    .foregroundStyle(colorKey.bottomColor)
                    .offset(y: -size * 0.03)
            }
            .shadow(color: Color.black.opacity(0.16), radius: 0.8, y: 0.5)
        }
    }
}

enum UtilityBarAction {
    case globalSearch
    case voiceTranscribe
    case newChat
    case quickReplies
    case notes
    case privacyMode
    case downloads
    case cloudSync
    case settings
}

struct UtilityBarTileIcon: View {
    let action: UtilityBarAction
    let isActive: Bool
    var size: CGFloat = 22

    var body: some View {
        switch action {
        case .globalSearch:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.353, green: 0.784, blue: 0.980)
                    : Color(red: 0.345, green: 0.376, blue: 0.451),
                bottomColor: isActive
                    ? Color(red: 0.039, green: 0.518, blue: 1.000)
                    : Color(red: 0.196, green: 0.216, blue: 0.263),
                symbolName: "magnifyingglass",
                symbolScale: 0.50
            )
        case .voiceTranscribe:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.188, green: 0.820, blue: 0.345)
                    : Color(red: 0.345, green: 0.376, blue: 0.451),
                bottomColor: isActive
                    ? Color(red: 0.098, green: 0.529, blue: 0.329)
                    : Color(red: 0.196, green: 0.216, blue: 0.263),
                symbolName: "waveform",
                symbolScale: 0.50
            )
        case .newChat:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.220, green: 0.835, blue: 0.435)
                    : Color(red: 0.306, green: 0.357, blue: 0.420),
                bottomColor: isActive
                    ? Color(red: 0.075, green: 0.608, blue: 0.259)
                    : Color(red: 0.173, green: 0.200, blue: 0.239),
                symbolName: "plus",
                symbolScale: 0.54
            )
        case .quickReplies:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 1.000, green: 0.702, blue: 0.251)
                    : Color(red: 0.345, green: 0.376, blue: 0.451),
                bottomColor: isActive
                    ? Color(red: 0.878, green: 0.478, blue: 0.000)
                    : Color(red: 0.196, green: 0.216, blue: 0.263),
                symbolName: "bolt.fill",
                symbolScale: 0.50
            )
        case .notes:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 1.000, green: 0.831, blue: 0.231)
                    : Color(red: 0.345, green: 0.376, blue: 0.451),
                bottomColor: isActive
                    ? Color(red: 0.878, green: 0.569, blue: 0.000)
                    : Color(red: 0.196, green: 0.216, blue: 0.263),
                symbolName: "note.text",
                symbolScale: 0.50
            )
        case .privacyMode:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.820, green: 0.498, blue: 0.976)
                    : Color(red: 0.345, green: 0.376, blue: 0.451),
                bottomColor: isActive
                    ? Color(red: 0.557, green: 0.196, blue: 0.788)
                    : Color(red: 0.196, green: 0.216, blue: 0.263),
                symbolName: isActive ? "eye.slash.fill" : "eye.fill",
                symbolScale: 0.50
            )
        case .downloads:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.247, green: 0.729, blue: 1.000)
                    : Color(red: 0.310, green: 0.380, blue: 0.480),
                bottomColor: isActive
                    ? Color(red: 0.039, green: 0.518, blue: 1.000)
                    : Color(red: 0.165, green: 0.212, blue: 0.282),
                symbolName: "arrow.down.circle.fill",
                symbolScale: 0.54
            )
        case .cloudSync:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.220, green: 0.835, blue: 0.435)
                    : Color(red: 0.290, green: 0.310, blue: 0.353),
                bottomColor: isActive
                    ? Color(red: 0.075, green: 0.608, blue: 0.259)
                    : Color(red: 0.153, green: 0.165, blue: 0.192),
                symbolName: isActive ? "icloud.and.arrow.down.fill" : "icloud.slash.fill",
                symbolScale: 0.50
            )
        case .settings:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.247, green: 0.729, blue: 1.000)
                    : Color(red: 0.443, green: 0.471, blue: 0.529),
                bottomColor: isActive
                    ? Color(red: 0.039, green: 0.518, blue: 1.000)
                    : Color(red: 0.247, green: 0.267, blue: 0.314),
                symbolName: "gearshape.fill",
                symbolScale: 0.52
            )
        }
    }
}

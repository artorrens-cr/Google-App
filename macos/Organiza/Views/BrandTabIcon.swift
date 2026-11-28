import SwiftUI
import AppKit

struct BrandTabIcon: View {
    let tab: SidebarTab
    let isSelected: Bool
    var size: CGFloat = 24

    var body: some View {
        switch tab {
        case .tasks:
            RemindersTileIcon(size: size)
        case .notes:
            AppleNotesTileIcon(size: size)
        case .maintenance:
            GradientSymbolTileIcon(
                size: size,
                topColor: Color(red: 1.000, green: 0.624, blue: 0.039),
                bottomColor: Color(red: 0.878, green: 0.353, blue: 0.047),
                symbolName: "wrench.and.screwdriver.fill",
                symbolScale: 0.50
            )
        case .browser:
            SafariTileIcon(size: size)
        case .mail:
            GradientSymbolTileIcon(
                size: size,
                topColor: Color(red: 0.353, green: 0.784, blue: 0.980),
                bottomColor: Color(red: 0.000, green: 0.478, blue: 1.000),
                symbolName: "envelope.fill",
                symbolScale: 0.52
            )
        case .odoo:
            OdooTileIcon(size: size)
        case .teams:
            TeamsTileIcon(size: size)
        case .whatsapp1, .whatsapp2, .whatsapp3:
            WhatsAppTileIcon(size: size)
        case .youtubeMusic:
            YouTubeMusicTileIcon(size: size, isPlaying: false)
        }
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

private struct RemindersTileIcon: View {
    let size: CGFloat

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: Color(red: 0.247, green: 0.729, blue: 1.000),
            bottomColor: Color(red: 0.039, green: 0.518, blue: 1.000)
        ) {
            VStack(spacing: size * 0.11) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: size * 0.09) {
                        Circle()
                            .fill(.white)
                            .frame(width: size * 0.115, height: size * 0.115)
                        Capsule()
                            .fill(.white.opacity(0.95))
                            .frame(width: size * 0.36, height: size * 0.085)
                    }
                }
            }
        }
    }
}

private struct AppleNotesTileIcon: View {
    let size: CGFloat

    var body: some View {
        let radius = size * 0.265
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.992, green: 0.988, blue: 0.973), Color(red: 0.914, green: 0.902, blue: 0.875)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color(red: 1.000, green: 0.824, blue: 0.247), Color(red: 0.961, green: 0.651, blue: 0.043)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: size * 0.30)

                Rectangle()
                    .fill(Color.black.opacity(0.10))
                    .frame(height: 0.75)

                VStack(spacing: size * 0.13) {
                    Rectangle().fill(Color(red: 0.78, green: 0.76, blue: 0.72)).frame(height: 0.9)
                    Rectangle().fill(Color(red: 0.78, green: 0.76, blue: 0.72)).frame(height: 0.9)
                    Rectangle().fill(Color(red: 0.78, green: 0.76, blue: 0.72)).frame(height: 0.9)
                }
                .padding(.horizontal, size * 0.14)
                .padding(.top, size * 0.14)

                Spacer(minLength: 0)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))

            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.75)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.30), radius: 1.8, x: 0, y: 1)
    }
}

private struct OdooTileIcon: View {
    let size: CGFloat

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: Color(red: 0.690, green: 0.388, blue: 0.635),
            bottomColor: Color(red: 0.443, green: 0.255, blue: 0.412)
        ) {
            Circle()
                .stroke(.white, lineWidth: size * 0.14)
                .frame(width: size * 0.46, height: size * 0.46)
                .shadow(color: Color.black.opacity(0.18), radius: 0.8, y: 0.5)
        }
    }
}

private struct TeamsTileIcon: View {
    let size: CGFloat

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: Color(red: 0.451, green: 0.478, blue: 0.945),
            bottomColor: Color(red: 0.278, green: 0.255, blue: 0.765)
        ) {
            ZStack {
                // Subtle back person silhouette
                VStack(spacing: size * 0.02) {
                    Circle()
                        .fill(Color.white.opacity(0.60))
                        .frame(width: size * 0.17, height: size * 0.17)
                    RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                        .fill(Color.white.opacity(0.55))
                        .frame(width: size * 0.24, height: size * 0.24)
                }
                .offset(x: size * 0.16, y: size * 0.02)

                // Front rounded T badge
                RoundedRectangle(cornerRadius: size * 0.09, style: .continuous)
                    .fill(.white)
                    .frame(width: size * 0.42, height: size * 0.42)
                    .overlay(
                        Text("T")
                            .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.314, green: 0.310, blue: 0.788))
                    )
                    .offset(x: -size * 0.10, y: size * 0.02)
            }
        }
    }
}

private struct SafariTileIcon: View {
    let size: CGFloat

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: Color.white,
            bottomColor: Color(red: 0.906, green: 0.922, blue: 0.945)
        ) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.165, green: 0.690, blue: 1.000),
                                Color(red: 0.000, green: 0.420, blue: 0.960)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: size * 0.78, height: size * 0.78)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
                    )

                // Compass tick marks
                ForEach(0..<12, id: \.self) { index in
                    Rectangle()
                        .fill(Color.white.opacity(index % 3 == 0 ? 0.85 : 0.45))
                        .frame(width: max(0.6, size * 0.03), height: index % 3 == 0 ? size * 0.09 : size * 0.055)
                        .offset(y: -size * 0.31)
                        .rotationEffect(.degrees(Double(index) * 30))
                }

                // Classic 45-degree red/white Safari needle
                SafariCompassNeedle()
                    .frame(width: size * 0.18, height: size * 0.54)
                    .rotationEffect(.degrees(45))
                    .shadow(color: Color.black.opacity(0.25), radius: 1, y: 0.5)
            }
        }
    }
}

private struct SafariCompassNeedle: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.5, y: 0))
                    p.addLine(to: CGPoint(x: w, y: h * 0.5))
                    p.addLine(to: CGPoint(x: 0, y: h * 0.5))
                    p.closeSubpath()
                }
                .fill(Color(red: 1.000, green: 0.251, blue: 0.220))

                Path { p in
                    p.move(to: CGPoint(x: w * 0.5, y: h))
                    p.addLine(to: CGPoint(x: w, y: h * 0.5))
                    p.addLine(to: CGPoint(x: 0, y: h * 0.5))
                    p.closeSubpath()
                }
                .fill(.white)
            }
        }
    }
}

private struct WhatsAppTileIcon: View {
    let size: CGFloat

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: Color(red: 0.247, green: 0.875, blue: 0.475),
            bottomColor: Color(red: 0.075, green: 0.651, blue: 0.290)
        ) {
            ZStack {
                Image(systemName: "bubble.left.fill")
                    .font(.system(size: size * 0.56, weight: .medium))
                    .foregroundStyle(.white)
                Image(systemName: "phone.fill")
                    .font(.system(size: size * 0.25, weight: .bold))
                    .foregroundStyle(Color(red: 0.094, green: 0.690, blue: 0.318))
                    .offset(y: -size * 0.03)
            }
            .shadow(color: Color.black.opacity(0.16), radius: 0.8, y: 0.5)
        }
    }
}

enum UtilityBarAction {
    case dualMonitor
    case calculator
    case cloudSync
    case settings
}

struct UtilityBarTileIcon: View {
    let action: UtilityBarAction
    let isActive: Bool
    var size: CGFloat = 22

    var body: some View {
        switch action {
        case .dualMonitor:
            GradientSymbolTileIcon(
                size: size,
                topColor: isActive
                    ? Color(red: 0.247, green: 0.729, blue: 1.000)
                    : Color(red: 0.310, green: 0.365, blue: 0.465),
                bottomColor: isActive
                    ? Color(red: 0.039, green: 0.518, blue: 1.000)
                    : Color(red: 0.176, green: 0.212, blue: 0.278),
                symbolName: "rectangle.split.2x1.fill",
                symbolScale: 0.50
            )
        case .calculator:
            CalculatorTileIcon(size: size, isActive: isActive)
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

private struct CalculatorTileIcon: View {
    let size: CGFloat
    let isActive: Bool

    var body: some View {
        let pad = size * 0.175
        let inner = size - pad * 2
        let gap = max(1.2, size * 0.065)
        let keySize = (inner - gap * 2) / 3
        let screenHeight = max(3, size * 0.17)

        MacTileSurface(
            size: size,
            topColor: isActive
                ? Color(red: 0.325, green: 0.345, blue: 0.395)
                : Color(red: 0.275, green: 0.294, blue: 0.337),
            bottomColor: Color(red: 0.133, green: 0.141, blue: 0.169)
        ) {
            VStack(spacing: gap) {
                RoundedRectangle(cornerRadius: max(1.2, size * 0.065), style: .continuous)
                    .fill(Color(red: 0.090, green: 0.102, blue: 0.125))
                    .overlay(
                        RoundedRectangle(cornerRadius: max(1.2, size * 0.065), style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                    )
                    .frame(width: inner, height: screenHeight)

                HStack(spacing: gap) {
                    VStack(spacing: gap) {
                        HStack(spacing: gap) {
                            RoundedRectangle(cornerRadius: max(1, keySize * 0.28), style: .continuous)
                                .fill(Color(red: 0.72, green: 0.75, blue: 0.80))
                                .frame(width: keySize, height: keySize)
                            RoundedRectangle(cornerRadius: max(1, keySize * 0.28), style: .continuous)
                                .fill(Color(red: 0.72, green: 0.75, blue: 0.80))
                                .frame(width: keySize, height: keySize)
                        }
                        HStack(spacing: gap) {
                            RoundedRectangle(cornerRadius: max(1, keySize * 0.28), style: .continuous)
                                .fill(Color(red: 0.72, green: 0.75, blue: 0.80))
                                .frame(width: keySize, height: keySize)
                            RoundedRectangle(cornerRadius: max(1, keySize * 0.28), style: .continuous)
                                .fill(Color(red: 0.72, green: 0.75, blue: 0.80))
                                .frame(width: keySize, height: keySize)
                        }
                    }

                    RoundedRectangle(cornerRadius: max(1.2, keySize * 0.30), style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.000, green: 0.651, blue: 0.118),
                                    Color(red: 0.922, green: 0.420, blue: 0.039)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: keySize, height: keySize * 2 + gap)
                }
            }
        }
    }
}

struct YouTubeMusicTileIcon: View {
    let size: CGFloat
    var isPlaying: Bool = false

    var body: some View {
        MacTileSurface(
            size: size,
            topColor: Color(red: 1.000, green: 0.180, blue: 0.180),
            bottomColor: Color(red: 0.780, green: 0.039, blue: 0.055)
        ) {
            if isPlaying {
                HStack(alignment: .bottom, spacing: max(1.4, size * 0.075)) {
                    Capsule(style: .continuous)
                        .fill(.white)
                        .frame(width: max(2, size * 0.11), height: size * 0.32)
                    Capsule(style: .continuous)
                        .fill(.white)
                        .frame(width: max(2, size * 0.11), height: size * 0.50)
                    Capsule(style: .continuous)
                        .fill(.white)
                        .frame(width: max(2, size * 0.11), height: size * 0.26)
                }
                .shadow(color: Color.black.opacity(0.18), radius: 0.8, y: 0.5)
            } else {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.95), lineWidth: max(1.2, size * 0.075))
                        .frame(width: size * 0.60, height: size * 0.60)
                    Image(systemName: "play.fill")
                        .font(.system(size: size * 0.27, weight: .bold))
                        .foregroundStyle(.white)
                        .offset(x: size * 0.025)
                }
                .shadow(color: Color.black.opacity(0.18), radius: 0.8, y: 0.5)
            }
        }
    }
}

struct MailAccountBrandIcon: View {
    let account: MailAccount
    var customization: MailAccountCustomization? = nil
    var size: CGFloat = 20

    var body: some View {
        let custom = customization ?? MailAccountCustomization.defaultFor(account)
        switch custom.mode {
        case .symbol:
            MacTileSurface(
                size: size,
                topColor: custom.colorPreset.topColor,
                bottomColor: custom.colorPreset.bottomColor
            ) {
                Image(systemName: custom.symbolName.isEmpty ? "envelope.fill" : custom.symbolName)
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(custom.colorPreset.foregroundColor)
                    .shadow(color: Color.black.opacity(custom.colorPreset == .white ? 0.08 : 0.18), radius: 0.8, y: 0.5)
            }

        case .monogram:
            let text = custom.monogram.trimmingCharacters(in: .whitespacesAndNewlines)
            let display = text.isEmpty ? String(account.title.prefix(2)).uppercased() : text
            MacTileSurface(
                size: size,
                topColor: custom.colorPreset.topColor,
                bottomColor: custom.colorPreset.bottomColor
            ) {
                Text(display)
                    .font(.system(size: display.count == 1 ? size * 0.52 : size * 0.40, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .foregroundStyle(custom.colorPreset.foregroundColor)
                    .shadow(color: Color.black.opacity(custom.colorPreset == .white ? 0.08 : 0.16), radius: 0.8, y: 0.5)
            }

        case .image:
            if let b64 = custom.customImageBase64,
               let data = Data(base64Encoded: b64),
               let nsImage = NSImage(data: data) {
                let radius = size * 0.265
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    )
                    .shadow(color: Color.black.opacity(0.30), radius: 1.8, x: 0, y: 1)
            } else {
                defaultBrandView
            }

        case .brand:
            defaultBrandView
        }
    }

    @ViewBuilder
    private var defaultBrandView: some View {
        switch account {
        case .gmail:
            MacTileSurface(
                size: size,
                topColor: Color.white,
                bottomColor: Color(red: 0.937, green: 0.945, blue: 0.961)
            ) {
                GmailVectorMark()
                    .frame(width: size * 0.64, height: size * 0.50)
            }
        case .outlookPersonal:
            MacTileSurface(
                size: size,
                topColor: Color(red: 0.157, green: 0.659, blue: 0.918),
                bottomColor: Color(red: 0.000, green: 0.471, blue: 0.831)
            ) {
                ZStack {
                    Image(systemName: "envelope.fill")
                        .font(.system(size: size * 0.46, weight: .semibold))
                        .foregroundStyle(.white)
                        .offset(x: size * 0.08)
                    RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                        .fill(Color(red: 0.000, green: 0.365, blue: 0.690))
                        .overlay(
                            Circle()
                                .stroke(.white, lineWidth: max(1.2, size * 0.075))
                                .frame(width: size * 0.22, height: size * 0.22)
                        )
                        .frame(width: size * 0.38, height: size * 0.38)
                        .offset(x: -size * 0.14, y: size * 0.05)
                }
            }
        case .microsoft365:
            MacTileSurface(
                size: size,
                topColor: Color(red: 0.20, green: 0.22, blue: 0.26),
                bottomColor: Color(red: 0.13, green: 0.14, blue: 0.18)
            ) {
                VStack(spacing: size * 0.07) {
                    HStack(spacing: size * 0.07) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(Color(red: 0.949, green: 0.314, blue: 0.133))
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(Color(red: 0.498, green: 0.729, blue: 0.000))
                    }
                    HStack(spacing: size * 0.07) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(Color(red: 0.000, green: 0.643, blue: 0.937))
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(Color(red: 1.000, green: 0.725, blue: 0.000))
                    }
                }
                .frame(width: size * 0.56, height: size * 0.56)
            }
        case .icloud:
            GradientSymbolTileIcon(
                size: size,
                topColor: Color(red: 0.353, green: 0.784, blue: 0.980),
                bottomColor: Color(red: 0.000, green: 0.478, blue: 1.000),
                symbolName: "icloud.fill",
                symbolScale: 0.52
            )
        case .hostinger:
            MacTileSurface(
                size: size,
                topColor: Color(red: 0.486, green: 0.227, blue: 0.929),
                bottomColor: Color(red: 0.357, green: 0.129, blue: 0.714)
            ) {
                HostingerVectorMark()
                    .frame(width: size * 0.48, height: size * 0.54)
            }
        }
    }
}

private struct GmailVectorMark: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: h * 0.22))
                    p.addLine(to: CGPoint(x: 0, y: h))
                    p.addLine(to: CGPoint(x: w * 0.24, y: h))
                    p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.44))
                    p.closeSubpath()
                }
                .fill(Color(red: 0.259, green: 0.522, blue: 0.957))

                Path { p in
                    p.move(to: CGPoint(x: w, y: h * 0.22))
                    p.addLine(to: CGPoint(x: w, y: h))
                    p.addLine(to: CGPoint(x: w * 0.76, y: h))
                    p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.44))
                    p.closeSubpath()
                }
                .fill(Color(red: 0.204, green: 0.659, blue: 0.325))

                Path { p in
                    p.move(to: CGPoint(x: w * 0.76, y: h * 0.44))
                    p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.08))
                    p.addLine(to: CGPoint(x: w * 0.94, y: 0))
                    p.addQuadCurve(to: CGPoint(x: w, y: h * 0.22), control: CGPoint(x: w, y: h * 0.04))
                    p.closeSubpath()
                }
                .fill(Color(red: 0.984, green: 0.737, blue: 0.020))

                Path { p in
                    p.move(to: CGPoint(x: w * 0.24, y: h * 0.44))
                    p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.08))
                    p.addLine(to: CGPoint(x: w * 0.06, y: 0))
                    p.addQuadCurve(to: CGPoint(x: 0, y: h * 0.22), control: CGPoint(x: 0, y: h * 0.04))
                    p.closeSubpath()
                }
                .fill(Color(red: 0.773, green: 0.133, blue: 0.122))

                Path { p in
                    p.move(to: CGPoint(x: w * 0.24, y: h * 0.08))
                    p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.34))
                    p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.08))
                    p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.44))
                    p.addLine(to: CGPoint(x: w * 0.50, y: h * 0.70))
                    p.addLine(to: CGPoint(x: w * 0.24, y: h * 0.44))
                    p.closeSubpath()
                }
                .fill(Color(red: 0.918, green: 0.263, blue: 0.208))
            }
        }
    }
}

private struct HostingerVectorMark: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let barW = w * 0.28
            Path { p in
                p.addRect(CGRect(x: 0, y: 0, width: barW, height: h))
                p.addRect(CGRect(x: w - barW, y: 0, width: barW, height: h))
                p.addRect(CGRect(x: 0, y: h * 0.39, width: w, height: h * 0.22))
            }
            .fill(.white)
        }
    }
}

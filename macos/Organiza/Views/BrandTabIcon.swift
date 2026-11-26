import SwiftUI

struct BrandTabIcon: View {
    let tab: SidebarTab
    let isSelected: Bool
    var size: CGFloat = 16

    var body: some View {
        switch tab {
        case .odoo:
            OdooMarkView(size: size)
        case .teams:
            TeamsMarkView(size: size)
        default:
            Image(systemName: tab.systemImage)
                .font(.system(size: size * 0.84, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(defaultColor(for: tab))
        }
    }

    private func defaultColor(for tab: SidebarTab) -> Color {
        switch tab {
        case .whatsapp1, .whatsapp2, .whatsapp3:
            return Color(red: 0.204, green: 0.827, blue: 0.600)
        case .maintenance:
            return Color(red: 0.984, green: 0.573, blue: 0.235)
        case .tasks, .mail:
            return Color(red: 0.220, green: 0.741, blue: 0.973)
        case .browser:
            return Color(red: 0.376, green: 0.647, blue: 0.980)
        case .notes:
            return Color(red: 0.984, green: 0.749, blue: 0.141)
        case .youtubeMusic:
            return Color(red: 0.957, green: 0.447, blue: 0.714)
        case .odoo:
            return Color(red: 0.643, green: 0.400, blue: 0.596)
        case .teams:
            return Color(red: 0.314, green: 0.349, blue: 0.788)
        }
    }
}

struct MailAccountBrandIcon: View {
    let account: MailAccount
    var size: CGFloat = 18

    var body: some View {
        switch account {
        case .gmail:
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.22)
                    .fill(Color(red: 0.918, green: 0.263, blue: 0.208).opacity(0.16))
                Text("M")
                    .font(.system(size: size * 0.54, weight: .bold))
                    .foregroundStyle(Color(red: 0.918, green: 0.263, blue: 0.208))
            }
            .frame(width: size, height: size)
        case .outlookPersonal:
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.22)
                    .fill(Color(red: 0.000, green: 0.471, blue: 0.831))
                Text("O")
                    .font(.system(size: size * 0.54, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        case .microsoft365:
            VStack(spacing: size * 0.08) {
                HStack(spacing: size * 0.08) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.949, green: 0.314, blue: 0.133))
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.498, green: 0.729, blue: 0.000))
                }
                HStack(spacing: size * 0.08) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.000, green: 0.643, blue: 0.937))
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 1.000, green: 0.725, blue: 0.000))
                }
            }
            .frame(width: size * 0.82, height: size * 0.82)
            .frame(width: size, height: size)
        case .icloud:
            Image(systemName: "icloud.fill")
                .font(.system(size: size * 0.76))
                .foregroundStyle(Color(red: 0.220, green: 0.741, blue: 0.973))
                .frame(width: size, height: size)
        case .hostinger:
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.22)
                    .fill(Color(red: 0.404, green: 0.239, blue: 0.902))
                Text("H")
                    .font(.system(size: size * 0.54, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}

private struct OdooMarkView: View {
    let size: CGFloat

    var body: some View {
        let ringSize = size * 0.76
        let strokeWidth = size * 0.23
        Circle()
            .stroke(Color(red: 0.643, green: 0.400, blue: 0.596), lineWidth: strokeWidth)
            .frame(width: ringSize, height: ringSize)
            .frame(width: size, height: size)
    }
}

private struct TeamsMarkView: View {
    let size: CGFloat

    private let lightPurple = Color(red: 0.482, green: 0.514, blue: 0.922)
    private let midPurple = Color(red: 0.314, green: 0.349, blue: 0.788)
    private let badgePurple = Color(red: 0.294, green: 0.325, blue: 0.737)

    var body: some View {
        ZStack {
            // Back-right smaller person
            VStack(spacing: size * 0.04) {
                Circle()
                    .fill(lightPurple)
                    .frame(width: size * 0.20, height: size * 0.20)
                RoundedRectangle(cornerRadius: size * 0.10)
                    .fill(lightPurple)
                    .frame(width: size * 0.26, height: size * 0.34)
            }
            .offset(x: size * 0.28, y: size * 0.04)

            // Center-right larger person
            VStack(spacing: size * 0.04) {
                Circle()
                    .fill(midPurple)
                    .frame(width: size * 0.25, height: size * 0.25)
                RoundedRectangle(cornerRadius: size * 0.14)
                    .fill(midPurple)
                    .frame(width: size * 0.36, height: size * 0.42)
            }
            .offset(x: size * 0.08, y: 0)

            // Front-left Teams "T" square badge
            RoundedRectangle(cornerRadius: size * 0.12)
                .fill(badgePurple)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.12)
                        .stroke(Color.black.opacity(0.25), lineWidth: 0.6)
                )
                .overlay(
                    Text("T")
                        .font(.system(size: size * 0.36, weight: .bold, design: .default))
                        .foregroundStyle(.white)
                )
                .frame(width: size * 0.52, height: size * 0.52)
                .offset(x: -size * 0.18, y: size * 0.03)
        }
        .frame(width: size, height: size)
    }
}

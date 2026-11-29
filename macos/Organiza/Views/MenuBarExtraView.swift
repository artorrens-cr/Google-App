import SwiftUI
import AppKit

struct MenuBarExtraView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image("OrganizaMark")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)

                Text("WhatsApp +")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                if store.totalUnreadCount > 0 {
                    Text("\(store.totalUnreadCount)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                }

                Spacer()

                Button("Abrir app") {
                    store.activateOrOpenMainWindow(openWindow: openWindow)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // 3 WhatsApp Accounts
            VStack(spacing: 4) {
                ForEach(SidebarTab.mainBarTabs) { tab in
                    MenuBarAccountRow(
                        tab: tab,
                        label: store.label(for: tab),
                        colorKey: store.accountColor(for: tab),
                        unreadCount: store.unreadCount(for: tab),
                        isSelected: store.selectedTab == tab,
                        isLoaded: store.isTabLoadedInMemory(tab)
                    ) {
                        store.selectMainTab(tab)
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                    }
                }
            }
            .padding(8)

            // Recent Downloads quick list
            if !store.downloadHistory.isEmpty {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Descargas recientes")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 4)

                    ForEach(store.downloadHistory.prefix(3)) { item in
                        Button {
                            if item.fileExists {
                                NSWorkspace.shared.open(item.fileURL)
                            } else {
                                store.activateOrOpenMainWindow(openWindow: openWindow)
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(store.accountColor(for: item.tab).accentColor)
                                    .frame(width: 6, height: 6)
                                Text(item.filename)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.formattedSize)
                                    .font(.system(size: 10))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Footer Actions
            HStack(spacing: 8) {
                Button {
                    store.activateOrOpenMainWindow(openWindow: openWindow)
                    store.toggleDualMonitor(from: .primary, openWindow: openWindow)
                } label: {
                    Label(
                        store.isSecondMonitorOpen ? "Cerrar 2º monitor" : "2 Monitores",
                        systemImage: "rectangle.split.2x1"
                    )
                    .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(OrganizaTheme.textSecondary)

                Spacer()

                Button("Salir") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(OrganizaTheme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .frame(width: 310)
        .background(OrganizaTheme.surfaceBg)
    }
}

private struct MenuBarAccountRow: View {
    let tab: SidebarTab
    let label: String
    let colorKey: AccountColorKey
    let unreadCount: Int
    let isSelected: Bool
    let isLoaded: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                BrandTabIcon(tab: tab, isSelected: isSelected, colorKey: colorKey, size: 24)

                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(colorKey.accentColor)
                            .frame(width: 6.5, height: 6.5)
                        Text(label)
                            .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .lineLimit(1)
                    }

                    Text(isSelected ? "Abierta en ventana principal" : (isLoaded ? "Activa en segundo plano" : "En espera"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Spacer()

                if unreadCount > 0 {
                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? Color.white.opacity(0.10) : (isSelected ? Color.white.opacity(0.06) : Color.clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

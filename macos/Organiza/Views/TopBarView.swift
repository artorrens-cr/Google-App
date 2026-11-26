import SwiftUI

struct TopBarView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow
    @Binding var showingSettingsSheet: Bool
    @State private var showingCalculator = false

    private let managementTabs: [SidebarTab] = [.tasks, .notes, .maintenance]
    private let integrationTabs: [SidebarTab] = [.odoo, .teams]
    private let whatsappTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]

    var body: some View {
        HStack(spacing: 14) {
            Text("Organiza")
                .font(.headline.weight(.semibold))
                .foregroundStyle(.primary)

            Spacer()

            HStack(spacing: 6) {
                iconGroup(managementTabs)

                Divider()
                    .frame(height: 18)
                    .padding(.horizontal, 4)

                iconGroup(integrationTabs)

                Divider()
                    .frame(height: 18)
                    .padding(.horizontal, 4)

                iconGroup(whatsappTabs)
            }

            Spacer()

            HStack(spacing: 8) {
                // Dual Monitor Button
                Button {
                    store.openOrFocusSecondMonitor()
                    openWindow(id: "secondary")
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(store.isSecondMonitorOpen ? .blue : .primary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(store.isSecondMonitorOpen ? Color.blue.opacity(0.18) : Color.white.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help("Extender a 2 monitores")

                // Calculator Popover Button
                Button {
                    showingCalculator.toggle()
                } label: {
                    Image(systemName: "plus.forwardslash.minus")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(showingCalculator ? .orange : .primary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(showingCalculator ? Color.orange.opacity(0.18) : Color.white.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help("Calculadora")
                .popover(isPresented: $showingCalculator, arrowEdge: .bottom) {
                    CalculatorPopoverView()
                }

                Divider()
                    .frame(height: 18)

                // Firebase Sync Button
                Button {
                    if store.isCloudConnected {
                        Task { await store.syncFromCloud() }
                    } else {
                        showingSettingsSheet = true
                    }
                } label: {
                    Image(systemName: store.isCloudConnected ? "icloud.and.arrow.down" : "icloud.slash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(store.isCloudConnected ? .green : .secondary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help(store.isCloudConnected ? "Sincronizar con Firebase ahora (\(store.cloudUserEmail))" : "Conectar Firebase")

                // Settings Button
                Button {
                    showingSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help("Configuración")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private func iconGroup(_ tabs: [SidebarTab]) -> some View {
        ForEach(tabs) { tab in
            let isSelected = store.selectedTab == tab
            let unread = store.unreadCount(for: tab)
            Button {
                store.selectMainTab(tab)
            } label: {
                ZStack(alignment: .topTrailing) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .white : iconColor(for: tab))
                            .frame(width: 36, height: 32)

                        if let index = tab.whatsappIndex {
                            Text(index)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(isSelected ? .white : .green)
                                .padding(.trailing, 4)
                                .padding(.bottom, 2)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isSelected ? Color.accentColor : Color.white.opacity(0.06))
                    )

                    if unread > 0 {
                        Text(unread > 99 ? "99+" : "\(unread)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.red))
                            .offset(x: 5, y: -5)
                    }
                }
            }
            .buttonStyle(.plain)
            .help(store.label(for: tab))
        }
    }

    private func iconColor(for tab: SidebarTab) -> Color {
        switch tab {
        case .whatsapp1, .whatsapp2, .whatsapp3:
            return .green
        case .teams:
            return .indigo
        case .odoo:
            return .purple
        case .maintenance:
            return .orange
        case .tasks:
            return .blue
        case .notes:
            return .yellow
        case .youtubeMusic:
            return .pink
        }
    }
}

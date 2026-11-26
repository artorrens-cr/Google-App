import SwiftUI

struct TopBarView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow
    let role: WindowRole
    @Binding var showingSettingsSheet: Bool
    @State private var showingCalculator = false

    private let managementTabs: [SidebarTab] = [.tasks, .notes, .maintenance]
    private let integrationTabs: [SidebarTab] = [.mail, .browser, .odoo, .teams]
    private let whatsappTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]

    var body: some View {
        HStack(spacing: 12) {
            // Left Zone: Brand + Divider + Menu Icons
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image("OrganizaMark")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 22, height: 22)

                    Text("Organiza")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                }

                Rectangle()
                    .fill(OrganizaTheme.borderStrong.opacity(0.65))
                    .frame(width: 1, height: 20)
                    .padding(.horizontal, 2)

                HStack(spacing: 4) {
                    iconGroup(managementTabs)

                    Rectangle()
                        .fill(OrganizaTheme.border)
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 4)

                    iconGroup(integrationTabs)

                    Rectangle()
                        .fill(OrganizaTheme.border)
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 4)

                    iconGroup(whatsappTabs)
                }
            }

            Spacer(minLength: 8)

            // Center Zone: Compact Always-Active YouTube Music Mini Player
            YouTubeMusicTopBarPlayer(role: role)

            Spacer(minLength: 8)

            // Right Zone: Utility Buttons
            HStack(spacing: 8) {
                Button {
                    store.toggleDualMonitor(from: role, openWindow: openWindow)
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(store.isSecondMonitorOpen ? Color.blue : OrganizaTheme.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(store.isSecondMonitorOpen ? OrganizaTheme.primaryBlue.opacity(0.20) : OrganizaTheme.elevatedBg.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(store.isSecondMonitorOpen ? OrganizaTheme.primaryBlue.opacity(0.8) : OrganizaTheme.border, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help(store.isSecondMonitorOpen ? "Cerrar la otra ventana y mantener este monitor" : "Extender a 2 monitores")

                Button {
                    showingCalculator.toggle()
                } label: {
                    Image(systemName: "plus.forwardslash.minus")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(showingCalculator ? Color.orange : OrganizaTheme.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(showingCalculator ? Color.orange.opacity(0.18) : OrganizaTheme.elevatedBg.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(showingCalculator ? Color.orange.opacity(0.7) : OrganizaTheme.border, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("Calculadora")
                .popover(isPresented: $showingCalculator, arrowEdge: .bottom) {
                    CalculatorPopoverView()
                }

                Button {
                    if store.isCloudConnected {
                        Task { await store.syncFromCloud() }
                    } else {
                        showingSettingsSheet = true
                    }
                } label: {
                    Image(systemName: store.isCloudConnected ? "icloud.and.arrow.down" : "icloud.slash")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(store.isCloudConnected ? Color.green : OrganizaTheme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(store.isCloudConnected ? Color.green.opacity(0.12) : OrganizaTheme.elevatedBg.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(store.isCloudConnected ? Color.green.opacity(0.4) : OrganizaTheme.border, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help(store.isCloudConnected ? "Sincronizar con Firebase ahora (\(store.cloudUserEmail))" : "Conectar Firebase")

                Button {
                    showingSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(OrganizaTheme.elevatedBg.opacity(0.75))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(OrganizaTheme.border, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("Configuración")
            }
        }
        .padding(.horizontal, 18)
        .frame(height: 54)
        .background(OrganizaTheme.surfaceBg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private func iconGroup(_ tabs: [SidebarTab]) -> some View {
        let activeTab = store.activeTab(for: role)
        ForEach(tabs) { tab in
            let isSelected = activeTab == tab
            let unread = store.unreadCount(for: tab)
            Button {
                store.selectTab(tab, for: role)
            } label: {
                ZStack(alignment: .topTrailing) {
                    BrandTabIcon(tab: tab, isSelected: isSelected, size: 17)
                        .frame(width: 34, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSelected ? OrganizaTheme.elevatedBg : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(isSelected ? OrganizaTheme.borderStrong : Color.clear, lineWidth: 1)
                        )

                    if unread > 0 {
                        Text(unread > 99 ? "99+" : "\(unread)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.red))
                            .offset(x: 4, y: -4)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(.plain)
            .help(store.label(for: tab))
            .contextMenu {
                if tab.isWebTab, let controller = store.controller(for: tab) {
                    Button("Recargar \(store.label(for: tab))") {
                        controller.reload()
                    }
                    if controller.canGoBack {
                        Button("Atrás") {
                            controller.goBack()
                        }
                    }
                    Divider()
                    Button("Reiniciar sesión") {
                        controller.clearSession(reloadURL: store.urlString(for: tab))
                    }
                }
            }
        }
    }
}

import SwiftUI
import AppKit

private final class NativeWindowDragNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
}

private struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        NativeWindowDragNSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct TopBarView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow
    let role: WindowRole
    let isFullScreen: Bool
    @Binding var showingSettingsSheet: Bool
    @State private var showingCalculator = false

    private let managementTabs: [SidebarTab] = [.tasks, .notes, .maintenance]
    private let integrationTabs: [SidebarTab] = [.mail, .odoo, .teams]
    private let whatsappTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]

    var body: some View {
        ZStack {
            WindowDragArea()

            HStack(spacing: 12) {
                // Left Zone: Brand + Divider + Native App Icon Tabs
                HStack(spacing: 12) {
                    HStack(spacing: 7) {
                        Image("OrganizaMark")
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 20, height: 20)

                        Text("Organiza")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                    }

                    Rectangle()
                        .fill(OrganizaTheme.borderStrong.opacity(0.65))
                        .frame(width: 1, height: 18)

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

                Spacer(minLength: 10)

                // Center Zone: Compact Apple-Music-Style YouTube Music Mini Player
                YouTubeMusicTopBarPlayer(role: role)

                Spacer(minLength: 10)

                // Right Zone: Native macOS Utility Toolbar Buttons
                HStack(spacing: 6) {
                    ToolbarIconButton(
                        systemName: "rectangle.split.2x1",
                        isActive: store.isSecondMonitorOpen,
                        activeColor: OrganizaTheme.primaryBlue,
                        helpText: store.isSecondMonitorOpen ? "Cerrar la otra ventana y mantener este monitor" : "Extender a 2 monitores"
                    ) {
                        store.toggleDualMonitor(from: role, openWindow: openWindow)
                    }

                    ToolbarIconButton(
                        systemName: "plus.forwardslash.minus",
                        isActive: showingCalculator,
                        activeColor: Color.orange,
                        helpText: "Calculadora"
                    ) {
                        showingCalculator.toggle()
                    }
                    .popover(isPresented: $showingCalculator, arrowEdge: .bottom) {
                        CalculatorPopoverView()
                    }

                    ToolbarIconButton(
                        systemName: store.isCloudConnected ? "icloud.and.arrow.down" : "icloud.slash",
                        isActive: store.isCloudConnected,
                        activeColor: Color(red: 0.188, green: 0.820, blue: 0.345),
                        helpText: store.isCloudConnected ? "Sincronizar con Firebase ahora (\(store.cloudUserEmail))" : "Conectar Firebase"
                    ) {
                        if store.isCloudConnected {
                            Task { await store.syncFromCloud() }
                        } else {
                            showingSettingsSheet = true
                        }
                    }

                    ToolbarIconButton(
                        systemName: "gearshape",
                        isActive: showingSettingsSheet,
                        activeColor: OrganizaTheme.primaryBlue,
                        helpText: "Configuración"
                    ) {
                        showingSettingsSheet = true
                    }
                }
            }
            .padding(.leading, isFullScreen ? 18 : 78)
            .padding(.trailing, 16)
        }
        .frame(height: 52)
        .background(.bar)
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
            TopBarTabButton(
                tab: tab,
                isSelected: isSelected,
                unreadCount: unread,
                label: store.label(for: tab),
                onSelect: {
                    store.selectTab(tab, for: role)
                },
                controller: tab.isWebTab ? store.controller(for: tab) : nil,
                reloadURL: store.urlString(for: tab)
            )
        }
    }
}

private struct TopBarTabButton: View {
    let tab: SidebarTab
    let isSelected: Bool
    let unreadCount: Int
    let label: String
    let onSelect: () -> Void
    let controller: IsolatedWebController?
    let reloadURL: String

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    BrandTabIcon(tab: tab, isSelected: isSelected, size: 22)
                }
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            isSelected
                                ? Color.white.opacity(0.13)
                                : (isHovered ? Color.white.opacity(0.06) : Color.clear)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isSelected ? Color.white.opacity(0.16) : Color.clear, lineWidth: 1)
                )
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Capsule()
                            .fill(OrganizaTheme.primaryBlue)
                            .frame(width: 12, height: 2.5)
                            .offset(y: 4)
                    }
                }

                if unreadCount > 0 {
                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                        .overlay(Capsule().stroke(Color(red: 0.11, green: 0.12, blue: 0.14), lineWidth: 1))
                        .offset(x: 4, y: -3)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(label)
        .contextMenu {
            if let controller {
                Button("Recargar \(label)") {
                    controller.reload()
                }
                if controller.canGoBack {
                    Button("Atrás") {
                        controller.goBack()
                    }
                }
                Divider()
                Button("Reiniciar sesión") {
                    controller.clearSession(reloadURL: reloadURL)
                }
            }
        }
    }
}

private struct ToolbarIconButton: View {
    let systemName: String
    let isActive: Bool
    let activeColor: Color
    let helpText: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isActive ? activeColor : OrganizaTheme.textPrimary.opacity(0.88))
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            isActive
                                ? activeColor.opacity(0.16)
                                : (isHovered ? Color.white.opacity(0.08) : Color.clear)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isActive ? activeColor.opacity(0.45) : Color.clear, lineWidth: 1)
                )
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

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
    let isFullScreen: Bool
    @Binding var showingSettingsSheet: Bool
    @State private var showingDownloadsPopover = false

    private let whatsappTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]

    private var appVersionLabel: String {
        let short = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "1.1.0"
        return short.isEmpty ? "v1.1.0" : "v\(short)"
    }

    var body: some View {
        ZStack {
            WindowDragArea()

            HStack(spacing: 16) {
                // Left Zone: WhatsApp + Brand + Divider + 3 Colored WhatsApp Accounts
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("WhatsApp +")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .lineLimit(1)

                        Text(appVersionLabel)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.85))
                            .lineLimit(1)
                    }

                    Rectangle()
                        .fill(OrganizaTheme.borderStrong.opacity(0.65))
                        .frame(width: 1, height: 20)

                    HStack(spacing: 14) {
                        iconGroup(whatsappTabs)
                    }
                }

                Spacer(minLength: 16)

                // Right Zone: Native macOS Utility Toolbar Buttons
                HStack(spacing: 8) {
                    ToolbarIconButton(
                        actionType: .globalSearch,
                        isActive: store.showingGlobalSearchPopover,
                        showsActiveIndicator: true,
                        indicatorColor: Color(red: 0.353, green: 0.784, blue: 0.980),
                        helpText: "Buscador global entre cuentas (⌘⇧K)"
                    ) {
                        store.openGlobalSearchModal()
                    }
                    .popover(isPresented: $store.showingGlobalSearchPopover, arrowEdge: .bottom) {
                        GlobalSearchPopoverView()
                            .environmentObject(store)
                    }

                    ToolbarIconButton(
                        actionType: .newChat,
                        isActive: store.showingNewChatPopover,
                        showsActiveIndicator: true,
                        indicatorColor: OrganizaTheme.whatsappGreen,
                        helpText: "Abrir chat sin guardar contacto (⌘⇧N)"
                    ) {
                        store.openNewChatModal()
                    }
                    .popover(isPresented: $store.showingNewChatPopover, arrowEdge: .bottom) {
                        NewChatPopoverView()
                            .environmentObject(store)
                    }

                    ToolbarIconButton(
                        actionType: .quickReplies,
                        isActive: store.showingQuickRepliesPopover,
                        showsActiveIndicator: true,
                        indicatorColor: Color(red: 1.0, green: 0.702, blue: 0.251),
                        helpText: "Respuestas rápidas (⌘⇧R)"
                    ) {
                        store.openQuickRepliesModal()
                    }
                    .popover(isPresented: $store.showingQuickRepliesPopover, arrowEdge: .bottom) {
                        QuickRepliesPopoverView()
                            .environmentObject(store)
                    }

                    ToolbarIconButton(
                        actionType: .splitView,
                        isActive: store.isSplitViewEnabled,
                        showsActiveIndicator: true,
                        indicatorColor: Color(red: 0.196, green: 0.678, blue: 0.902),
                        helpText: store.isSplitViewEnabled
                            ? "Salir de Vista dividida (⌘⇧D)"
                            : "Vista dividida: 2 cuentas lado a lado (⌘⇧D)"
                    ) {
                        store.toggleSplitView()
                    }

                    ToolbarIconButton(
                        actionType: .privacyMode,
                        isActive: store.isPrivacyModeEnabled,
                        showsActiveIndicator: true,
                        indicatorColor: Color(red: 0.749, green: 0.353, blue: 0.949),
                        helpText: store.isPrivacyModeEnabled ? "Desactivar Modo Privacidad (⌘⇧P)" : "Activar Modo Privacidad / Blur (⌘⇧P)"
                    ) {
                        store.togglePrivacyMode()
                    }

                    ToolbarIconButton(
                        actionType: .downloads,
                        isActive: showingDownloadsPopover,
                        showsActiveIndicator: true,
                        indicatorColor: OrganizaTheme.primaryBlue,
                        badgeCount: store.downloadHistory.count,
                        helpText: "Historial reciente de descargas"
                    ) {
                        showingDownloadsPopover.toggle()
                    }
                    .popover(isPresented: $showingDownloadsPopover, arrowEdge: .bottom) {
                        DownloadsPopoverView()
                            .environmentObject(store)
                    }

                    ToolbarIconButton(
                        actionType: .settings,
                        isActive: showingSettingsSheet,
                        showsActiveIndicator: true,
                        indicatorColor: OrganizaTheme.primaryBlue,
                        helpText: "Configuración"
                    ) {
                        showingSettingsSheet = true
                    }
                }
            }
            .padding(.leading, isFullScreen ? 20 : 86)
            .padding(.trailing, 18)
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
        let activeTab = store.activeCommandTab
        ForEach(tabs) { tab in
            let isFocused = activeTab == tab
            let isVisibleInWorkspace = store.isTabCurrentlyVisible(tab)
            let unread = store.unreadCount(for: tab)
            let isDnd = store.isDnd(for: tab)
            TopBarTabButton(
                tab: tab,
                isSelected: isFocused,
                isVisibleInWorkspace: isVisibleInWorkspace,
                unreadCount: unread,
                isDnd: isDnd,
                label: store.label(for: tab),
                colorKey: store.accountColor(for: tab),
                onSelect: {
                    store.selectTab(tab)
                },
                onOpenInSplitRight: {
                    store.setRightSplitTab(tab)
                },
                onRename: { newName in
                    store.renameTab(tab, to: newName)
                },
                onOpenSettings: {
                    showingSettingsSheet = true
                },
                onToggleDnd: {
                    store.toggleDnd(for: tab)
                },
                controller: store.controller(for: tab),
                reloadURL: store.urlString(for: tab),
                canSuspend: !store.isTabCurrentlyVisible(tab) && store.isTabLoadedInMemory(tab),
                onSuspend: {
                    store.suspendWebTab(tab)
                }
            )
        }
    }
}

private struct TopBarTabButton: View {
    let tab: SidebarTab
    let isSelected: Bool
    let isVisibleInWorkspace: Bool
    let unreadCount: Int
    let isDnd: Bool
    let label: String
    let colorKey: AccountColorKey
    let onSelect: () -> Void
    let onOpenInSplitRight: () -> Void
    let onRename: (String) -> Void
    let onOpenSettings: () -> Void
    let onToggleDnd: () -> Void
    let controller: IsolatedWebController?
    let reloadURL: String
    let canSuspend: Bool
    let onSuspend: () -> Void

    @State private var isHovered = false
    @State private var showingRenamePopover = false
    @State private var draftLabel = ""
    @FocusState private var renameFieldFocused: Bool

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    BrandTabIcon(tab: tab, isSelected: isSelected, colorKey: colorKey, size: 22)

                    if unreadCount > 0 && !isDnd {
                        Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                            .overlay(Capsule().stroke(Color(red: 0.11, green: 0.12, blue: 0.14), lineWidth: 1))
                            .offset(x: 5, y: -4)
                            .allowsHitTesting(false)
                    }
                }

                Text(label)
                    .font(.system(size: 12, weight: (isSelected || isVisibleInWorkspace) ? .semibold : .medium))
                    .foregroundStyle((isSelected || isVisibleInWorkspace) ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if isDnd {
                    Image(systemName: "bell.slash.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Color(red: 1.0, green: 0.624, blue: 0.039))
                        .help("No molestar activo")
                }
            }
            .padding(.horizontal, 13)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.white.opacity(0.14)
                            : (isVisibleInWorkspace
                                ? Color.white.opacity(0.08)
                                : (isHovered ? Color.white.opacity(0.06) : Color.clear))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? colorKey.accentColor.opacity(0.55)
                            : (isVisibleInWorkspace ? colorKey.accentColor.opacity(0.32) : Color.clear),
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: isSelected)
        .animation(.easeOut(duration: 0.14), value: isVisibleInWorkspace)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(isDnd ? "\(label) (No molestar activo)" : label)
        .popover(isPresented: $showingRenamePopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(colorKey.accentColor)
                        .frame(width: 8, height: 8)
                    Text("Nombre de la cuenta")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                }

                TextField(tab.defaultTitle, text: $draftLabel)
                    .textFieldStyle(.roundedBorder)
                    .focused($renameFieldFocused)
                    .onSubmit {
                        onRename(draftLabel)
                        showingRenamePopover = false
                    }

                HStack {
                    Button("Cancelar") {
                        showingRenamePopover = false
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()

                    Button("Guardar") {
                        onRename(draftLabel)
                        showingRenamePopover = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .controlSize(.small)
                }
            }
            .padding(12)
            .frame(width: 240)
            .background(OrganizaTheme.surfaceBg)
            .onAppear {
                draftLabel = label
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    renameFieldFocused = true
                }
            }
        }
        .contextMenu {
            Button("Abrir en Vista dividida (panel derecho)") {
                onOpenInSplitRight()
            }
            Button("Renombrar cuenta…") {
                draftLabel = label
                showingRenamePopover = true
            }
            Button("Cambiar color y configuración…") {
                onOpenSettings()
            }
            Divider()
            Button(isDnd ? "Activar notificaciones" : "Silenciar notificaciones (No molestar)") {
                onToggleDnd()
            }
            if let controller {
                Divider()
                Button("Recargar \(label)") {
                    controller.reload()
                }
                if controller.canGoBack {
                    Button("Atrás") {
                        controller.goBack()
                    }
                }
                if canSuspend {
                    Button("Suspender para ahorrar RAM") {
                        onSuspend()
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
    let actionType: UtilityBarAction
    let isActive: Bool
    let showsActiveIndicator: Bool
    let indicatorColor: Color
    var badgeCount: Int = 0
    let helpText: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let highlighted = showsActiveIndicator && isActive
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    UtilityBarTileIcon(action: actionType, isActive: isActive, size: 22)
                }
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            highlighted
                                ? Color.white.opacity(0.13)
                                : (isHovered ? Color.white.opacity(0.06) : Color.clear)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(highlighted ? Color.white.opacity(0.16) : Color.clear, lineWidth: 1)
                )
                .overlay(alignment: .bottom) {
                    if highlighted {
                        Capsule()
                            .fill(indicatorColor)
                            .frame(width: 12, height: 2.5)
                            .offset(y: 4)
                    }
                }

                if badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 0.5)
                        .background(Capsule().fill(OrganizaTheme.primaryBlue))
                        .overlay(Capsule().stroke(Color(red: 0.11, green: 0.12, blue: 0.14), lineWidth: 1))
                        .offset(x: 3, y: -2)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: highlighted)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(helpText)
    }
}

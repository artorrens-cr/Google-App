import SwiftUI
import AppKit

private struct WindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void
    let onFullScreenChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onResolve: onResolve, onFullScreenChange: onFullScreenChange)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                configureWindow(window, coordinator: context.coordinator)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                configureWindow(window, coordinator: context.coordinator)
            }
        }
    }

    private func configureWindow(_ window: NSWindow, coordinator: Coordinator) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.backgroundColor = NSColor(red: 0.086, green: 0.090, blue: 0.102, alpha: 1.0)
        window.isMovableByWindowBackground = false
        coordinator.attach(to: window)
    }

    final class Coordinator {
        private weak var observedWindow: NSWindow?
        private var observers: [NSObjectProtocol] = []
        let onResolve: (NSWindow) -> Void
        let onFullScreenChange: (Bool) -> Void

        init(onResolve: @escaping (NSWindow) -> Void, onFullScreenChange: @escaping (Bool) -> Void) {
            self.onResolve = onResolve
            self.onFullScreenChange = onFullScreenChange
        }

        deinit {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        func attach(to window: NSWindow) {
            guard observedWindow !== window else { return }
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
            observers.removeAll()
            observedWindow = window
            let initialFullScreen = window.styleMask.contains(.fullScreen)
            DispatchQueue.main.async { [onResolve, onFullScreenChange] in
                onResolve(window)
                onFullScreenChange(initialFullScreen)
            }

            let enterObs = NotificationCenter.default.addObserver(
                forName: NSWindow.didEnterFullScreenNotification,
                object: window,
                queue: .main
            ) { [onFullScreenChange] _ in
                onFullScreenChange(true)
            }
            let exitObs = NotificationCenter.default.addObserver(
                forName: NSWindow.didExitFullScreenNotification,
                object: window,
                queue: .main
            ) { [onFullScreenChange] _ in
                onFullScreenChange(false)
            }
            observers = [enterObs, exitObs]
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var showingSettingsSheet = false
    @State private var isFullScreen = false

    private let webTabs: [SidebarTab] = [.whatsapp1, .whatsapp2, .whatsapp3]
    private let splitDividerWidth: CGFloat = 6

    private var windowTitleText: String {
        if store.isSplitViewEnabled {
            return "\(store.label(for: store.selectedTab)) · \(store.label(for: store.secondarySplitTab)) — WhatsApp +"
        }
        return "\(store.label(for: store.selectedTab)) — WhatsApp +"
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(
                isFullScreen: isFullScreen,
                showingSettingsSheet: $showingSettingsSheet
            )

            // Top accent line (single account color, or split 2-color bar in Split View)
            if store.isSplitViewEnabled {
                GeometryReader { geo in
                    let usable = max(0, geo.size.width - splitDividerWidth)
                    let leftW = floor(usable * store.splitRatio)
                    let rightW = max(0, usable - leftW)
                    HStack(spacing: 0) {
                        Rectangle()
                            .fill(store.accountColor(for: store.selectedTab).accentColor)
                            .frame(width: leftW)
                        Rectangle()
                            .fill(OrganizaTheme.borderStrong)
                            .frame(width: splitDividerWidth)
                        Rectangle()
                            .fill(store.accountColor(for: store.secondarySplitTab).accentColor)
                            .frame(width: rightW)
                    }
                }
                .frame(height: 2.5)
            } else {
                Rectangle()
                    .fill(store.accountColor(for: store.selectedTab).accentColor)
                    .frame(height: 2.5)
            }

            ZStack(alignment: .top) {
                GeometryReader { geo in
                    let usableWidth = max(400, geo.size.width - splitDividerWidth)
                    let leftWidth = floor(usableWidth * store.splitRatio)
                    let rightWidth = max(200, usableWidth - leftWidth)

                    ZStack(alignment: .topLeading) {
                        ForEach(webTabs) { tab in
                            if let controller = store.controller(for: tab),
                               let sessionId = store.webSessionUUIDs[tab] {
                                let isLeft = store.selectedTab == tab
                                let isRight = store.isSplitViewEnabled && store.secondarySplitTab == tab
                                let isPaneVisible = store.isSplitViewEnabled ? (isLeft || isRight) : isLeft
                                let isFocused = store.isSplitViewEnabled ? (store.activeCommandTab == tab) : isLeft
                                let paneWidth = store.isSplitViewEnabled
                                    ? (isRight ? rightWidth : leftWidth)
                                    : geo.size.width
                                let paneX = (store.isSplitViewEnabled && isRight)
                                    ? (leftWidth + splitDividerWidth)
                                    : 0

                                VStack(spacing: 0) {
                                    if store.isSplitViewEnabled {
                                        SplitPaneHeaderBar(
                                            tab: tab,
                                            isLeftPane: isLeft,
                                            isFocused: isFocused,
                                            unreadCount: store.unreadCount(for: tab),
                                            label: store.label(for: tab),
                                            colorKey: store.accountColor(for: tab),
                                            allTabs: webTabs,
                                            tabLabel: { store.label(for: $0) },
                                            tabColor: { store.accountColor(for: $0).accentColor },
                                            onFocus: {
                                                store.focusPaneTab(tab)
                                            },
                                            onSelectAccount: { picked in
                                                if isLeft {
                                                    store.setLeftSplitTab(picked)
                                                } else {
                                                    store.setRightSplitTab(picked)
                                                }
                                            },
                                            onSwapPanes: {
                                                store.swapSplitPanes()
                                            },
                                            onCloseSplit: {
                                                store.setSplitViewEnabled(false)
                                            }
                                        )
                                    }

                                    WebWorkspaceContainer(
                                        controller: controller,
                                        title: store.label(for: tab),
                                        configuredURL: store.urlString(for: tab),
                                        sessionUUID: sessionId,
                                        isConfigurableURL: false,
                                        isActive: isPaneVisible,
                                        allowsAutoFirstResponder: !store.isSplitViewEnabled || isFocused,
                                        onFocusInteraction: {
                                            store.focusPaneTab(tab)
                                        },
                                        onUpdateConfiguredURL: { _ in }
                                    )
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .frame(width: paneWidth, height: geo.size.height)
                                .offset(x: paneX, y: 0)
                                .opacity(isPaneVisible ? 1 : 0)
                                .allowsHitTesting(isPaneVisible)
                                .zIndex(isPaneVisible ? (isFocused ? 2 : 1) : 0)
                            }
                        }

                        if store.isSplitViewEnabled {
                            SplitPaneDivider(
                                splitRatio: store.splitRatio,
                                totalWidth: geo.size.width,
                                dividerWidth: splitDividerWidth,
                                onDrag: { ratio in
                                    store.setSplitRatio(ratio, persist: false)
                                },
                                onEnd: { ratio in
                                    store.setSplitRatio(ratio, persist: true)
                                },
                                onReset: {
                                    store.setSplitRatio(0.5, persist: true)
                                }
                            )
                            .frame(width: splitDividerWidth, height: geo.size.height)
                            .offset(x: leftWidth, y: 0)
                            .zIndex(5)
                        }
                    }
                }

                if store.isPrivacyModeEnabled {
                    HStack(spacing: 8) {
                        Image(systemName: "eye.slash.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(red: 0.820, green: 0.498, blue: 0.976))

                        Text("Modo Privacidad activo · Pasa el cursor para revelar")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        Button("Desactivar") {
                            store.setPrivacyMode(false)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color(red: 0.749, green: 0.353, blue: 0.949).opacity(0.45), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
                    .padding(.top, store.isSplitViewEnabled ? 38 : 10)
                    .zIndex(10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(OrganizaTheme.canvasBg)
        .background(
            WindowAccessor(
                onResolve: { window in
                    store.registerMainWindow(window)
                },
                onFullScreenChange: { full in
                    isFullScreen = full
                }
            )
        )
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsSheet()
                .environmentObject(store)
        }
        .sheet(item: $store.pendingDeepLink) { link in
            DeepLinkAccountChooserSheet(link: link)
                .environmentObject(store)
        }
        .navigationTitle(windowTitleText)
    }
}

private struct SplitPaneHeaderBar: View {
    let tab: SidebarTab
    let isLeftPane: Bool
    let isFocused: Bool
    let unreadCount: Int
    let label: String
    let colorKey: AccountColorKey
    let allTabs: [SidebarTab]
    let tabLabel: (SidebarTab) -> String
    let tabColor: (SidebarTab) -> Color
    let onFocus: () -> Void
    let onSelectAccount: (SidebarTab) -> Void
    let onSwapPanes: () -> Void
    let onCloseSplit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(allTabs) { option in
                    Button {
                        onSelectAccount(option)
                    } label: {
                        HStack {
                            Text(tabLabel(option))
                            if option == tab {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(colorKey.accentColor)
                        .frame(width: 7, height: 7)

                    Text(label)
                        .font(.system(size: 11.5, weight: isFocused ? .semibold : .medium))
                        .foregroundStyle(isFocused ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                        .lineLimit(1)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isFocused ? Color.white.opacity(0.09) : Color.white.opacity(0.04))
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            if unreadCount > 0 {
                Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
            }

            if isFocused {
                Text("Activa")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(colorKey.accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(colorKey.accentColor.opacity(0.14))
                    )
            }

            Spacer()

            if isLeftPane {
                Button {
                    onSwapPanes()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Intercambiar paneles izquierdo y derecho")
            } else {
                Button {
                    onCloseSplit()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("Cerrar")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Salir de Vista dividida (⌘⇧D)")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 29)
        .background(OrganizaTheme.surfaceBg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onFocus()
        }
    }
}

private struct SplitPaneDivider: View {
    let splitRatio: CGFloat
    let totalWidth: CGFloat
    let dividerWidth: CGFloat
    let onDrag: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void
    let onReset: () -> Void

    @State private var isHovered = false
    @State private var dragStartRatio: CGFloat? = nil

    var body: some View {
        ZStack {
            Rectangle()
                .fill(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(isHovered ? OrganizaTheme.primaryBlue.opacity(0.65) : OrganizaTheme.borderStrong)
                .frame(width: isHovered ? 2 : 1)

            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(isHovered ? OrganizaTheme.textPrimary.opacity(0.75) : OrganizaTheme.textSecondary.opacity(0.45))
                .frame(width: 3, height: 28)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture(count: 2) {
            onReset()
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let base = dragStartRatio ?? splitRatio
                    if dragStartRatio == nil {
                        dragStartRatio = base
                    }
                    let usable = max(400, totalWidth - dividerWidth)
                    let newRatio = base + (value.translation.width / usable)
                    onDrag(newRatio)
                }
                .onEnded { value in
                    let base = dragStartRatio ?? splitRatio
                    let usable = max(400, totalWidth - dividerWidth)
                    let newRatio = base + (value.translation.width / usable)
                    dragStartRatio = nil
                    onEnd(newRatio)
                }
        )
        .help("Arrastra para ajustar ancho · Doble clic para centrar (50/50)")
    }
}

private struct DeepLinkAccountChooserSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    let link: WhatsAppDeepLink
    @State private var rememberChoice = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(OrganizaTheme.whatsappGreen.opacity(0.18))
                        .frame(width: 34, height: 34)
                    Image(systemName: "link.badge.plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.whatsappGreen)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Abrir enlace de WhatsApp")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Elige en qué cuenta quieres abrir este chat")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                if !link.formattedPhone.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.whatsappGreen)
                        Text(link.formattedPhone)
                            .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                    }
                } else {
                    Text(link.rawURL)
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .lineLimit(2)
                }

                if !link.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Mensaje: «\(link.text)»")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .lineLimit(3)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(OrganizaTheme.canvasBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(OrganizaTheme.border, lineWidth: 1)
            )

            VStack(spacing: 8) {
                ForEach(SidebarTab.mainBarTabs) { tab in
                    let color = store.accountColor(for: tab).accentColor
                    let isCurrent = store.activeCommandTab == tab
                    Button {
                        store.openDeepLink(link, in: tab, rememberChoice: rememberChoice)
                    } label: {
                        HStack(spacing: 10) {
                            BrandTabIcon(tab: tab, isSelected: isCurrent, colorKey: store.accountColor(for: tab), size: 22)

                            Text(store.label(for: tab))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)

                            if isCurrent {
                                Text("Activa")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(color)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(color.opacity(0.16)))
                            }

                            Spacer()

                            Image(systemName: "arrow.right.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(color)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isCurrent ? Color.white.opacity(0.10) : Color.white.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(isCurrent ? color.opacity(0.55) : OrganizaTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Toggle("Usar siempre la cuenta que elija para próximos enlaces", isOn: $rememberChoice)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .foregroundStyle(OrganizaTheme.textSecondary)

            HStack {
                Spacer()
                Button("Cancelar") {
                    store.dismissPendingDeepLink()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 400)
        .background(OrganizaTheme.surfaceBg)
    }
}

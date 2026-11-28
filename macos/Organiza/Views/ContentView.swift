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
    let role: WindowRole
    @State private var showingSettingsSheet = false
    @State private var isFullScreen = false

    private let webTabs: [SidebarTab] = [.odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3]

    private var currentTab: SidebarTab {
        store.activeTab(for: role)
    }

    private var otherTab: SidebarTab {
        store.activeTab(for: role == .primary ? .secondary : .primary)
    }

    private var isYouTubeDropdownVisibleHere: Bool {
        store.showYouTubeMusicBrowser && store.youtubeMusicDropdownRole == role
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(
                role: role,
                isFullScreen: isFullScreen,
                showingSettingsSheet: $showingSettingsSheet
            )

            ZStack(alignment: .top) {
                ZStack {
                    Group {
                        switch currentTab {
                        case .tasks:
                            TasksView()
                        case .notes:
                            NotesView()
                        case .maintenance:
                            MaintenanceView()
                        case .mail:
                            if store.isSecondMonitorOpen && otherTab == .mail {
                                ContentUnavailableView(
                                    "Abierto en la otra ventana",
                                    systemImage: "rectangle.split.2x1",
                                    description: Text("El módulo de Correo se está mostrando en la otra ventana.")
                                )
                                .overlay(alignment: .bottom) {
                                    Button("Traer a esta ventana") {
                                        store.selectTab(.mail, for: role)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(OrganizaTheme.primaryBlue)
                                    .padding(.bottom, 40)
                                }
                            } else {
                                MailWorkspaceView()
                            }
                        default:
                            EmptyView()
                        }
                    }
                    .opacity((currentTab.isWebTab || currentTab == .browser) ? 0 : 1)
                    .allowsHitTesting(!currentTab.isWebTab && currentTab != .browser)

                    if store.isSecondMonitorOpen && otherTab == .browser && currentTab == .browser {
                        ContentUnavailableView(
                            "Abierto en la otra ventana",
                            systemImage: "rectangle.split.2x1",
                            description: Text("El Navegador se está mostrando en la otra ventana.")
                        )
                        .overlay(alignment: .bottom) {
                            Button("Traer a esta ventana") {
                                store.selectTab(.browser, for: role)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(OrganizaTheme.primaryBlue)
                            .padding(.bottom, 40)
                        }
                    } else if !(store.isSecondMonitorOpen && otherTab == .browser) && (role == .primary || currentTab == .browser) {
                        SafariBrowserView(
                            browser: store.safariBrowser,
                            refreshNonce: store.webHostRefreshNonce
                        )
                        .opacity(currentTab == .browser ? 1 : 0)
                        .allowsHitTesting(currentTab == .browser)
                        .zIndex(currentTab == .browser ? 1 : 0)
                    }

                    ForEach(webTabs) { tab in
                        if store.isSecondMonitorOpen && otherTab == tab && currentTab == tab {
                            ContentUnavailableView(
                                "Abierto en la otra ventana",
                                systemImage: "rectangle.split.2x1",
                                description: Text("Esta pestaña se está mostrando en la otra ventana.")
                            )
                            .overlay(alignment: .bottom) {
                                Button("Traer a esta ventana") {
                                    store.selectTab(tab, for: role)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(OrganizaTheme.primaryBlue)
                                .padding(.bottom, 40)
                            }
                        } else if !(store.isSecondMonitorOpen && otherTab == tab),
                                  (role == .primary || currentTab == tab),
                                  let controller = store.controller(for: tab),
                                  let sessionId = store.webSessionUUIDs[tab] {
                            WebWorkspaceContainer(
                                controller: controller,
                                title: store.label(for: tab),
                                configuredURL: store.urlString(for: tab),
                                sessionUUID: sessionId,
                                isConfigurableURL: (tab == .odoo || tab == .teams),
                                isActive: currentTab == tab,
                                refreshNonce: store.webHostRefreshNonce,
                                onUpdateConfiguredURL: { newURL in
                                    var updated = store.settings
                                    if tab == .odoo {
                                        updated.odooURL = newURL
                                    } else if tab == .teams {
                                        updated.teamsURL = newURL
                                    }
                                    store.updateSettings(updated)
                                }
                            )
                            .opacity(currentTab == tab ? 1 : 0)
                            .allowsHitTesting(currentTab == tab)
                            .zIndex(currentTab == tab ? 1 : 0)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)

                if isYouTubeDropdownVisibleHere {
                    YouTubeMusicBrowserPanel()
                        .frame(width: 430, height: 520)
                        .padding(.top, 10)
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
                    store.registerWindow(window, role: role)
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
    }
}

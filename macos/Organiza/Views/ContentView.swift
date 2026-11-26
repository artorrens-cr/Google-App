import SwiftUI
import AppKit

private struct WindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                onResolve(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                onResolve(window)
            }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    let role: WindowRole
    @State private var showingSettingsSheet = false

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
            TopBarView(role: role, showingSettingsSheet: $showingSettingsSheet)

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
                            if store.isSecondMonitorOpen && otherTab == .mail && role == .secondary {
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
                        case .browser:
                            if store.isSecondMonitorOpen && otherTab == .browser && role == .secondary {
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
                            } else {
                                BrowserWorkspaceView(browserManager: store.browserManager)
                            }
                        default:
                            EmptyView()
                        }
                    }
                    .opacity(currentTab.isWebTab ? 0 : 1)
                    .allowsHitTesting(!currentTab.isWebTab)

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
                                  let controller = store.controller(for: tab),
                                  let sessionId = store.webSessionUUIDs[tab] {
                            WebWorkspaceContainer(
                                controller: controller,
                                title: store.label(for: tab),
                                configuredURL: store.urlString(for: tab),
                                sessionUUID: sessionId,
                                isConfigurableURL: (tab == .odoo || tab == .teams),
                                isActive: currentTab == tab,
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

                // Dropdown YouTube Music panel anchored beneath the active window's top bar
                if isYouTubeDropdownVisibleHere {
                    YouTubeMusicBrowserPanel()
                        .frame(width: 430, height: 520)
                        .padding(.top, 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)
        }
        .background(OrganizaTheme.canvasBg)
        .background(
            WindowAccessor { window in
                store.registerWindow(window, role: role)
            }
        )
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsSheet()
                .environmentObject(store)
        }
    }
}

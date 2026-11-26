import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var showingSettingsSheet = false

    private let webTabs: [SidebarTab] = [.odoo, .teams, .whatsapp1, .whatsapp2, .whatsapp3]

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(showingSettingsSheet: $showingSettingsSheet)

            ZStack(alignment: .bottomLeading) {
                ZStack {
                    Group {
                        switch store.selectedTab {
                        case .tasks:
                            TasksView()
                        case .notes:
                            NotesView()
                        case .maintenance:
                            MaintenanceView()
                        default:
                            EmptyView()
                        }
                    }
                    .opacity(store.selectedTab.isWebTab ? 0 : 1)
                    .allowsHitTesting(!store.selectedTab.isWebTab)

                    ForEach(webTabs) { tab in
                        if store.isSecondMonitorOpen && store.secondaryTab == tab {
                            if store.selectedTab == tab {
                                ContentUnavailableView(
                                    "Abierto en el Monitor 2",
                                    systemImage: "rectangle.split.2x1",
                                    description: Text("Esta pestaña se está mostrando en la ventana del segundo monitor.")
                                )
                                .overlay(alignment: .bottom) {
                                    Button("Traer a la ventana principal") {
                                        store.selectMainTab(tab)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(OrganizaTheme.primaryBlue)
                                    .padding(.bottom, 40)
                                }
                            }
                        } else if let controller = store.controller(for: tab),
                                  let sessionId = store.webSessionUUIDs[tab] {
                            WebWorkspaceContainer(
                                controller: controller,
                                title: store.label(for: tab),
                                configuredURL: store.urlString(for: tab),
                                sessionUUID: sessionId,
                                isConfigurableURL: (tab == .odoo || tab == .teams),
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
                            .opacity(store.selectedTab == tab ? 1 : 0)
                            .allowsHitTesting(store.selectedTab == tab)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)

                // Keep YouTube Music WebView alive continuously in memory while toggling visibility
                YouTubeMusicBrowserPanel()
                    .frame(
                        width: store.showYouTubeMusicBrowser ? 430 : 0,
                        height: store.showYouTubeMusicBrowser ? 520 : 0
                    )
                    .opacity(store.showYouTubeMusicBrowser ? 1 : 0)
                    .allowsHitTesting(store.showYouTubeMusicBrowser)
                    .clipped()
                    .padding(store.showYouTubeMusicBrowser ? 16 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)

            // Always-visible YouTube Music Mini Player Bar
            YouTubeMusicMiniBarView(showingSettingsSheet: $showingSettingsSheet)
        }
        .background(OrganizaTheme.canvasBg)
        .sheet(isPresented: $showingSettingsSheet) {
            SettingsSheet()
                .environmentObject(store)
        }
    }
}

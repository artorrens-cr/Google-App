import SwiftUI
import AppKit

struct SecondaryWindowView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var didPosition = false

    private var activeTab: SidebarTab {
        store.secondaryTab ?? .teams
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Monitor 2")
                    .font(.headline.weight(.semibold))

                Spacer()

                HStack(spacing: 6) {
                    ForEach(SidebarTab.mainBarTabs) { tab in
                        let isSelected = activeTab == tab
                        let count = store.unreadCount(for: tab)
                        Button {
                            store.selectSecondaryTab(tab)
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                ZStack(alignment: .bottomTrailing) {
                                    Image(systemName: tab.systemImage)
                                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .frame(width: 34, height: 30)

                                    if let idx = tab.whatsappIndex {
                                        Text(idx)
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                                            .padding(.trailing, 4)
                                            .padding(.bottom, 2)
                                    }
                                }
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(isSelected ? OrganizaTheme.elevatedBg : Color.clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(isSelected ? OrganizaTheme.borderStrong : Color.clear, lineWidth: 1)
                                )

                                if count > 0 {
                                    Text(count > 99 ? "99+" : "\(count)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.red))
                                        .offset(x: 4, y: -4)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help(store.label(for: tab))
                    }
                }

                Spacer()

                Button("Ajustar al Monitor 2") {
                    if let win = NSApplication.shared.windows.first(where: { $0.title.contains("Monitor 2") }) {
                        store.positionSecondaryWindow(win)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            ZStack {
                if activeTab == .tasks {
                    TasksView()
                } else if activeTab == .notes {
                    NotesView()
                } else if activeTab == .maintenance {
                    MaintenanceView()
                } else if store.selectedTab == activeTab {
                    ContentUnavailableView(
                        "Abierto en la ventana principal",
                        systemImage: "macwindow.on.rectangle",
                        description: Text("Esta pestaña web está visible ahora mismo en el Monitor 1. Cambia de pestaña en el Monitor 1 o mueve esta vista aquí.")
                    )
                    .overlay(alignment: .bottom) {
                        Button("Traer al Monitor 2") {
                            store.selectSecondaryTab(activeTab)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OrganizaTheme.primaryBlue)
                        .padding(.bottom, 40)
                    }
                } else if let controller = store.controller(for: activeTab),
                          let sessionId = store.webSessionUUIDs[activeTab] {
                    WebWorkspaceContainer(
                        controller: controller,
                        title: store.label(for: activeTab),
                        configuredURL: store.urlString(for: activeTab),
                        sessionUUID: sessionId,
                        isConfigurableURL: (activeTab == .odoo || activeTab == .teams),
                        onUpdateConfiguredURL: { newURL in
                            var updated = store.settings
                            if activeTab == .odoo {
                                updated.odooURL = newURL
                            } else if activeTab == .teams {
                                updated.teamsURL = newURL
                            }
                            store.updateSettings(updated)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)
        }
        .background(OrganizaTheme.canvasBg)
        .preferredColorScheme(.dark)
        .onAppear {
            store.isSecondMonitorOpen = true
            if !didPosition {
                didPosition = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    if let win = NSApplication.shared.windows.first(where: { $0.title.contains("Monitor 2") }) {
                        store.positionSecondaryWindow(win)
                    }
                }
            }
        }
        .onDisappear {
            store.isSecondMonitorOpen = false
        }
    }
}

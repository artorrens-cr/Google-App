import SwiftUI
import AppKit

final class OrganizaAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let appIcon = NSImage(named: "AppIcon") {
            NSApplication.shared.applicationIconImage = appIcon
        } else if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
                  let icnsImage = NSImage(contentsOf: icnsURL) {
            NSApplication.shared.applicationIconImage = icnsImage
        }
    }
}

@main
struct OrganizaApp: App {
    @NSApplicationDelegateAdaptor(OrganizaAppDelegate.self) private var appDelegate
    @StateObject private var store = WorkspaceStore()

    var body: some Scene {
        WindowGroup("Organiza", id: "main") {
            ContentView(role: .primary)
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandMenu("Espacios") {
                ForEach(Array(SidebarTab.mainBarTabs.enumerated()), id: \.element.id) { index, tab in
                    if index < 9, let key = "\(index + 1)".first {
                        Button(store.label(for: tab)) {
                            store.selectMainTab(tab)
                        }
                        .keyboardShortcut(KeyEquivalent(key), modifiers: .command)
                    }
                }
                Divider()
                Button("Recargar pestaña actual") {
                    let active = store.selectedTab
                    if active == .browser {
                        store.safariBrowser.reloadOrStopActiveTab()
                    } else if active == .mail {
                        store.mailController(for: store.selectedMailAccount)?.reload()
                    } else if active.isWebTab {
                        store.controller(for: active)?.reload()
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
            }

            CommandMenu("Navegador") {
                Button("Nueva pestaña") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.createTab(initialURL: "", select: true)
                    store.safariBrowser.triggerAddressBarFocus()
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("Cerrar pestaña del navegador") {
                    if store.selectedTab == .browser {
                        store.safariBrowser.closeActiveTab()
                    }
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])

                Button("Ir a barra de direcciones") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.triggerAddressBarFocus()
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Buscar en la página") {
                    if store.selectedTab == .browser {
                        store.safariBrowser.toggleFindBar()
                    }
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Mostrar u ocultar barra de favoritos") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.toggleFavoritesBar()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Button(store.safariBrowser.tabLayout == .compact ? "Usar pestañas separadas" : "Usar vista compacta") {
                    store.selectMainTab(.browser)
                    let next: SafariTabLayout = store.safariBrowser.tabLayout == .compact ? .separate : .compact
                    store.safariBrowser.setTabLayout(next)
                }

                Divider()

                Button("Importar favoritos…") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.importBookmarksWithPanel()
                }

                Button("Exportar favoritos…") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.exportBookmarksWithPanel()
                }

                Button("Importar contraseñas de Safari (CSV)…") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.passwordVault.importPasswordsCSVWithPanel()
                }

                Button("Exportar contraseñas (CSV)…") {
                    store.selectMainTab(.browser)
                    store.safariBrowser.passwordVault.exportPasswordsCSVWithPanel()
                }

                Divider()

                Button("Acercar") {
                    if store.selectedTab == .browser {
                        store.safariBrowser.zoomIn()
                    }
                }
                .keyboardShortcut("=", modifiers: .command)

                Button("Alejar") {
                    if store.selectedTab == .browser {
                        store.safariBrowser.zoomOut()
                    }
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Tamaño real") {
                    if store.selectedTab == .browser {
                        store.safariBrowser.resetZoom()
                    }
                }
                .keyboardShortcut("0", modifiers: .command)
            }
        }

        WindowGroup("Organiza", id: "secondary") {
            SecondaryWindowView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .windowStyle(.hiddenTitleBar)
    }
}

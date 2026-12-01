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
        WindowGroup("WhatsApp +", id: "main") {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandMenu("Cuentas") {
                ForEach(Array(SidebarTab.mainBarTabs.enumerated()), id: \.element.id) { index, tab in
                    if index < 9, let key = "\(index + 1)".first {
                        Button(store.label(for: tab)) {
                            store.selectTab(tab)
                        }
                        .keyboardShortcut(KeyEquivalent(key), modifiers: .command)
                    }
                }
                Divider()
                Button("Buscador global entre cuentas…") {
                    store.openGlobalSearchModal()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button("Transcribir notas de voz…") {
                    store.openVoiceTranscribeModal()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])

                Button("Nuevo chat sin guardar…") {
                    store.openNewChatModal()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("Respuestas rápidas…") {
                    store.openQuickRepliesModal()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Button("Notas y recordatorios…") {
                    store.openNotesModal()
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Divider()
                Button(store.isPrivacyModeEnabled ? "Desactivar Modo Privacidad (Blur)" : "Activar Modo Privacidad (Blur)") {
                    store.togglePrivacyMode()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button(store.isDnd(for: store.selectedTab) ? "Activar notificaciones de cuenta actual" : "Silenciar cuenta actual (No molestar)") {
                    store.toggleDnd(for: store.selectedTab)
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                Button("Recargar cuenta actual") {
                    store.controller(for: store.selectedTab)?.reload()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarExtraView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: store.totalUnreadCount > 0 ? "message.badge.filled.fill" : "message.fill")
                if store.totalUnreadCount > 0 {
                    Text("\(store.totalUnreadCount)")
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

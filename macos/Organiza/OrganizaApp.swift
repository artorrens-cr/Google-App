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
                    if active.isWebTab {
                        store.controller(for: active)?.reload()
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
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

        WindowGroup("Nota", id: "note-window", for: String.self) { $noteId in
            if let noteId {
                StandaloneNoteWindowView(noteId: noteId)
                    .environmentObject(store)
                    .preferredColorScheme(.dark)
                    .frame(minWidth: 520, minHeight: 460)
            }
        }
        .defaultSize(width: 720, height: 640)
    }
}

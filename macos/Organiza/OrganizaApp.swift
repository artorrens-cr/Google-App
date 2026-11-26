import SwiftUI

@main
struct OrganizaApp: App {
    @StateObject private var store = WorkspaceStore()

    var body: some Scene {
        WindowGroup("Organiza", id: "main") {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .windowStyle(.titleBar)

        WindowGroup("Organiza · Monitor 2", id: "secondary") {
            SecondaryWindowView()
                .environmentObject(store)
                .frame(minWidth: 640, minHeight: 540)
        }
        .defaultSize(width: 1120, height: 820)
        .windowStyle(.titleBar)
    }
}

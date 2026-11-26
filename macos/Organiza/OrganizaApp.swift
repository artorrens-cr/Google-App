import SwiftUI

@main
struct OrganizaApp: App {
    @StateObject private var store = WorkspaceStore()

    var body: some Scene {
        WindowGroup("Organiza", id: "main") {
            ContentView(role: .primary)
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .windowStyle(.titleBar)

        WindowGroup("Organiza", id: "secondary") {
            SecondaryWindowView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1360, height: 860)
        .windowStyle(.titleBar)
    }
}

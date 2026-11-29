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

    var body: some View {
        VStack(spacing: 0) {
            TopBarView(
                isFullScreen: isFullScreen,
                showingSettingsSheet: $showingSettingsSheet
            )

            Rectangle()
                .fill(store.accountColor(for: store.selectedTab).accentColor)
                .frame(height: 2.5)

            ZStack(alignment: .top) {
                ForEach(webTabs) { tab in
                    if let controller = store.controller(for: tab),
                       let sessionId = store.webSessionUUIDs[tab] {
                        WebWorkspaceContainer(
                            controller: controller,
                            title: store.label(for: tab),
                            configuredURL: store.urlString(for: tab),
                            sessionUUID: sessionId,
                            isConfigurableURL: false,
                            isActive: store.selectedTab == tab,
                            onUpdateConfiguredURL: { _ in }
                        )
                        .opacity(store.selectedTab == tab ? 1 : 0)
                        .allowsHitTesting(store.selectedTab == tab)
                        .zIndex(store.selectedTab == tab ? 1 : 0)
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
                    .padding(.top, 10)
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
    }
}

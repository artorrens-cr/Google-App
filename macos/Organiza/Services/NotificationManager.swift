import Foundation
import UserNotifications
import AppKit

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    var onSelectTab: ((SidebarTab) -> Void)?

    override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func sendNativeNotification(tab: SidebarTab, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title.isEmpty ? tab.defaultTitle : title
        content.body = body
        content.sound = .default
        content.userInfo = ["tab": tab.rawValue]

        let request = UNNotificationRequest(
            identifier: "organiza-\(tab.rawValue)-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func updateDockBadge(totalUnread: Int) {
        NSApplication.shared.dockTile.badgeLabel = totalUnread > 0 ? "\(totalUnread)" : nil
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let raw = userInfo["tab"] as? String, let tab = SidebarTab(rawValue: raw) {
            Task { @MainActor in
                self.onSelectTab?(tab)
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
        completionHandler()
    }
}

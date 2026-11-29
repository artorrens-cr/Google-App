import Foundation
import UserNotifications
import AppKit
import SwiftUI

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    var onSelectTab: ((SidebarTab) -> Void)?
    private var iconPNGCache: [String: Data] = [:]

    override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func sendNativeNotification(
        tab: SidebarTab,
        colorKey: AccountColorKey = .green,
        subtitle: String = "",
        title: String,
        body: String
    ) {
        let content = UNMutableNotificationContent()
        content.title = title.isEmpty ? tab.defaultTitle : title
        if !subtitle.isEmpty {
            content.subtitle = subtitle
        }
        content.body = body
        content.sound = .default
        content.userInfo = ["tab": tab.rawValue]

        if let attachment = createSourceIconAttachment(tab: tab, colorKey: colorKey) {
            content.attachments = [attachment]
        }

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

    private func createSourceIconAttachment(tab: SidebarTab, colorKey: AccountColorKey) -> UNNotificationAttachment? {
        guard let pngData = renderedIconPNGData(tab: tab, colorKey: colorKey) else {
            return nil
        }

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("organiza-notif-\(UUID().uuidString).png")
        do {
            try pngData.write(to: fileURL, options: .atomic)
            let options: [AnyHashable: Any] = [
                UNNotificationAttachmentOptionsThumbnailHiddenKey: false
            ]
            return try UNNotificationAttachment(
                identifier: "source-icon",
                url: fileURL,
                options: options
            )
        } catch {
            try? FileManager.default.removeItem(at: fileURL)
            return nil
        }
    }

    private func renderedIconPNGData(tab: SidebarTab, colorKey: AccountColorKey) -> Data? {
        let cacheKey = "tab-\(tab.rawValue)-\(colorKey.rawValue)"
        if let cached = iconPNGCache[cacheKey] {
            return cached
        }

        let iconSize: CGFloat = 128
        let viewToRender = BrandTabIcon(tab: tab, isSelected: true, colorKey: colorKey, size: iconSize)
            .frame(width: iconSize, height: iconSize)

        let renderer = ImageRenderer(content: viewToRender)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else {
            return nil
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }

        iconPNGCache[cacheKey] = pngData
        return pngData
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

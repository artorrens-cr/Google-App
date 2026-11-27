import Foundation
import UserNotifications
import AppKit
import SwiftUI

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    var onSelectTab: ((SidebarTab, MailAccount?) -> Void)?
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
        mailAccount: MailAccount? = nil,
        mailCustomization: MailAccountCustomization? = nil,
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

        var userInfo: [String: String] = ["tab": tab.rawValue]
        if let mailAccount {
            userInfo["mailAccount"] = mailAccount.rawValue
        }
        content.userInfo = userInfo

        if let attachment = createSourceIconAttachment(
            tab: tab,
            mailAccount: mailAccount,
            mailCustomization: mailCustomization
        ) {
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

    private func createSourceIconAttachment(
        tab: SidebarTab,
        mailAccount: MailAccount?,
        mailCustomization: MailAccountCustomization?
    ) -> UNNotificationAttachment? {
        guard let pngData = renderedIconPNGData(
            tab: tab,
            mailAccount: mailAccount,
            mailCustomization: mailCustomization
        ) else {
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

    private func renderedIconPNGData(
        tab: SidebarTab,
        mailAccount: MailAccount?,
        mailCustomization: MailAccountCustomization?
    ) -> Data? {
        let cacheKey: String
        if tab == .mail, let mailAccount {
            let custom = mailCustomization ?? MailAccountCustomization.defaultFor(mailAccount)
            let imgHash = custom.customImageBase64?.hashValue ?? 0
            cacheKey = "mail-\(mailAccount.rawValue)-\(custom.mode.rawValue)-\(custom.symbolName)-\(custom.monogram)-\(custom.colorPreset.rawValue)-\(imgHash)"
        } else {
            cacheKey = "tab-\(tab.rawValue)"
        }

        if let cached = iconPNGCache[cacheKey] {
            return cached
        }

        let iconSize: CGFloat = 128
        let viewToRender: AnyView
        if tab == .mail, let mailAccount {
            viewToRender = AnyView(
                MailAccountBrandIcon(
                    account: mailAccount,
                    customization: mailCustomization,
                    size: iconSize
                )
                .frame(width: iconSize, height: iconSize)
            )
        } else {
            viewToRender = AnyView(
                BrandTabIcon(tab: tab, isSelected: true, size: iconSize)
                    .frame(width: iconSize, height: iconSize)
            )
        }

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
            let mailRaw = userInfo["mailAccount"] as? String
            let mailAccount = mailRaw.flatMap { MailAccount(rawValue: $0) }
            Task { @MainActor in
                self.onSelectTab?(tab, mailAccount)
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
        completionHandler()
    }
}

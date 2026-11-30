import Foundation
import AppKit
import SwiftUI
import QuartzCore

@MainActor
final class NotificationManager: NSObject, ObservableObject {
    var onSelectTab: ((SidebarTab) -> Void)?
    var onSelectContact: ((SidebarTab, String) -> Void)?
    var onMuteTab: ((SidebarTab) -> Void)?
    var onQuickReplyToContact: ((SidebarTab, String, String) -> Void)?

    private struct BannerItem: Identifiable {
        let id: UUID
        let tab: SidebarTab
        let colorKey: AccountColorKey
        let contactTitle: String
        let headerText: String
        let bodyText: String
        let allowsActions: Bool
    }

    private final class BannerEntry {
        let item: BannerItem
        let panel: FloatingBannerPanel
        var dismissTask: Task<Void, Never>?
        var isReplying: Bool = false

        init(item: BannerItem, panel: FloatingBannerPanel) {
            self.item = item
            self.panel = panel
        }
    }

    private var activeBanners: [BannerEntry] = []
    private let maxVisibleBanners = 4
    private let bannerWidth: CGFloat = 376
    private let bannerSpacing: CGFloat = 10
    private let screenRightMargin: CGFloat = 16
    private let screenTopMargin: CGFloat = 14

    override init() {
        super.init()
    }

    func requestAuthorization() {
        // Custom floating macOS banners do not require Notification Center authorization prompts.
    }

    func sendNativeNotification(
        tab: SidebarTab,
        colorKey: AccountColorKey = .green,
        subtitle: String = "",
        contactTitle: String = "",
        title: String,
        body: String,
        allowsActions: Bool = true
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedContact = contactTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseTitle = trimmedTitle.isEmpty ? tab.defaultTitle : trimmedTitle
        let headerText = trimmedSubtitle.isEmpty ? baseTitle : "\(trimmedSubtitle) · \(baseTitle)"
        let bodyText = body.trimmingCharacters(in: .whitespacesAndNewlines)

        let item = BannerItem(
            id: UUID(),
            tab: tab,
            colorKey: colorKey,
            contactTitle: trimmedContact,
            headerText: headerText,
            bodyText: bodyText,
            allowsActions: allowsActions
        )

        presentFloatingBanner(item)
        playNotificationSound()
    }

    func updateDockBadge(totalUnread: Int) {
        NSApplication.shared.dockTile.badgeLabel = totalUnread > 0 ? "\(totalUnread)" : nil
    }

    private func playNotificationSound() {
        if let sound = NSSound(named: "Glass") ?? NSSound(named: "Tink") {
            sound.stop()
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    private func presentFloatingBanner(_ item: BannerItem) {
        while activeBanners.count >= maxVisibleBanners, let oldest = activeBanners.last {
            dismissBanner(id: oldest.item.id, animated: false)
        }

        let panel = FloatingBannerPanel(
            contentRect: NSRect(x: 0, y: 0, width: bannerWidth, height: 76),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let rootView = FloatingNotificationBannerView(
            colorKey: item.colorKey,
            tab: item.tab,
            headerText: item.headerText,
            bodyText: item.bodyText,
            allowsActions: item.allowsActions,
            width: bannerWidth,
            onTap: { [weak self] in
                guard let self else { return }
                self.activateAppAndSelect(tab: item.tab, contactTitle: item.contactTitle)
                self.dismissBanner(id: item.id, animated: true)
            },
            onDismiss: { [weak self] in
                self?.dismissBanner(id: item.id, animated: true)
            },
            onMute: { [weak self] in
                guard let self else { return }
                self.onMuteTab?(item.tab)
                self.dismissBanner(id: item.id, animated: true)
            },
            onStartReply: { [weak self] in
                self?.enableKeyInput(for: item.id)
            },
            onSendReply: { [weak self] message in
                guard let self else { return }
                let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    self.onQuickReplyToContact?(item.tab, item.contactTitle, trimmed)
                }
                self.dismissBanner(id: item.id, animated: true)
            },
            onHoverChange: { [weak self] hovering in
                self?.handleHoverChange(id: item.id, isHovering: hovering)
            }
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        let measuredSize = hostingView.fittingSize
        let resolvedHeight = max(68, ceil(measuredSize.height))
        hostingView.frame = NSRect(x: 0, y: 0, width: bannerWidth, height: resolvedHeight)
        panel.setContentSize(NSSize(width: bannerWidth, height: resolvedHeight))
        panel.contentView = hostingView

        let entry = BannerEntry(item: item, panel: panel)
        activeBanners.insert(entry, at: 0)

        let targetFrame = targetFrameForIndex(0, panelHeight: resolvedHeight)
        var initialFrame = targetFrame
        initialFrame.origin.x += 24
        panel.setFrame(initialFrame, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        relayoutBanners(animated: true, skipInitialAnimationForID: item.id)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(targetFrame, display: true)
            panel.animator().alphaValue = 1
        }

        scheduleAutoDismiss(for: entry, delaySeconds: 5.5)
    }

    private func enableKeyInput(for id: UUID) {
        guard let entry = activeBanners.first(where: { $0.item.id == id }) else { return }
        entry.isReplying = true
        entry.dismissTask?.cancel()
        entry.dismissTask = nil
        entry.panel.allowsKeyInput = true
        NSApplication.shared.activate(ignoringOtherApps: true)
        entry.panel.makeKeyAndOrderFront(nil)

        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let refreshed = self.activeBanners.first(where: { $0.item.id == id }),
                  let contentView = refreshed.panel.contentView else { return }
            let newHeight = max(112, ceil(contentView.fittingSize.height))
            var frame = refreshed.panel.frame
            let delta = newHeight - frame.height
            frame.size.height = newHeight
            frame.origin.y -= delta
            refreshed.panel.setFrame(frame, display: true)
            self.relayoutBanners(animated: true, skipInitialAnimationForID: nil)
        }
    }

    private func handleHoverChange(id: UUID, isHovering: Bool) {
        guard let entry = activeBanners.first(where: { $0.item.id == id }) else { return }
        if entry.isReplying {
            entry.dismissTask?.cancel()
            entry.dismissTask = nil
            return
        }
        if isHovering {
            entry.dismissTask?.cancel()
            entry.dismissTask = nil
        } else {
            scheduleAutoDismiss(for: entry, delaySeconds: 2.4)
        }
    }

    private func scheduleAutoDismiss(for entry: BannerEntry, delaySeconds: Double) {
        guard !entry.isReplying else { return }
        entry.dismissTask?.cancel()
        let bannerID = entry.item.id
        let nanoseconds = UInt64(max(0.5, delaySeconds) * 1_000_000_000)
        entry.dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            self?.dismissBanner(id: bannerID, animated: true)
        }
    }

    private func dismissBanner(id: UUID, animated: Bool) {
        guard let index = activeBanners.firstIndex(where: { $0.item.id == id }) else { return }
        let entry = activeBanners.remove(at: index)
        entry.dismissTask?.cancel()
        entry.dismissTask = nil
        entry.panel.allowsKeyInput = false

        let panel = entry.panel
        if animated {
            var exitFrame = panel.frame
            exitFrame.origin.x += 18
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(exitFrame, display: true)
                panel.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    panel.orderOut(nil)
                    panel.contentView = nil
                }
            })
        } else {
            panel.orderOut(nil)
            panel.contentView = nil
        }

        relayoutBanners(animated: true, skipInitialAnimationForID: nil)
    }

    private func relayoutBanners(animated: Bool, skipInitialAnimationForID: UUID?) {
        let screenFrame = preferredScreenVisibleFrame()
        var currentTopY = screenFrame.maxY - screenTopMargin

        for entry in activeBanners {
            let size = entry.panel.frame.size
            let targetOrigin = NSPoint(
                x: screenFrame.maxX - bannerWidth - screenRightMargin,
                y: currentTopY - size.height
            )
            let targetFrame = NSRect(origin: targetOrigin, size: size)
            currentTopY = targetOrigin.y - bannerSpacing

            if entry.item.id == skipInitialAnimationForID {
                continue
            }

            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.20
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    entry.panel.animator().setFrame(targetFrame, display: true)
                }
            } else {
                entry.panel.setFrame(targetFrame, display: true)
            }
        }
    }

    private func targetFrameForIndex(_ index: Int, panelHeight: CGFloat) -> NSRect {
        let screenFrame = preferredScreenVisibleFrame()
        var topY = screenFrame.maxY - screenTopMargin
        if index > 0 {
            for idx in 0..<min(index, activeBanners.count) {
                topY -= activeBanners[idx].panel.frame.height + bannerSpacing
            }
        }
        return NSRect(
            x: screenFrame.maxX - bannerWidth - screenRightMargin,
            y: topY - panelHeight,
            width: bannerWidth,
            height: panelHeight
        )
    }

    private func preferredScreenVisibleFrame() -> NSRect {
        if let screen = NSApplication.shared.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first {
            return screen.visibleFrame
        }
        return NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func activateAppAndSelect(tab: SidebarTab, contactTitle: String) {
        if !contactTitle.isEmpty, let onSelectContact {
            onSelectContact(tab, contactTitle)
        } else {
            onSelectTab?(tab)
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        for window in NSApplication.shared.windows where !(window is FloatingBannerPanel) {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            if window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
                break
            }
        }
    }
}

private final class FloatingBannerPanel: NSPanel {
    var allowsKeyInput: Bool = false
    override var canBecomeKey: Bool { allowsKeyInput }
    override var canBecomeMain: Bool { false }
}

private struct VisualEffectGlassView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
        nsView.appearance = NSAppearance(named: .darkAqua)
    }
}

private struct FloatingNotificationBannerView: View {
    let colorKey: AccountColorKey
    let tab: SidebarTab
    let headerText: String
    let bodyText: String
    let allowsActions: Bool
    let width: CGFloat
    let onTap: () -> Void
    let onDismiss: () -> Void
    let onMute: () -> Void
    let onStartReply: () -> Void
    let onSendReply: (String) -> Void
    let onHoverChange: (Bool) -> Void

    @State private var isHovering = false
    @State private var isReplying = false
    @State private var replyText = ""
    @FocusState private var isReplyFocused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                BrandTabIcon(tab: tab, isSelected: true, colorKey: colorKey, size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(headerText)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)

                    if !bodyText.isEmpty {
                        Text(bodyText)
                            .font(.system(size: 12.5, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.82))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            if isReplying {
                HStack(spacing: 8) {
                    TextField("Escribe una respuesta rápida…", text: $replyText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black.opacity(0.32))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .focused($isReplyFocused)
                        .onSubmit {
                            onSendReply(replyText)
                        }

                    Button {
                        onSendReply(replyText)
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(colorKey.accentColor))
                    }
                    .buttonStyle(.plain)
                    .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("Enviar respuesta")
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else if isHovering && allowsActions {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            isReplying = true
                        }
                        onStartReply()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            isReplyFocused = true
                        }
                    } label: {
                        Label("Responder", systemImage: "arrowshape.turn.up.left.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)

                    Button(action: onMute) {
                        Label("Silenciar", systemImage: "bell.slash.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.9))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)

                    Spacer()
                }
                .padding(.leading, 54)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(width: width, alignment: .leading)
        .background(
            ZStack {
                VisualEffectGlassView()
                Color(red: 0.13, green: 0.14, blue: 0.16).opacity(0.52)
            }
        )
        .clipShape(shape)
        .overlay(
            shape
                .strokeBorder(Color.white.opacity(isHovering || isReplying ? 0.24 : 0.15), lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) {
            if isHovering || isReplying {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .padding(.trailing, 8)
                .help("Cerrar notificación")
            }
        }
        .contentShape(shape)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
            onHoverChange(hovering)
        }
    }
}

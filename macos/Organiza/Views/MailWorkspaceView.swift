import SwiftUI
import UniformTypeIdentifiers

struct MailWorkspaceView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var sidebarExpanded = false
    @State private var editingHostingerURL = false
    @State private var hostingerDraft = ""
    @State private var draggingAccount: MailAccount?
    @State private var dropTargetAccount: MailAccount?
    @State private var customizerAccount: MailAccount?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    if sidebarExpanded {
                        Text("Correo")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        Spacer()
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            sidebarExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 12.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 26, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(sidebarExpanded ? "Contraer barra a solo iconos" : "Expandir barra de cuentas")
                }
                .frame(maxWidth: .infinity, alignment: sidebarExpanded ? .leading : .center)
                .padding(.horizontal, sidebarExpanded ? 12 : 8)
                .padding(.vertical, 10)

                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(Array(store.mailAccountOrder.enumerated()), id: \.element.id) { idx, account in
                            let isSelected = store.selectedMailAccount == account
                            let isDropTarget = dropTargetAccount == account && draggingAccount != account
                            let unread = store.mailUnreadCount(for: account)
                            let customization = store.customization(for: account)
                            let displayTitle = store.mailTitle(for: account)

                            Button {
                                store.selectMailAccount(account)
                            } label: {
                                if sidebarExpanded {
                                    HStack(spacing: 10) {
                                        MailAccountBrandIcon(
                                            account: account,
                                            customization: customization,
                                            size: 22
                                        )

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(displayTitle)
                                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                                .lineLimit(1)
                                                .foregroundStyle(OrganizaTheme.textPrimary)

                                            Text(account.subtitle)
                                                .font(.system(size: 10))
                                                .lineLimit(1)
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                        }

                                        Spacer(minLength: 4)

                                        if unread > 0 {
                                            Text(unread > 99 ? "99+" : "\(unread)")
                                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSelected ? Color.white.opacity(0.12) : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(
                                                isDropTarget
                                                    ? OrganizaTheme.primaryBlue
                                                    : (isSelected ? OrganizaTheme.borderStrong : Color.clear),
                                                lineWidth: isDropTarget ? 1.5 : 1
                                            )
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                } else {
                                    ZStack(alignment: .topTrailing) {
                                        MailAccountBrandIcon(
                                            account: account,
                                            customization: customization,
                                            size: 22
                                        )
                                        .frame(width: 38, height: 36)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(isSelected ? Color.white.opacity(0.12) : Color.clear)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(
                                                    isDropTarget
                                                        ? OrganizaTheme.primaryBlue
                                                        : (isSelected ? OrganizaTheme.borderStrong : Color.clear),
                                                    lineWidth: isDropTarget ? 1.5 : 1
                                                )
                                        )

                                        if unread > 0 {
                                            Text(unread > 99 ? "99+" : "\(unread)")
                                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                                                .offset(x: 4, y: -4)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                            .buttonStyle(.plain)
                            .help("\(displayTitle) · Arrastra para reordenar")
                            .onDrag {
                                draggingAccount = account
                                return NSItemProvider(object: account.rawValue as NSString)
                            }
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: MailRailDropDelegate(
                                    targetAccount: account,
                                    draggingAccount: $draggingAccount,
                                    dropTargetAccount: $dropTargetAccount,
                                    onMove: { dragged, target in
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.moveMailAccount(dragged, toTarget: target)
                                        }
                                    }
                                )
                            )
                            .contextMenu {
                                Button("Personalizar icono y nombre...") {
                                    customizerAccount = account
                                }

                                if idx > 0 {
                                    Button("Subir") {
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.moveMailAccountStep(account, delta: -1)
                                        }
                                    }
                                }

                                if idx < store.mailAccountOrder.count - 1 {
                                    Button("Bajar") {
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.moveMailAccountStep(account, delta: 1)
                                        }
                                    }
                                }

                                if !store.isMailOrderDefault {
                                    Button("Restablecer orden") {
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.resetMailAccountOrder()
                                        }
                                    }
                                }

                                if let controller = store.mailController(for: account) {
                                    Divider()
                                    Button("Recargar \(displayTitle)") {
                                        controller.reload()
                                    }
                                    if controller.canGoBack {
                                        Button("Atrás") {
                                            controller.goBack()
                                        }
                                    }
                                    if account == .hostinger {
                                        Button("Cambiar URL de Hostinger...") {
                                            sidebarExpanded = true
                                            hostingerDraft = store.hostingerMailURL
                                            editingHostingerURL = true
                                        }
                                    }
                                    if controller.isLoadedInMemory && store.selectedMailAccount != account {
                                        Button("Suspender para ahorrar RAM") {
                                            store.suspendMailAccount(account)
                                        }
                                    }
                                    Divider()
                                    Button("Reiniciar sesión") {
                                        controller.clearSession(reloadURL: store.mailURLString(for: account))
                                    }
                                }
                            }
                        }
                    }
                    .padding(sidebarExpanded ? 8 : 7)
                }

                if sidebarExpanded && editingHostingerURL {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("URL Webmail Hostinger")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        TextField("https://mail.hostinger.com", text: $hostingerDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11))
                        HStack {
                            Button("Cancelar") {
                                editingHostingerURL = false
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Spacer()
                            Button("Guardar") {
                                store.updateHostingerMailURL(hostingerDraft)
                                editingHostingerURL = false
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(OrganizaTheme.primaryBlue)
                            .controlSize(.small)
                        }
                    }
                    .padding(10)
                    .background(OrganizaTheme.canvasBg)
                    .overlay(alignment: .top) {
                        Rectangle().fill(OrganizaTheme.border).frame(height: 1)
                    }
                }

                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                Button {
                    customizerAccount = store.selectedMailAccount
                } label: {
                    if sidebarExpanded {
                        HStack(spacing: 8) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12))
                            Text("Ordenar e iconos")
                                .font(.system(size: 11.5, weight: .medium))
                            Spacer()
                        }
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    } else {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
                .help("Reordenar cuentas y personalizar iconos")
            }
            .frame(width: sidebarExpanded ? 216 : 56)
            .background(OrganizaTheme.surfaceBg)
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(width: 1)
            }

            // Keep MailAccount.allCases in fixed enum order so WKWebView identities never churn on reorder
            ZStack {
                ForEach(MailAccount.allCases) { account in
                    if let controller = store.mailController(for: account) {
                        let isSelected = store.selectedMailAccount == account
                        WebWorkspaceContainer(
                            controller: controller,
                            title: store.mailTitle(for: account),
                            configuredURL: store.mailURLString(for: account),
                            sessionUUID: account.sessionUUID,
                            isConfigurableURL: account == .hostinger,
                            isActive: isSelected,
                            refreshNonce: store.webHostRefreshNonce,
                            onUpdateConfiguredURL: { newURL in
                                if account == .hostinger {
                                    store.updateHostingerMailURL(newURL)
                                }
                            }
                        )
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .zIndex(isSelected ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)
        }
        .onAppear {
            store.selectMailAccount(store.selectedMailAccount)
        }
        .sheet(item: $customizerAccount) { initialAccount in
            MailAccountCustomizerSheet(initialAccount: initialAccount)
                .environmentObject(store)
        }
    }
}

private struct MailRailDropDelegate: DropDelegate {
    let targetAccount: MailAccount
    @Binding var draggingAccount: MailAccount?
    @Binding var dropTargetAccount: MailAccount?
    let onMove: (MailAccount, MailAccount) -> Void

    func dropEntered(info: DropInfo) {
        dropTargetAccount = targetAccount
        if let dragged = draggingAccount, dragged != targetAccount {
            onMove(dragged, targetAccount)
        }
    }

    func dropExited(info: DropInfo) {
        if dropTargetAccount == targetAccount {
            dropTargetAccount = nil
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingAccount = nil
        dropTargetAccount = nil
        return true
    }
}

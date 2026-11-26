import SwiftUI

struct MailWorkspaceView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var sidebarExpanded = false
    @State private var editingHostingerURL = false
    @State private var hostingerDraft = ""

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
                        ForEach(MailAccount.allCases) { account in
                            let isSelected = store.selectedMailAccount == account
                            let unread = store.mailUnreadCount(for: account)

                            Button {
                                store.selectedMailAccount = account
                            } label: {
                                if sidebarExpanded {
                                    HStack(spacing: 10) {
                                        MailAccountBrandIcon(account: account, size: 20)

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(account.title)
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
                                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(Color.red))
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .fill(isSelected ? OrganizaTheme.elevatedBg : Color.clear)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7)
                                            .stroke(isSelected ? OrganizaTheme.borderStrong : Color.clear, lineWidth: 1)
                                    )
                                } else {
                                    ZStack(alignment: .topTrailing) {
                                        MailAccountBrandIcon(account: account, size: 20)
                                            .frame(width: 38, height: 34)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7)
                                                    .fill(isSelected ? OrganizaTheme.elevatedBg : Color.clear)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7)
                                                    .stroke(isSelected ? OrganizaTheme.borderStrong : Color.clear, lineWidth: 1)
                                            )

                                        if unread > 0 {
                                            Text(unread > 99 ? "99+" : "\(unread)")
                                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(Color.red))
                                                .offset(x: 4, y: -4)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .help(account.title)
                            .contextMenu {
                                if let controller = store.mailController(for: account) {
                                    Button("Recargar \(account.title)") {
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
            }
            .frame(width: sidebarExpanded ? 212 : 54)
            .background(OrganizaTheme.surfaceBg)
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(width: 1)
            }

            ZStack {
                ForEach(MailAccount.allCases) { account in
                    if let controller = store.mailController(for: account) {
                        IsolatedWKWebViewRepresentable(webView: controller.webView)
                            .opacity(store.selectedMailAccount == account ? 1 : 0)
                            .allowsHitTesting(store.selectedMailAccount == account)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)
        }
    }
}

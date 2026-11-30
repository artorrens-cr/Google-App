import SwiftUI

struct NewChatPopoverView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var phoneInput: String = ""
    @State private var initialMessage: String = ""
    @State private var targetTab: SidebarTab = .whatsapp1
    @State private var validationError: String? = nil
    @FocusState private var phoneFieldFocused: Bool

    private var digitsOnly: String {
        phoneInput.filter(\.isNumber)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "plus.bubble.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(OrganizaTheme.whatsappGreen)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Abrir chat sin guardar contacto")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Atajo ⌘⇧N")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Spacer()
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            VStack(alignment: .leading, spacing: 6) {
                Text("Número con código de país")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                TextField("Ej. +506 8888 9999", text: $phoneInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OrganizaTheme.canvasBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
                    )
                    .focused($phoneFieldFocused)
                    .onChange(of: phoneInput) { _, _ in
                        validationError = nil
                    }
                    .onSubmit {
                        openChat()
                    }

                Text(
                    digitsOnly.count >= 7
                        ? "Se abrirá chat para +\(digitsOnly)"
                        : "Incluye el código de país sin ceros ni símbolos extras."
                )
                .font(.system(size: 10.5))
                .foregroundStyle(OrganizaTheme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Cuenta")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                HStack(spacing: 6) {
                    ForEach(SidebarTab.mainBarTabs) { tab in
                        let selected = targetTab == tab
                        let color = store.accountColor(for: tab).accentColor
                        Button {
                            targetTab = tab
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(color)
                                    .frame(width: 6.5, height: 6.5)
                                Text(store.label(for: tab))
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .padding(.horizontal, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(selected ? Color.white.opacity(0.13) : OrganizaTheme.canvasBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(selected ? color.opacity(0.6) : OrganizaTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Mensaje inicial (opcional)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                TextEditor(text: $initialMessage)
                    .font(.system(size: 12.5))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 60)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OrganizaTheme.canvasBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
                    )
            }

            if let validationError {
                Text(validationError)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.red)
            }

            HStack {
                Button("Cancelar") {
                    store.showingNewChatPopover = false
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Abrir chat") {
                    openChat()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.whatsappGreen)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(16)
        .frame(width: 348)
        .background(OrganizaTheme.surfaceBg)
        .onAppear {
            targetTab = store.selectedTab
            validationError = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                phoneFieldFocused = true
            }
        }
    }

    private func openChat() {
        guard digitsOnly.count >= 7 else {
            validationError = "Ingresa un número válido con código de país (ej. +506 8888 9999)."
            return
        }
        store.openUnsavedChat(phone: phoneInput, initialText: initialMessage, tab: targetTab)
        phoneInput = ""
        initialMessage = ""
    }
}

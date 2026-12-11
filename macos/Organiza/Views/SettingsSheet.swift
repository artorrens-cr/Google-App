import SwiftUI
import AppKit

struct SettingsSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var whatsapp1Label = ""
    @State private var whatsapp2Label = ""
    @State private var whatsapp3Label = ""
    @State private var whatsapp1Color: AccountColorKey = .green
    @State private var whatsapp2Color: AccountColorKey = .blue
    @State private var whatsapp3Color: AccountColorKey = .amber
    @State private var whatsapp1Dnd = false
    @State private var whatsapp2Dnd = false
    @State private var whatsapp3Dnd = false
    @State private var linkOpenBehavior: MacLinkOpenBehavior = .ask
    @State private var ramStatusMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Configuración")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.8))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Performance & RAM Optimization Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Rendimiento y ahorro de RAM", systemImage: "memorychip")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Spacer()
                            Text("\(store.activeMemoryWebCount) activas en memoria")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }

                        HStack(spacing: 10) {
                            Text("Suspender cuentas inactivas:")
                                .font(.system(size: 12))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            Spacer()
                            Picker(
                                "",
                                selection: Binding(
                                    get: { store.preloadPrefs.autoSuspendMinutes },
                                    set: { store.setAutoSuspendMinutes($0) }
                                )
                            ) {
                                Text("Manual (nunca)").tag(0)
                                Text("15 min").tag(15)
                                Text("30 min").tag(30)
                                Text("60 min").tag(60)
                            }
                            .labelsHidden()
                            .frame(width: 150)

                            Button("Suspender inactivas") {
                                let count = store.suspendAllInactiveWebTabs()
                                ramStatusMessage = count == 0
                                    ? "No hay cuentas inactivas para suspender"
                                    : (count == 1 ? "1 cuenta suspendida" : "\(count) cuentas suspendidas")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if !ramStatusMessage.isEmpty {
                            Text(ramStatusMessage)
                                .font(.system(size: 11))
                                .foregroundStyle(OrganizaTheme.primaryBlue)
                        }

                        Divider()
                            .overlay(OrganizaTheme.border)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Precargar al iniciar (mantiene notificaciones y badges activos):")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)

                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                                alignment: .leading,
                                spacing: 8
                            ) {
                                ForEach(WebPreloadPreferences.configurableTabs) { tab in
                                    Toggle(
                                        store.label(for: tab),
                                        isOn: Binding(
                                            get: { store.isPreloadEnabled(for: tab) },
                                            set: { store.setPreloadEnabled($0, for: tab) }
                                        )
                                    )
                                    .toggleStyle(.checkbox)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(OrganizaTheme.canvasBg.opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )

                    // WhatsApp labels, identifying colors & DND
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nombre en barra superior, color y No molestar")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Text("El nombre que escribas aquí reemplaza «WhatsApp» en el botón de cada cuenta.")
                                .font(.system(size: 11))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }

                        AccountCustomizationRow(
                            placeholder: "WhatsApp 1",
                            label: $whatsapp1Label,
                            selectedColor: $whatsapp1Color,
                            isDnd: $whatsapp1Dnd
                        )
                        AccountCustomizationRow(
                            placeholder: "WhatsApp 2",
                            label: $whatsapp2Label,
                            selectedColor: $whatsapp2Color,
                            isDnd: $whatsapp2Dnd
                        )
                        AccountCustomizationRow(
                            placeholder: "WhatsApp 3",
                            label: $whatsapp3Label,
                            selectedColor: $whatsapp3Color,
                            isDnd: $whatsapp3Dnd
                        )
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(OrganizaTheme.canvasBg.opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )

                    // Deep links (wa.me / whatsapp://) from Mac
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Enlaces wa.me y whatsapp:// del Mac", systemImage: "link")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Spacer()
                        }

                        HStack(spacing: 10) {
                            Text("Al abrir un enlace externo:")
                                .font(.system(size: 12))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            Spacer()
                            Picker("", selection: $linkOpenBehavior) {
                                ForEach(MacLinkOpenBehavior.allCases) { option in
                                    Text(option.displayName(using: previewSettings)).tag(option)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 245)
                        }

                        Text("También puedes pegar un enlace wa.me en «Nuevo chat» (⌘⇧N) o abrir enlaces desde Safari y otras apps.")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(OrganizaTheme.canvasBg.opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )
                }
            }

            HStack {
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("Guardar") {
                    let updated = WorkspaceSettings(
                        whatsapp1Label: whatsapp1Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 1" : whatsapp1Label,
                        whatsapp2Label: whatsapp2Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 2" : whatsapp2Label,
                        whatsapp3Label: whatsapp3Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 3" : whatsapp3Label,
                        whatsapp1Color: whatsapp1Color,
                        whatsapp2Color: whatsapp2Color,
                        whatsapp3Color: whatsapp3Color,
                        whatsapp1Dnd: whatsapp1Dnd,
                        whatsapp2Dnd: whatsapp2Dnd,
                        whatsapp3Dnd: whatsapp3Dnd,
                        linkOpenBehavior: linkOpenBehavior
                    )
                    store.updateSettings(updated)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 580, height: 550)
        .background(OrganizaTheme.surfaceBg)
        .onAppear {
            ramStatusMessage = ""
            whatsapp1Label = store.settings.whatsapp1Label
            whatsapp2Label = store.settings.whatsapp2Label
            whatsapp3Label = store.settings.whatsapp3Label
            whatsapp1Color = store.settings.whatsapp1Color
            whatsapp2Color = store.settings.whatsapp2Color
            whatsapp3Color = store.settings.whatsapp3Color
            whatsapp1Dnd = store.settings.whatsapp1Dnd
            whatsapp2Dnd = store.settings.whatsapp2Dnd
            whatsapp3Dnd = store.settings.whatsapp3Dnd
            linkOpenBehavior = store.settings.linkOpenBehavior
        }
    }

    private var previewSettings: WorkspaceSettings {
        WorkspaceSettings(
            whatsapp1Label: whatsapp1Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 1" : whatsapp1Label,
            whatsapp2Label: whatsapp2Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 2" : whatsapp2Label,
            whatsapp3Label: whatsapp3Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 3" : whatsapp3Label,
            whatsapp1Color: whatsapp1Color,
            whatsapp2Color: whatsapp2Color,
            whatsapp3Color: whatsapp3Color,
            whatsapp1Dnd: whatsapp1Dnd,
            whatsapp2Dnd: whatsapp2Dnd,
            whatsapp3Dnd: whatsapp3Dnd,
            linkOpenBehavior: linkOpenBehavior
        )
    }
}

private struct AccountCustomizationRow: View {
    let placeholder: String
    @Binding var label: String
    @Binding var selectedColor: AccountColorKey
    @Binding var isDnd: Bool

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(selectedColor.accentColor)
                .frame(width: 10, height: 10)

            TextField(placeholder, text: $label)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 6) {
                ForEach(AccountColorKey.allCases) { option in
                    Button {
                        selectedColor = option
                    } label: {
                        ZStack {
                            Circle()
                                .fill(option.accentColor)
                                .frame(width: 18, height: 18)

                            if selectedColor == option {
                                Circle()
                                    .strokeBorder(.white, lineWidth: 2)
                                    .frame(width: 18, height: 18)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help(option.displayName)
                }
            }

            Button {
                isDnd.toggle()
            } label: {
                Image(systemName: isDnd ? "bell.slash.fill" : "bell.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isDnd ? Color(red: 1.0, green: 0.624, blue: 0.039) : OrganizaTheme.textSecondary)
                    .frame(width: 28, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isDnd ? Color(red: 1.0, green: 0.624, blue: 0.039).opacity(0.16) : OrganizaTheme.elevatedBg)
                    )
            }
            .buttonStyle(.plain)
            .help(isDnd ? "No molestar activado (clic para activar notificaciones)" : "Silenciar notificaciones de esta cuenta")
        }
    }
}

import SwiftUI
import AppKit

struct SettingsSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var odooURL = ""
    @State private var teamsURL = ""
    @State private var hostingerMailURL = ""
    @State private var whatsapp1Label = ""
    @State private var whatsapp2Label = ""
    @State private var whatsapp3Label = ""
    @State private var syncCodeInput = ""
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
                    // Firebase Sync Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Sincronización Firebase (2 Macs + Web)", systemImage: "icloud")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Spacer()
                            if store.pendingSyncCount > 0 {
                                Text("\(store.pendingSyncCount) pendientes offline")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(Color.orange)
                            }
                        }

                        if store.isCloudConnected {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Conectado con Google")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(Color(red: 0.188, green: 0.820, blue: 0.345))
                                    Text(store.cloudUserEmail)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                }
                                Spacer()
                                Button("Sincronizar") {
                                    Task { await store.syncFromCloud() }
                                }
                                .buttonStyle(.bordered)
                                Button("Cerrar sesión", role: .destructive) {
                                    store.disconnectCloud()
                                }
                                .buttonStyle(.bordered)
                            }

                            Toggle(
                                "Sincronizar favoritos y carpetas del navegador",
                                isOn: Binding(
                                    get: { store.safariBrowser.syncBookmarksWithCloud },
                                    set: { store.safariBrowser.setSyncBookmarksWithCloud($0) }
                                )
                            )
                            .toggleStyle(.switch)
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("1. En la app web de Organiza haz clic en Conectar Google y luego presiona \"Código para Mac\".\n2. Pega ese código aquí abajo y presiona Enlazar:")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(OrganizaTheme.textSecondary)

                                HStack(spacing: 8) {
                                    TextField("Pegar código de enlace JSON...", text: $syncCodeInput)
                                        .textFieldStyle(.roundedBorder)

                                    Button("Pegar") {
                                        if let clip = NSPasteboard.general.string(forType: .string) {
                                            syncCodeInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                                        }
                                    }
                                    .buttonStyle(.bordered)

                                    Button("Enlazar") {
                                        Task {
                                            await store.connectWithSyncCode(syncCodeInput)
                                            if store.isCloudConnected {
                                                syncCodeInput = ""
                                            }
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(OrganizaTheme.primaryBlue)
                                    .disabled(syncCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncing)

                                    if store.isSyncing {
                                        ProgressView()
                                            .controlSize(.small)
                                    }
                                }
                            }
                        }

                        if let error = store.syncError {
                            Text(error)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color(red: 1.0, green: 0.271, blue: 0.227))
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
                            Text("Suspender pestañas web inactivas:")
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
                                    ? "No hay pestañas inactivas para suspender"
                                    : (count == 1 ? "1 pestaña suspendida" : "\(count) pestañas suspendidas")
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

                    // Platforms
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Plataformas")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("URL de Odoo")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            TextField("https://www.odoo.com", text: $odooURL)
                                .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("URL de Microsoft Teams")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            TextField("https://teams.microsoft.com", text: $teamsURL)
                                .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("URL de Correo Hostinger")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            TextField("https://mail.hostinger.com", text: $hostingerMailURL)
                                .textFieldStyle(.roundedBorder)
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

                    // WhatsApp labels
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nombres de las 3 cuentas de WhatsApp")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        HStack(spacing: 10) {
                            TextField("WhatsApp 1", text: $whatsapp1Label)
                                .textFieldStyle(.roundedBorder)
                            TextField("WhatsApp 2", text: $whatsapp2Label)
                                .textFieldStyle(.roundedBorder)
                            TextField("WhatsApp 3", text: $whatsapp3Label)
                                .textFieldStyle(.roundedBorder)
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
                        odooURL: odooURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "https://www.odoo.com" : odooURL,
                        teamsURL: teamsURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "https://teams.microsoft.com" : teamsURL,
                        whatsapp1Label: whatsapp1Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 1" : whatsapp1Label,
                        whatsapp2Label: whatsapp2Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 2" : whatsapp2Label,
                        whatsapp3Label: whatsapp3Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 3" : whatsapp3Label
                    )
                    store.updateSettings(updated)
                    store.updateHostingerMailURL(hostingerMailURL)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 580, height: 640)
        .background(OrganizaTheme.surfaceBg)
        .onAppear {
            store.syncError = nil
            ramStatusMessage = ""
            odooURL = store.settings.odooURL
            teamsURL = store.settings.teamsURL
            hostingerMailURL = store.hostingerMailURL
            whatsapp1Label = store.settings.whatsapp1Label
            whatsapp2Label = store.settings.whatsapp2Label
            whatsapp3Label = store.settings.whatsapp3Label
        }
    }
}

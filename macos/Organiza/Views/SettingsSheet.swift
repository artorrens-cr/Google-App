import SwiftUI
import AppKit

struct SettingsSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var odooURL = ""
    @State private var teamsURL = ""
    @State private var hostingerMailURL = ""
    @State private var browserHomeURL = ""
    @State private var whatsapp1Label = ""
    @State private var whatsapp2Label = ""
    @State private var whatsapp3Label = ""
    @State private var syncCodeInput = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Configuración")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(OrganizaTheme.textPrimary)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Firebase Sync Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Sincronización Firebase (2 Macs + Web)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        if store.isCloudConnected {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Conectado con Google")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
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
                        } else {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("1. En la app web de Organiza haz clic en Conectar Google (abajo a la derecha) y luego presiona \"Código para Mac\".\n2. Pega ese código aquí abajo y presiona Enlazar:")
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
                                .foregroundStyle(Color(red: 0.973, green: 0.443, blue: 0.443))
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(OrganizaTheme.canvasBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(OrganizaTheme.border, lineWidth: 1)
                    )

                    // Platforms
                    VStack(alignment: .leading, spacing: 10) {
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

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Página de inicio del Navegador")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            TextField("organiza://start o https://www.google.com", text: $browserHomeURL)
                                .textFieldStyle(.roundedBorder)
                        }
                    }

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
                }
            }

            HStack {
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .buttonStyle(.bordered)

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
                    store.browserManager.updateHomeURL(browserHomeURL)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
            }
        }
        .padding(24)
        .frame(width: 540, height: 570)
        .background(OrganizaTheme.surfaceBg)
        .onAppear {
            store.syncError = nil
            odooURL = store.settings.odooURL
            teamsURL = store.settings.teamsURL
            hostingerMailURL = store.hostingerMailURL
            browserHomeURL = store.browserManager.homeURL
            whatsapp1Label = store.settings.whatsapp1Label
            whatsapp2Label = store.settings.whatsapp2Label
            whatsapp3Label = store.settings.whatsapp3Label
        }
    }
}

import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var odooURL = ""
    @State private var teamsURL = ""
    @State private var whatsapp1Label = ""
    @State private var whatsapp2Label = ""
    @State private var whatsapp3Label = ""
    @State private var syncCodeInput = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Configuración")
                .font(.title3.weight(.semibold))

            Form {
                Section("Sincronización Firebase (2 Macs + Web)") {
                    if store.isCloudConnected {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Conectado con Google")
                                    .font(.headline)
                                Text(store.cloudUserEmail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Sincronizar") {
                                Task { await store.syncFromCloud() }
                            }
                            Button("Cerrar sesión", role: .destructive) {
                                store.disconnectCloud()
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Button("Conectar con Google") {
                                    Task { await store.connectGoogleViaBrowser() }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(store.isSyncing)

                                if store.isSyncing {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                            }

                            Text("O pega el código copiado desde Configuración en la app web:")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack {
                                TextField("Pegar código de enlace JSON...", text: $syncCodeInput)
                                    .textFieldStyle(.roundedBorder)
                                Button("Enlazar") {
                                    Task {
                                        await store.connectWithSyncCode(syncCodeInput)
                                        if store.isCloudConnected {
                                            syncCodeInput = ""
                                        }
                                    }
                                }
                                .disabled(syncCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncing)
                            }
                        }
                    }

                    if let error = store.syncError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                Section("Plataformas") {
                    TextField("URL de Odoo", text: $odooURL)
                    TextField("URL de Microsoft Teams", text: $teamsURL)
                }

                Section("Nombres de las 3 cuentas de WhatsApp") {
                    TextField("Cuenta 1", text: $whatsapp1Label)
                    TextField("Cuenta 2", text: $whatsapp2Label)
                    TextField("Cuenta 3", text: $whatsapp3Label)
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                Button("Guardar") {
                    let updated = WorkspaceSettings(
                        odooURL: odooURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "https://www.odoo.com" : odooURL,
                        teamsURL: teamsURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "https://teams.microsoft.com" : teamsURL,
                        whatsapp1Label: whatsapp1Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 1" : whatsapp1Label,
                        whatsapp2Label: whatsapp2Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 2" : whatsapp2Label,
                        whatsapp3Label: whatsapp3Label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "WhatsApp 3" : whatsapp3Label
                    )
                    store.updateSettings(updated)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 520, height: 520)
        .onAppear {
            odooURL = store.settings.odooURL
            teamsURL = store.settings.teamsURL
            whatsapp1Label = store.settings.whatsapp1Label
            whatsapp2Label = store.settings.whatsapp2Label
            whatsapp3Label = store.settings.whatsapp3Label
        }
    }
}

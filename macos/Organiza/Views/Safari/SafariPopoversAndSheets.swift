import SwiftUI
import AppKit

// MARK: - Downloads Popover & Toast

struct SafariDownloadsPopover: View {
    @ObservedObject var browser: SafariBrowserStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Descargas")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                if !browser.downloads.isEmpty {
                    Button("Limpiar") {
                        browser.clearDownloads()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(OrganizaTheme.primaryBlue)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if browser.downloads.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 22))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.7))
                    Text("Sin descargas en esta sesión")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    Text("Se guardan automáticamente en Descargas.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.75))
                }
                .frame(maxWidth: .infinity)
                .padding(24)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(browser.downloads) { dl in
                            HStack(spacing: 10) {
                                Image(systemName: dl.errorMessage != nil ? "exclamationmark.triangle.fill" : (dl.isCompleted ? "doc.fill" : "arrow.down.circle.fill"))
                                    .font(.system(size: 15))
                                    .foregroundStyle(dl.errorMessage != nil ? Color.red : (dl.isCompleted ? OrganizaTheme.primaryBlue : Color.blue))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(dl.filename)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(dl.errorMessage ?? (dl.isCompleted ? "Guardado en Descargas" : "Descargando…"))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(dl.errorMessage != nil ? Color.red : OrganizaTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if dl.isCompleted {
                                    Button {
                                        NSWorkspace.shared.activateFileViewerSelecting([dl.destinationURL])
                                    } label: {
                                        Image(systemName: "magnifyingglass")
                                            .font(.system(size: 11.5))
                                            .frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .help("Mostrar en Finder")
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
        }
        .frame(width: 320)
    }
}

struct SafariSettingsPopover: View {
    @ObservedObject var browser: SafariBrowserStore
    @Binding var showingSettingsPopover: Bool
    @Binding var showingPasswordsSheet: Bool
    @State private var feedbackMessage: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Ajustes del navegador")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                Text("Estilo Safari")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
            }

            // Disposición de pestañas (Compacta vs Separada)
            VStack(alignment: .leading, spacing: 8) {
                Text("Disposición de pestañas")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                HStack(spacing: 10) {
                    ForEach(SafariTabLayout.allCases) { layout in
                        let selected = browser.tabLayout == layout
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                browser.setTabLayout(layout)
                            }
                        } label: {
                            VStack(spacing: 7) {
                                SafariLayoutThumbnail(layout: layout, isSelected: selected)
                                Text(layout.title)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? OrganizaTheme.primaryBlue : OrganizaTheme.textPrimary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? OrganizaTheme.primaryBlue.opacity(0.10) : Color.white.opacity(0.03))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        selected ? OrganizaTheme.primaryBlue : OrganizaTheme.border,
                                        lineWidth: selected ? 1.5 : 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(browser.tabLayout.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(OrganizaTheme.textSecondary)
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Barras y visualización
            VStack(alignment: .leading, spacing: 8) {
                Toggle(
                    "Mostrar barra de favoritos",
                    isOn: Binding(
                        get: { browser.showFavoritesBar },
                        set: { newValue in
                            withAnimation(.easeOut(duration: 0.14)) {
                                browser.setFavoritesBarVisible(newValue)
                            }
                        }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12))

                if browser.tabLayout == .separate {
                    Toggle(
                        "Mostrar siempre barra de pestañas",
                        isOn: Binding(
                            get: { browser.alwaysShowTabStripInSeparate },
                            set: { newValue in
                                withAnimation(.easeOut(duration: 0.14)) {
                                    browser.setAlwaysShowTabStripInSeparate(newValue)
                                }
                            }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 12))
                }
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Motor de búsqueda
            HStack {
                Text("Motor de búsqueda")
                    .font(.system(size: 12))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                Picker(
                    "",
                    selection: Binding(
                        get: { browser.searchEngine },
                        set: { browser.setSearchEngine($0) }
                    )
                ) {
                    ForEach(SafariSearchEngine.allCases) { engine in
                        Text(engine.title).tag(engine)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 130)
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Favoritos (Importar / Exportar / Firebase)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Favoritos")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    Spacer()
                    Text("\(browser.totalBookmarksCount)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Toggle(
                    "Sincronizar favoritos con Firebase",
                    isOn: Binding(
                        get: { browser.syncBookmarksWithCloud },
                        set: { browser.setSyncBookmarksWithCloud($0) }
                    )
                )
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 12))

                HStack(spacing: 8) {
                    Button("Importar favoritos…") {
                        browser.importBookmarksWithPanel { msg in
                            showFeedback(msg)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Exportar favoritos…") {
                        browser.exportBookmarksWithPanel { msg in
                            showFeedback(msg)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(browser.totalBookmarksCount == 0)
                }
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Contraseñas (Llavero de macOS + Touch ID)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Contraseñas", systemImage: "key.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    Spacer()
                    Text("\(browser.passwordVault.credentials.count)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                HStack(spacing: 8) {
                    Button("Importar CSV…") {
                        browser.passwordVault.importPasswordsCSVWithPanel { msg in
                            showFeedback(msg)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Gestionar…") {
                        showingSettingsPopover = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            showingPasswordsSheet = true
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .controlSize(.small)
                }
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Privacidad y datos
            VStack(alignment: .leading, spacing: 8) {
                Text("Privacidad")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                HStack(spacing: 8) {
                    Button("Borrar historial") {
                        browser.clearHistory()
                        showFeedback("Historial borrado")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(browser.history.isEmpty)

                    Button("Borrar caché y cookies") {
                        browser.clearWebsiteData {
                            showFeedback("Caché y cookies eliminados")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let feedbackMessage {
                    Text(feedbackMessage)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.green)
                }
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private func showFeedback(_ message: String) {
        feedbackMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            if feedbackMessage == message {
                feedbackMessage = nil
            }
        }
    }
}

struct SafariSavePasswordBanner: View {
    let pending: SafariPendingPasswordSave
    let onSave: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill")
                .font(.system(size: 13))
                .foregroundStyle(OrganizaTheme.primaryBlue)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(OrganizaTheme.primaryBlue.opacity(0.14))
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(pending.isUpdate ? "¿Actualizar contraseña para \(pending.host)?" : "¿Guardar contraseña para \(pending.host)?")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Text(pending.username)
                    .font(.system(size: 11))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 10)

            Button("Ahora no", action: onDismiss)
                .buttonStyle(.bordered)
                .controlSize(.small)

            Button(pending.isUpdate ? "Actualizar" : "Guardar", action: onSave)
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: 500)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.42), radius: 14, y: 6)
    }
}

struct SafariAutofillPopover: View {
    let credentials: [SafariSavedCredential]
    let onSelect: (SafariSavedCredential) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "touchid")
                    .font(.system(size: 12))
                    .foregroundStyle(OrganizaTheme.primaryBlue)
                Text("Autocompletar cuenta")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            ForEach(credentials) { cred in
                Button {
                    onSelect(cred)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.primaryBlue)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(cred.username)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                            Text(cred.displaySite)
                                .font(.system(size: 10.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text("Rellenar")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(OrganizaTheme.primaryBlue)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(width: 270)
    }
}

struct SafariPasswordsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var browser: SafariBrowserStore

    @State private var searchQuery = ""
    @State private var revealedIDs: [UUID: String] = [:]
    @State private var showingAddForm = false
    @State private var newSite = ""
    @State private var newUsername = ""
    @State private var newPassword = ""
    @State private var statusBanner: String? = nil

    private var filteredCredentials: [SafariSavedCredential] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return browser.passwordVault.credentials }
        return browser.passwordVault.credentials.filter {
            $0.title.lowercased().contains(q)
                || $0.host.lowercased().contains(q)
                || $0.username.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(OrganizaTheme.primaryBlue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Contraseñas del navegador")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        Text("Guardadas en el Llavero de macOS con Touch ID")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    TextField("Buscar sitio o usuario…", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(OrganizaTheme.canvasBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(OrganizaTheme.border, lineWidth: 1)
                )

                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        showingAddForm.toggle()
                    }
                } label: {
                    Label("Nueva", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Importar CSV…") {
                    browser.passwordVault.importPasswordsCSVWithPanel { msg in
                        showStatus(msg)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .controlSize(.small)

                Button("Exportar CSV…") {
                    browser.passwordVault.exportPasswordsCSVWithPanel { msg in
                        showStatus(msg)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(browser.passwordVault.credentials.isEmpty)
            }

            if let statusBanner {
                Text(statusBanner)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.green)
            }

            if showingAddForm {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("Sitio web (ej. odoo.com)", text: $newSite)
                            .textFieldStyle(.roundedBorder)
                        TextField("Usuario o correo", text: $newUsername)
                            .textFieldStyle(.roundedBorder)
                        SecureField("Contraseña", text: $newPassword)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Spacer()
                        Button("Cancelar") {
                            showingAddForm = false
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("Guardar en Llavero") {
                            if browser.passwordVault.upsertCredential(
                                title: newSite,
                                urlString: newSite,
                                username: newUsername,
                                password: newPassword
                            ) {
                                newSite = ""
                                newUsername = ""
                                newPassword = ""
                                showingAddForm = false
                                showStatus("Contraseña guardada en el Llavero")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OrganizaTheme.primaryBlue)
                        .controlSize(.small)
                        .disabled(
                            newSite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || newUsername.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || newPassword.isEmpty
                        )
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(OrganizaTheme.canvasBg.opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(OrganizaTheme.border, lineWidth: 1)
                )
            }

            if filteredCredentials.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "key.slash")
                        .font(.system(size: 24))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.65))
                    Text(browser.passwordVault.credentials.isEmpty ? "No hay contraseñas guardadas" : "Sin coincidencias")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Puedes importarlas desde Safari (Archivo → Exportar → Contraseñas…) o guardarlas al iniciar sesión en cualquier sitio.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredCredentials) { cred in
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(OrganizaTheme.primaryBlue.opacity(0.14))
                                    .frame(width: 30, height: 30)
                                    .overlay(
                                        Text(String(cred.displaySite.prefix(1)).uppercased())
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(OrganizaTheme.primaryBlue)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cred.displaySite)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(cred.username)
                                        .font(.system(size: 11))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                        .lineLimit(1)
                                    if let revealed = revealedIDs[cred.id] {
                                        Text(revealed)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(OrganizaTheme.primaryBlue)
                                            .textSelection(.enabled)
                                    }
                                }

                                Spacer()

                                Button("Copiar usuario") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(cred.username, forType: .string)
                                    showStatus("Usuario copiado")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button(revealedIDs[cred.id] == nil ? "Ver / Copiar clave" : "Ocultar") {
                                    if revealedIDs[cred.id] != nil {
                                        revealedIDs.removeValue(forKey: cred.id)
                                    } else {
                                        Task { @MainActor in
                                            let ok = await browser.passwordVault.authenticateUser(
                                                reason: "Confirma tu identidad para ver la contraseña de \(cred.displaySite)"
                                            )
                                            if ok, let pw = browser.passwordVault.readPassword(for: cred.id) {
                                                revealedIDs[cred.id] = pw
                                                NSPasteboard.general.clearContents()
                                                NSPasteboard.general.setString(pw, forType: .string)
                                                showStatus("Contraseña copiada al portapapeles")
                                            }
                                        }
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button(role: .destructive) {
                                    revealedIDs.removeValue(forKey: cred.id)
                                    browser.passwordVault.deleteCredential(cred.id)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .help("Eliminar contraseña")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(OrganizaTheme.canvasBg.opacity(0.6))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(OrganizaTheme.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 610, height: 500)
        .background(OrganizaTheme.surfaceBg)
    }

    private func showStatus(_ msg: String) {
        statusBanner = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            if statusBanner == msg {
                statusBanner = nil
            }
        }
    }
}

private struct SafariLayoutThumbnail: View {
    let layout: SafariTabLayout
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 3) {
            if layout == .compact {
                HStack(spacing: 3) {
                    Circle().fill(Color.white.opacity(0.25)).frame(width: 4, height: 4)
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 24, height: 8)
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(isSelected ? OrganizaTheme.primaryBlue.opacity(0.65) : Color.white.opacity(0.35))
                        .frame(maxWidth: .infinity)
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 24, height: 8)
                }
                .padding(.horizontal, 4)
                .padding(.top, 5)

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.05))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(4)
            } else {
                HStack(spacing: 3) {
                    Circle().fill(Color.white.opacity(0.25)).frame(width: 4, height: 4)
                    Spacer()
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.white.opacity(0.30))
                        .frame(width: 52, height: 7)
                    Spacer()
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)

                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(isSelected ? OrganizaTheme.primaryBlue.opacity(0.65) : Color.white.opacity(0.28))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white.opacity(0.12))
                        .frame(height: 6)
                }
                .padding(.horizontal, 4)

                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.05))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding([.horizontal, .bottom], 4)
            }
        }
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(red: 0.11, green: 0.12, blue: 0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
        )
    }
}

struct SafariDownloadToastView: View {
    let record: SafariDownloadRecord
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: record.errorMessage != nil ? "exclamationmark.triangle.fill" : (record.isCompleted ? "checkmark.circle.fill" : "arrow.down.circle.fill"))
                .font(.system(size: 15))
                .foregroundStyle(record.errorMessage != nil ? Color.red : (record.isCompleted ? Color.green : Color.blue))

            VStack(alignment: .leading, spacing: 2) {
                Text(record.filename)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)

                Text(record.errorMessage ?? (record.isCompleted ? "Guardado en Descargas" : "Descargando archivo…"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(record.errorMessage != nil ? Color.red : OrganizaTheme.textSecondary)
                    .lineLimit(1)
            }

            if record.isCompleted {
                Button("Abrir") {
                    NSWorkspace.shared.open(record.destinationURL)
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .controlSize(.small)

                Button("Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([record.destinationURL])
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(OrganizaTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 16, y: 6)
        .padding(16)
    }
}

import SwiftUI
import WebKit
import AppKit

// MARK: - Safari Unified Top Toolbar

struct SafariToolbarView: View {
    @ObservedObject var browser: SafariBrowserStore
    @ObservedObject var activeTab: SafariTabState
    @Binding var showingDownloadsPopover: Bool
    @Binding var showingSettingsPopover: Bool
    @Binding var showingPasswordsSheet: Bool

    var body: some View {
        HStack(spacing: 8) {
            // Leading navigation controls
            HStack(spacing: 2) {
                SafariToolbarIconButton(
                    systemName: "sidebar.leading",
                    isActive: browser.showSidebar,
                    helpText: "Mostrar u ocultar barra lateral"
                ) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        browser.showSidebar.toggle()
                    }
                }

                HStack(spacing: 1) {
                    SafariToolbarIconButton(
                        systemName: "chevron.left",
                        isDisabled: !activeTab.canGoBack,
                        helpText: "Atrás"
                    ) {
                        activeTab.controller.goBack()
                    }
                    .contextMenu {
                        ForEach(Array(activeTab.backItems.prefix(12).enumerated()), id: \.offset) { _, item in
                            Button(item.title?.isEmpty == false ? item.title! : (item.url.host ?? item.url.absoluteString)) {
                                activeTab.controller.go(to: item)
                            }
                        }
                    }

                    SafariToolbarIconButton(
                        systemName: "chevron.right",
                        isDisabled: !activeTab.canGoForward,
                        helpText: "Adelante"
                    ) {
                        activeTab.controller.goForward()
                    }
                    .contextMenu {
                        ForEach(Array(activeTab.forwardItems.prefix(12).enumerated()), id: \.offset) { _, item in
                            Button(item.title?.isEmpty == false ? item.title! : (item.url.host ?? item.url.absoluteString)) {
                                activeTab.controller.go(to: item)
                            }
                        }
                    }
                }
            }

            // Center: Compact inline tabs + active URL bar OR Separate centered URL bar
            if browser.tabLayout == .compact && browser.tabs.count > 1 {
                GeometryReader { geo in
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(browser.tabs) { tab in
                                    if tab.id == browser.activeTabID {
                                        SafariSmartAddressBar(
                                            browser: browser,
                                            tab: tab,
                                            isCompactMode: true,
                                            canClose: true,
                                            onClose: { browser.closeTab(tab.id) }
                                        )
                                        .frame(minWidth: 260, idealWidth: 380, maxWidth: 460)
                                        .id(tab.id)
                                    } else {
                                        SafariCompactInactiveTab(
                                            tab: tab,
                                            onSelect: { browser.selectTab(tab.id) },
                                            onClose: { browser.closeTab(tab.id) }
                                        )
                                        .id(tab.id)
                                    }
                                }
                            }
                            .padding(.horizontal, 4)
                            .frame(minWidth: geo.size.width, alignment: .center)
                        }
                        .onChange(of: browser.activeTabID) { _, id in
                            withAnimation(.easeOut(duration: 0.16)) {
                                proxy.scrollTo(id, anchor: .center)
                            }
                        }
                        .onChange(of: browser.tabs.count) { _, _ in
                            withAnimation(.easeOut(duration: 0.16)) {
                                proxy.scrollTo(browser.activeTabID, anchor: .center)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
            } else {
                Spacer(minLength: 8)

                SafariSmartAddressBar(
                    browser: browser,
                    tab: activeTab,
                    isCompactMode: browser.tabLayout == .compact,
                    canClose: false,
                    onClose: {}
                )
                .frame(maxWidth: 640)

                Spacer(minLength: 8)
            }

            // Trailing Safari utility cluster
            HStack(spacing: 2) {
                SafariToolbarIconButton(
                    systemName: "doc.text.magnifyingglass",
                    isActive: browser.showFindBar,
                    isDisabled: activeTab.isStartPage,
                    helpText: "Buscar en la página (⌘F)"
                ) {
                    browser.toggleFindBar()
                }

                SafariToolbarIconButton(
                    systemName: "star.square.on.square",
                    isActive: browser.showFavoritesBar,
                    helpText: "Barra de favoritos (⇧⌘B)"
                ) {
                    withAnimation(.easeOut(duration: 0.14)) {
                        browser.toggleFavoritesBar()
                    }
                }

                SafariToolbarIconButton(
                    systemName: browser.hasActiveDownloads ? "arrow.down.circle.fill" : "arrow.down.circle",
                    isActive: showingDownloadsPopover || browser.hasActiveDownloads,
                    helpText: "Descargas"
                ) {
                    showingDownloadsPopover.toggle()
                }
                .popover(isPresented: $showingDownloadsPopover, arrowEdge: .bottom) {
                    SafariDownloadsPopover(browser: browser)
                }

                Menu {
                    if !activeTab.urlString.isEmpty {
                        Button("Copiar enlace") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(activeTab.urlString, forType: .string)
                        }
                        if let url = URL(string: activeTab.urlString) {
                            Button("Abrir en Safari del sistema") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        Divider()
                    }
                    Button("Ir a Página de inicio") {
                        activeTab.controller.showStartPage()
                    }
                    if activeTab.zoomFactor != 1.0 {
                        Button("Restablecer zoom (\(Int(round(activeTab.zoomFactor * 100)))%)") {
                            browser.resetZoom()
                        }
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 26)
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Compartir y acciones")

                SafariToolbarIconButton(
                    systemName: "plus",
                    helpText: "Nueva pestaña (⌘T)"
                ) {
                    browser.createTab(initialURL: "", select: true)
                    browser.triggerAddressBarFocus()
                }

                SafariToolbarIconButton(
                    systemName: "gearshape",
                    isActive: showingSettingsPopover,
                    helpText: "Ajustes del navegador"
                ) {
                    showingSettingsPopover.toggle()
                }
                .popover(isPresented: $showingSettingsPopover, arrowEdge: .bottom) {
                    SafariSettingsPopover(
                        browser: browser,
                        showingSettingsPopover: $showingSettingsPopover,
                        showingPasswordsSheet: $showingPasswordsSheet
                    )
                }

                SafariToolbarIconButton(
                    systemName: "square.on.square",
                    isActive: browser.showTabOverview,
                    helpText: "Mostrar todas las pestañas"
                ) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        browser.showTabOverview.toggle()
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(OrganizaTheme.surfaceBg)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
    }
}

struct SafariToolbarIconButton: View {
    let systemName: String
    var isActive: Bool = false
    var isDisabled: Bool = false
    let helpText: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(
                    isDisabled
                        ? OrganizaTheme.textSecondary.opacity(0.35)
                        : (isActive ? OrganizaTheme.primaryBlue : OrganizaTheme.textPrimary.opacity(0.88))
                )
                .frame(width: 28, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isActive
                                ? OrganizaTheme.primaryBlue.opacity(0.14)
                                : (isHovered && !isDisabled ? Color.white.opacity(0.08) : Color.clear)
                        )
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}

// MARK: - Safari Smart Search & Address Bar

private struct SafariSmartAddressBar: View {
    @ObservedObject var browser: SafariBrowserStore
    @ObservedObject var tab: SafariTabState
    let isCompactMode: Bool
    let canClose: Bool
    let onClose: () -> Void

    @State private var isHovered = false
    @State private var showingAutofillPopover = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let isEditing = browser.isEditingAddressBar
        let matchedCredentials = tab.isStartPage ? [] : browser.passwordVault.matchingCredentials(for: tab.urlString)

        HStack(spacing: 6) {
            if isEditing {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                TextField("Buscar o escribir un sitio web", text: $browser.addressBarDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .focused($fieldFocused)
                    .onSubmit {
                        let target = browser.addressBarDraft
                        finishEditing(commit: true, target: target)
                    }
                    .onExitCommand {
                        finishEditing(commit: false, target: "")
                    }

                if !browser.addressBarDraft.isEmpty {
                    Button {
                        browser.addressBarDraft = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                // Unfocused Safari centered domain / search prompt
                HStack(spacing: 5) {
                    if isCompactMode && canClose && isHovered {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(Color.white.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                        .help("Cerrar pestaña (⌘W)")
                    } else if !tab.isStartPage {
                        Button {
                            browser.toggleBookmarkForActiveTab()
                        } label: {
                            Image(systemName: browser.isActivePageBookmarked ? "star.fill" : "star")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(
                                    browser.isActivePageBookmarked
                                        ? Color.yellow
                                        : OrganizaTheme.textSecondary.opacity(isHovered ? 0.9 : 0.45)
                                )
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(browser.isActivePageBookmarked ? "Quitar de favoritos" : "Añadir a favoritos")
                    } else {
                        Spacer().frame(width: 20)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        if tab.isStartPage {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            Text("Buscar o escribir un sitio web")
                                .font(.system(size: 12.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .lineLimit(1)
                        } else {
                            if tab.isSecure {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            Text(tab.displayDomain)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Spacer(minLength: 4)

                    if !tab.isStartPage || tab.isLoading {
                        HStack(spacing: 2) {
                            if !matchedCredentials.isEmpty {
                                Button {
                                    showingAutofillPopover.toggle()
                                } label: {
                                    Image(systemName: "key.fill")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(OrganizaTheme.primaryBlue)
                                        .frame(width: 20, height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Autocompletar contraseña (Touch ID)")
                                .popover(isPresented: $showingAutofillPopover, arrowEdge: .bottom) {
                                    SafariAutofillPopover(
                                        credentials: matchedCredentials,
                                        onSelect: { cred in
                                            showingAutofillPopover = false
                                            browser.autofillCredential(cred)
                                        }
                                    )
                                }
                            }

                            if isCompactMode && canClose && isHovered {
                                Button {
                                    browser.toggleBookmarkForActiveTab()
                                } label: {
                                    Image(systemName: browser.isActivePageBookmarked ? "star.fill" : "star")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(browser.isActivePageBookmarked ? Color.yellow : OrganizaTheme.textSecondary)
                                        .frame(width: 18, height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(browser.isActivePageBookmarked ? "Quitar de favoritos" : "Añadir a favoritos")
                            }

                            Button {
                                browser.reloadOrStopActiveTab()
                            } label: {
                                Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(tab.isLoading ? "Detener carga" : "Recargar página (⌘R)")
                        }
                    } else {
                        Spacer().frame(width: 20)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    beginEditing()
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isEditing ? Color(red: 0.10, green: 0.11, blue: 0.13) : OrganizaTheme.elevatedBg.opacity(isHovered ? 0.95 : 0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isEditing ? OrganizaTheme.primaryBlue.opacity(0.85) : OrganizaTheme.borderStrong.opacity(0.75),
                    lineWidth: isEditing ? 1.5 : 0.75
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            if tab.isLoading && tab.estimatedProgress < 1.0 {
                GeometryReader { geo in
                    Rectangle()
                        .fill(OrganizaTheme.primaryBlue)
                        .frame(width: max(18, geo.size.width * tab.estimatedProgress), height: 2)
                        .animation(.easeOut(duration: 0.15), value: tab.estimatedProgress)
                }
                .frame(height: 2)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .allowsHitTesting(false)
            }
        }
        .onHover { isHovered = $0 }
        .onChange(of: fieldFocused) { _, focused in
            if !focused && browser.isEditingAddressBar {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    if !fieldFocused {
                        browser.isEditingAddressBar = false
                    }
                }
            }
        }
        .onChange(of: browser.isEditingAddressBar) { _, editing in
            if !editing && fieldFocused {
                fieldFocused = false
            }
        }
        .onChange(of: browser.focusAddressBarNonce) { _, _ in
            beginEditing()
        }
        .onChange(of: browser.activeTabID) { _, _ in
            browser.isEditingAddressBar = false
            fieldFocused = false
        }
    }

    private func beginEditing() {
        browser.addressBarDraft = tab.urlString
        browser.isEditingAddressBar = true
        fieldFocused = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
        }
    }

    private func finishEditing(commit: Bool, target: String) {
        browser.isEditingAddressBar = false
        fieldFocused = false
        if commit {
            browser.navigateActiveTab(to: target)
        }
    }
}

private struct SafariCompactInactiveTab: View {
    @ObservedObject var tab: SafariTabState
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                if isHovered {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 16, height: 16)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .help("Cerrar pestaña (⌘W)")
                } else if tab.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.65)
                } else if let icon = tab.favicon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 13, height: 13)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                } else {
                    Image(systemName: tab.isStartPage ? "safari" : "globe")
                        .font(.system(size: 11))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
            }
            .frame(width: 16, height: 16)

            Text(tab.displayTabTitle)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(OrganizaTheme.textSecondary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 110, maxWidth: 175, minHeight: 28, maxHeight: 28)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? Color.white.opacity(0.06) : Color.white.opacity(0.02))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isHovered ? OrganizaTheme.borderStrong.opacity(0.6) : OrganizaTheme.border.opacity(0.45), lineWidth: 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture(perform: onSelect)
        .onHover { isHovered = $0 }
    }
}

struct SafariAutocompleteDropdown: View {
    @ObservedObject var browser: SafariBrowserStore

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(browser.autocompleteSuggestions) { item in
                Button {
                    browser.navigateActiveTab(to: item.urlString)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.iconName)
                            .font(.system(size: 11))
                            .foregroundStyle(item.isBookmark ? Color.yellow : OrganizaTheme.textSecondary)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                            Text(item.subtitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .frame(maxWidth: 540)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 14, y: 6)
    }
}

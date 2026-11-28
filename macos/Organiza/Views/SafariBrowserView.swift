import SwiftUI
import WebKit
import AppKit

struct SafariBrowserView: View {
    @ObservedObject var browser: SafariBrowserStore
    var refreshNonce: Int = 0
    @State private var showingDownloadsPopover = false
    @State private var showingSettingsPopover = false
    @State private var showingPasswordsSheet = false
    @State private var showingAddFavoriteSheet = false

    var body: some View {
        let currentTab = browser.activeTab

        VStack(spacing: 0) {
            SafariToolbarView(
                browser: browser,
                activeTab: currentTab,
                showingDownloadsPopover: $showingDownloadsPopover,
                showingSettingsPopover: $showingSettingsPopover,
                showingPasswordsSheet: $showingPasswordsSheet
            )
            .zIndex(20)

            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    if browser.showFavoritesBar && !browser.bookmarks.isEmpty {
                        SafariFavoritesBarView(browser: browser)
                    }

                    if browser.shouldShowSeparateTabStrip {
                        SafariTabStripView(browser: browser)
                    }

                    HStack(spacing: 0) {
                        if browser.showSidebar {
                            SafariSidebarView(browser: browser)
                            Rectangle()
                                .fill(OrganizaTheme.border)
                                .frame(width: 1)
                        }

                        ZStack(alignment: .bottomTrailing) {
                            ZStack(alignment: .topTrailing) {
                                ZStack {
                                    ForEach(browser.tabs) { tab in
                                        SafariTabWebLayer(
                                            tab: tab,
                                            isActive: tab.id == browser.activeTabID,
                                            isOverviewOpen: browser.showTabOverview,
                                            refreshNonce: refreshNonce
                                        )
                                    }

                                    SafariActiveOverlayLayer(
                                        browser: browser,
                                        tab: currentTab,
                                        showingAddFavoriteSheet: $showingAddFavoriteSheet
                                    )

                                    if browser.showTabOverview {
                                        SafariTabOverviewGrid(browser: browser)
                                            .transition(.opacity.combined(with: .scale(scale: 0.985)))
                                    }
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(OrganizaTheme.canvasBg)

                                if browser.showFindBar && !currentTab.isStartPage && !browser.showTabOverview {
                                    SafariFindBarView(browser: browser)
                                        .padding(.top, 10)
                                        .padding(.trailing, 14)
                                }
                            }

                            if let toast = browser.activeDownloadToast {
                                SafariDownloadToastView(
                                    record: toast,
                                    onDismiss: { browser.dismissDownloadToast() }
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if browser.isEditingAddressBar && !browser.autocompleteSuggestions.isEmpty {
                    SafariAutocompleteDropdown(browser: browser)
                        .padding(.top, 6)
                        .zIndex(30)
                }

                if let pendingSave = browser.pendingPasswordSave {
                    SafariSavePasswordBanner(
                        pending: pendingSave,
                        onSave: { browser.confirmPendingPasswordSave() },
                        onDismiss: { browser.dismissPendingPasswordSave() }
                    )
                    .padding(.top, 8)
                    .zIndex(28)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(OrganizaTheme.canvasBg)
        .sheet(isPresented: $showingAddFavoriteSheet) {
            AddFavoriteSheet(
                folderOptions: browser.allFolderOptions
            ) { title, url, folderID in
                browser.addFavorite(title: title, urlString: url, parentFolderID: folderID)
            }
        }
        .sheet(isPresented: $showingPasswordsSheet) {
            SafariPasswordsSheet(browser: browser)
        }
    }
}

// MARK: - Safari Unified Top Toolbar

private struct SafariToolbarView: View {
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

private struct SafariToolbarIconButton: View {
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

private struct SafariAutocompleteDropdown: View {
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

// MARK: - Conditional Safari Tab Strip (Shown only when 2+ tabs are open)

private struct SafariTabStripView: View {
    @ObservedObject var browser: SafariBrowserStore

    var body: some View {
        HStack(spacing: 0) {
            GeometryReader { geo in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(browser.tabs) { tab in
                            SafariTabStripItem(
                                tab: tab,
                                isSelected: tab.id == browser.activeTabID,
                                onSelect: { browser.selectTab(tab.id) },
                                onClose: { browser.closeTab(tab.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(minWidth: geo.size.width, alignment: .center)
                }
            }
            .frame(height: 30)

            Button {
                browser.createTab(initialURL: "", select: true)
                browser.triggerAddressBarFocus()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Nueva pestaña")
            .padding(.trailing, 4)
        }
        .frame(height: 30)
        .background(Color(red: 0.098, green: 0.104, blue: 0.118))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
    }
}

private struct SafariTabStripItem: View {
    @ObservedObject var tab: SafariTabState
    let isSelected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .frame(width: 15, height: 15)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(isHovered ? 0.14 : 0))
                    )
                    .opacity(isHovered || isSelected ? 1 : 0)
            }
            .buttonStyle(.plain)
            .help("Cerrar pestaña (⌘W)")

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                if tab.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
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

                Text(tab.displayTabTitle)
                    .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Spacer().frame(width: 15)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 140, maxWidth: 220, minHeight: 28, maxHeight: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    isSelected
                        ? OrganizaTheme.elevatedBg
                        : (isHovered ? Color.white.opacity(0.05) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isSelected ? OrganizaTheme.borderStrong.opacity(0.75) : Color.clear, lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Optional Favorites Bar

private struct SafariFavoritesBarView: View {
    @ObservedObject var browser: SafariBrowserStore

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(browser.bookmarks) { bm in
                        if bm.isFolder {
                            Menu {
                                SafariFolderMenuItems(items: bm.children, browser: browser)
                                if !bm.allLeafBookmarks.isEmpty {
                                    Divider()
                                    Button("Abrir todos en pestañas (\(bm.totalLeafCount))") {
                                        browser.openAllBookmarks(in: bm)
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "folder.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(bm.tintColor)
                                    Text(bm.title)
                                        .font(.system(size: 11))
                                        .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.88))
                                        .lineLimit(1)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 8, weight: .semibold))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.white.opacity(0.05))
                                )
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .contextMenu {
                                Button("Abrir todos en pestañas") {
                                    browser.openAllBookmarks(in: bm)
                                }
                                Divider()
                                Button("Eliminar carpeta", role: .destructive) {
                                    browser.removeBookmark(bm.id)
                                }
                            }
                        } else {
                            Button {
                                browser.navigateActiveTab(to: bm.urlString)
                            } label: {
                                HStack(spacing: 5) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(bm.tintColor)
                                        .frame(width: 13, height: 13)
                                        .overlay(
                                            Text(bm.monogram)
                                                .font(.system(size: 8, weight: .bold))
                                                .foregroundStyle(.white)
                                        )
                                    Text(bm.title)
                                        .font(.system(size: 11))
                                        .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.88))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.white.opacity(0.04))
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Abrir en nueva pestaña") {
                                    browser.createTab(initialURL: bm.urlString, select: true)
                                }
                                Divider()
                                Button("Eliminar marcador", role: .destructive) {
                                    browser.removeBookmark(bm.id)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(minWidth: geo.size.width, alignment: .center)
            }
        }
        .frame(height: 26)
        .background(OrganizaTheme.surfaceBg.opacity(0.92))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
    }
}

private struct SafariFolderMenuItems: View {
    let items: [SafariBookmarkItem]
    @ObservedObject var browser: SafariBrowserStore

    var body: some View {
        ForEach(items) { item in
            if item.isFolder {
                Menu(item.title) {
                    SafariFolderMenuItems(items: item.children, browser: browser)
                    if !item.allLeafBookmarks.isEmpty {
                        Divider()
                        Button("Abrir todos en pestañas") {
                            browser.openAllBookmarks(in: item)
                        }
                    }
                }
            } else {
                Button(item.title) {
                    browser.navigateActiveTab(to: item.urlString)
                }
            }
        }
    }
}

// MARK: - Collapsible Safari Sidebar (Favoritos & Historial)

private struct SafariSidebarView: View {
    @ObservedObject var browser: SafariBrowserStore
    @State private var showingNewFolderInput = false
    @State private var newFolderTitle = ""

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $browser.sidebarSection) {
                ForEach(SafariSidebarSection.allCases) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if browser.sidebarSection == .favorites {
                VStack(spacing: 0) {
                    HStack {
                        Text("\(browser.totalBookmarksCount) favoritos")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) {
                                showingNewFolderInput.toggle()
                            }
                        } label: {
                            Label("Carpeta", systemImage: "folder.badge.plus")
                                .font(.system(size: 11))
                                .foregroundStyle(OrganizaTheme.primaryBlue)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)

                    if showingNewFolderInput {
                        HStack(spacing: 6) {
                            TextField("Nombre de carpeta", text: $newFolderTitle)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11))
                                .onSubmit {
                                    commitNewFolder()
                                }
                            Button("Crear") {
                                commitNewFolder()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(OrganizaTheme.primaryBlue)
                            .controlSize(.mini)
                            .disabled(newFolderTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 8)
                    }

                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(browser.bookmarks) { bm in
                                SafariSidebarBookmarkRow(item: bm, depth: 0, browser: browser)
                            }
                        }
                        .padding(6)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    if !browser.history.isEmpty {
                        HStack {
                            Text("Recientes")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            Spacer()
                            Button("Borrar historial") {
                                browser.clearHistory()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.primaryBlue)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }

                    if browser.history.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "clock")
                                .font(.system(size: 20))
                                .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.6))
                            Text("Sin historial reciente")
                                .font(.system(size: 12))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(browser.history) { item in
                                    Button {
                                        browser.navigateActiveTab(to: item.urlString)
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "globe")
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                                .frame(width: 18)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(item.title)
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                                    .lineLimit(1)
                                                Text(item.host)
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
                                    .contextMenu {
                                        Button("Abrir en nueva pestaña") {
                                            browser.createTab(initialURL: item.urlString, select: true)
                                        }
                                    }
                                }
                            }
                            .padding(6)
                        }
                    }
                }
            }
        }
        .frame(width: 240)
        .background(OrganizaTheme.surfaceBg)
    }

    private func commitNewFolder() {
        let trimmed = newFolderTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        browser.createFolder(title: trimmed)
        newFolderTitle = ""
        showingNewFolderInput = false
    }
}

private struct SafariSidebarBookmarkRow: View {
    let item: SafariBookmarkItem
    let depth: Int
    @ObservedObject var browser: SafariBrowserStore
    @State private var isExpanded = false

    var body: some View {
        if item.isFolder {
            VStack(spacing: 1) {
                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 12)
                        Image(systemName: "folder.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(item.tintColor)
                            .frame(width: 20, height: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                            Text(item.host)
                                .font(.system(size: 10))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.leading, CGFloat(8 + depth * 14))
                    .padding(.trailing, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Abrir todos en pestañas") {
                        browser.openAllBookmarks(in: item)
                    }
                    Divider()
                    Button("Eliminar carpeta", role: .destructive) {
                        browser.removeBookmark(item.id)
                    }
                }

                if isExpanded {
                    ForEach(item.children) { child in
                        SafariSidebarBookmarkRow(item: child, depth: depth + 1, browser: browser)
                    }
                }
            }
        } else {
            Button {
                browser.navigateActiveTab(to: item.urlString)
            } label: {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(item.tintColor)
                        .frame(width: 20, height: 20)
                        .overlay(
                            Text(item.monogram)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.white)
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .lineLimit(1)
                        Text(item.host)
                            .font(.system(size: 10.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.leading, CGFloat(10 + depth * 14))
                .padding(.trailing, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Abrir en nueva pestaña") {
                    browser.createTab(initialURL: item.urlString, select: true)
                }
                Divider()
                Button("Eliminar", role: .destructive) {
                    browser.removeBookmark(item.id)
                }
            }
        }
    }
}

// MARK: - WebLayer & Active Overlay (Start Page / Error)

private struct SafariTabWebLayer: View {
    @ObservedObject var tab: SafariTabState
    let isActive: Bool
    let isOverviewOpen: Bool
    var refreshNonce: Int = 0

    var body: some View {
        let shouldShowWeb = isActive && !tab.isStartPage && !isOverviewOpen
        IsolatedWKWebViewRepresentable(
            webView: tab.controller.webView,
            isVisible: shouldShowWeb,
            refreshNonce: refreshNonce
        )
        .opacity(shouldShowWeb ? 1 : 0)
        .allowsHitTesting(shouldShowWeb)
        .zIndex(shouldShowWeb ? 1 : 0)
    }
}

private struct SafariActiveOverlayLayer: View {
    @ObservedObject var browser: SafariBrowserStore
    @ObservedObject var tab: SafariTabState
    @Binding var showingAddFavoriteSheet: Bool

    var body: some View {
        if tab.isStartPage && !browser.showTabOverview {
            SafariStartPageView(
                browser: browser,
                onAddFavorite: { showingAddFavoriteSheet = true }
            )
            .zIndex(2)
        } else if let errorMsg = tab.loadErrorMessage, !browser.showTabOverview {
            VStack(spacing: 12) {
                Image(systemName: "safari")
                    .font(.system(size: 30))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                Text("Safari no puede abrir la página")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                Text(errorMsg)
                    .font(.system(size: 12))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)

                HStack(spacing: 10) {
                    Button("Reintentar") {
                        tab.controller.reloadOrStop()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)

                    Button("Página de inicio") {
                        tab.controller.showStartPage()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.top, 4)
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg.opacity(0.96))
            .zIndex(3)
        }
    }
}

// MARK: - Safari Start Page

private struct SafariStartPageView: View {
    @ObservedObject var browser: SafariBrowserStore
    let onAddFavorite: () -> Void

    @State private var currentFolderID: UUID? = nil

    private let columns = [GridItem(.adaptive(minimum: 92, maximum: 112), spacing: 18)]

    private var activeFolder: SafariBookmarkItem? {
        guard let currentFolderID else { return nil }
        return browser.folder(withID: currentFolderID)
    }

    private var displayedBookmarks: [SafariBookmarkItem] {
        activeFolder?.children ?? browser.bookmarks
    }

    private var breadcrumbs: [SafariBookmarkItem] {
        guard let currentFolderID else { return [] }
        return browser.breadcrumbPath(to: currentFolderID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                // Favoritos Grid
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        if !breadcrumbs.isEmpty {
                            Button {
                                withAnimation(.easeOut(duration: 0.14)) {
                                    currentFolderID = nil
                                }
                            } label: {
                                Text("Favoritos")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            .buttonStyle(.plain)

                            ForEach(breadcrumbs) { crumb in
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                Button {
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        currentFolderID = crumb.id
                                    }
                                } label: {
                                    Text(crumb.title)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundStyle(crumb.id == currentFolderID ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            Text("Favoritos")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                        }

                        Spacer()

                        Button {
                            onAddFavorite()
                        } label: {
                            Label("Añadir favorito", systemImage: "plus")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        ForEach(displayedBookmarks) { bm in
                            if bm.isFolder {
                                Button {
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        currentFolderID = bm.id
                                    }
                                } label: {
                                    VStack(spacing: 8) {
                                        SafariFolderPreviewTile(folder: bm)
                                        Text(bm.title)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.9))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Abrir carpeta") {
                                        currentFolderID = bm.id
                                    }
                                    if !bm.allLeafBookmarks.isEmpty {
                                        Button("Abrir todos en pestañas (\(bm.totalLeafCount))") {
                                            browser.openAllBookmarks(in: bm)
                                        }
                                    }
                                    Divider()
                                    Button("Eliminar carpeta", role: .destructive) {
                                        if currentFolderID == bm.id {
                                            currentFolderID = nil
                                        }
                                        browser.removeBookmark(bm.id)
                                    }
                                }
                            } else {
                                Button {
                                    browser.navigateActiveTab(to: bm.urlString)
                                } label: {
                                    VStack(spacing: 8) {
                                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                                            .fill(
                                                LinearGradient(
                                                    colors: [bm.tintColor.opacity(0.92), bm.tintColor.opacity(0.72)],
                                                    startPoint: .top,
                                                    endPoint: .bottom
                                                )
                                            )
                                            .frame(width: 64, height: 64)
                                            .overlay(
                                                Text(bm.monogram)
                                                    .font(.system(size: 25, weight: .bold, design: .rounded))
                                                    .foregroundStyle(.white)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                                            )
                                            .shadow(color: Color.black.opacity(0.28), radius: 6, y: 3)

                                        Text(bm.title)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textPrimary.opacity(0.9))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Abrir en nueva pestaña") {
                                        browser.createTab(initialURL: bm.urlString, select: true)
                                    }
                                    Divider()
                                    Button("Eliminar de Favoritos", role: .destructive) {
                                        browser.removeBookmark(bm.id)
                                    }
                                }
                            }
                        }

                        Button(action: onAddFavorite) {
                            VStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(OrganizaTheme.elevatedBg.opacity(0.7))
                                    .frame(width: 64, height: 64)
                                    .overlay(
                                        Image(systemName: "plus")
                                            .font(.system(size: 22, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                                            .strokeBorder(OrganizaTheme.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                    )

                                Text("Añadir")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Recientes Section
                if !browser.history.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Visitados recientemente")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Spacer()
                            Button("Borrar") {
                                browser.clearHistory()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        }

                        VStack(spacing: 1) {
                            ForEach(browser.history.prefix(6)) { item in
                                Button {
                                    browser.navigateActiveTab(to: item.urlString)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 13))
                                            .foregroundStyle(OrganizaTheme.primaryBlue)
                                            .frame(width: 24)
                                        Text(item.title)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(item.host)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background(OrganizaTheme.surfaceBg.opacity(0.65))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(OrganizaTheme.border, lineWidth: 1)
                        )
                    }
                }
            }
            .frame(maxWidth: 780)
            .padding(.horizontal, 40)
            .padding(.vertical, 44)
            .frame(maxWidth: .infinity)
        }
        .background(
            ZStack(alignment: .top) {
                OrganizaTheme.canvasBg
                RadialGradient(
                    colors: [
                        Color(red: 0.039, green: 0.518, blue: 1.000).opacity(0.11),
                        Color.clear
                    ],
                    center: .top,
                    startRadius: 20,
                    endRadius: 480
                )
            }
        )
    }
}

// MARK: - Find in Page Floating Bar (⌘F)

private struct SafariFindBarView: View {
    @ObservedObject var browser: SafariBrowserStore
    @FocusState private var findFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundStyle(OrganizaTheme.textSecondary)

            TextField("Buscar en la página", text: $browser.findQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .frame(width: 190)
                .focused($findFocused)
                .onSubmit {
                    browser.runFind(backwards: false)
                }
                .onChange(of: browser.findQuery) { _, _ in
                    browser.runFind(backwards: false)
                }
                .onExitCommand {
                    browser.toggleFindBar()
                }

            Button {
                browser.runFind(backwards: true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                browser.runFind(backwards: false)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button("Listo") {
                browser.toggleFindBar()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 12, y: 4)
        .onAppear {
            findFocused = true
        }
    }
}

// MARK: - Safari Tab Overview Grid

private struct SafariTabOverviewGrid: View {
    @ObservedObject var browser: SafariBrowserStore

    private let columns = [GridItem(.adaptive(minimum: 230, maximum: 280), spacing: 18)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("\(browser.tabs.count) \(browser.tabs.count == 1 ? "pestaña abierta" : "pestañas abiertas")")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Spacer()

                    Button {
                        browser.createTab(initialURL: "", select: true)
                        browser.triggerAddressBarFocus()
                    } label: {
                        Label("Nueva pestaña", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .controlSize(.small)

                    Button("Listo") {
                        withAnimation(.easeOut(duration: 0.14)) {
                            browser.showTabOverview = false
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(browser.tabs) { tab in
                        SafariTabOverviewCard(
                            tab: tab,
                            isSelected: tab.id == browser.activeTabID,
                            onSelect: { browser.selectTab(tab.id) },
                            onClose: { browser.closeTab(tab.id) }
                        )
                    }
                }
            }
            .padding(28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrganizaTheme.canvasBg.opacity(0.96))
        .zIndex(5)
    }
}

private struct SafariTabOverviewCard: View {
    @ObservedObject var tab: SafariTabState
    let isSelected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                if let icon = tab.favicon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                } else {
                    Image(systemName: tab.isStartPage ? "safari" : "globe")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.primaryBlue)
                }

                Text(tab.displayTabTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(isHovered ? 0.12 : 0.05)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(OrganizaTheme.elevatedBg)

            VStack(alignment: .leading, spacing: 6) {
                Text(tab.isStartPage ? "Favoritos y recientes" : (tab.displayDomain.isEmpty ? tab.urlString : tab.displayDomain))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .lineLimit(1)

                if !tab.urlString.isEmpty {
                    Text(tab.urlString)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.75))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(OrganizaTheme.surfaceBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isSelected ? OrganizaTheme.primaryBlue : (isHovered ? OrganizaTheme.borderStrong : OrganizaTheme.border),
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .shadow(color: Color.black.opacity(0.32), radius: 8, y: 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Downloads Popover & Toast

private struct SafariDownloadsPopover: View {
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

private struct SafariSettingsPopover: View {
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

            // Favoritos (Importar / Exportar)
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

private struct SafariSavePasswordBanner: View {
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

private struct SafariAutofillPopover: View {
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

private struct SafariPasswordsSheet: View {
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

private struct SafariDownloadToastView: View {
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

private struct SafariFolderPreviewTile: View {
    let folder: SafariBookmarkItem

    var body: some View {
        let previewItems = Array(folder.children.prefix(4))
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .fill(Color.white.opacity(0.08))
            .frame(width: 64, height: 64)
            .overlay(
                Group {
                    if previewItems.isEmpty {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(folder.tintColor)
                    } else {
                        LazyVGrid(columns: [GridItem(.fixed(20), spacing: 5), GridItem(.fixed(20), spacing: 5)], spacing: 5) {
                            ForEach(previewItems) { child in
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(child.tintColor.opacity(0.92))
                                    .frame(width: 20, height: 20)
                                    .overlay(
                                        Group {
                                            if child.isFolder {
                                                Image(systemName: "folder.fill")
                                                    .font(.system(size: 9))
                                                    .foregroundStyle(.white)
                                            } else {
                                                Text(child.monogram)
                                                    .font(.system(size: 9.5, weight: .bold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    )
                            }
                        }
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.24), radius: 6, y: 3)
    }
}

private struct AddFavoriteSheet: View {
    @Environment(\.dismiss) private var dismiss
    let folderOptions: [(id: UUID, pathTitle: String)]
    @State private var title = ""
    @State private var url = ""
    @State private var selectedFolderID: UUID? = nil
    let onSave: (String, String, UUID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Añadir favorito")
                .font(.system(size: 15, weight: .semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Nombre")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                TextField("Ej. Portal interno", text: $title)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Dirección web")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                TextField("https://ejemplo.com", text: $url)
                    .textFieldStyle(.roundedBorder)
            }

            if !folderOptions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Carpeta")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    Picker("", selection: $selectedFolderID) {
                        Text("Favoritos (raíz)").tag(UUID?.none)
                        ForEach(folderOptions, id: \.id) { opt in
                            Text(opt.pathTitle).tag(Optional(opt.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }

            HStack {
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Añadir") {
                    onSave(title, url, selectedFolderID)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 360)
    }
}

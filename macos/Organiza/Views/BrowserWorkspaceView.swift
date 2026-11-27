import SwiftUI
import AppKit

private enum SafariSidebarSection: String, CaseIterable, Identifiable {
    case bookmarks = "Favoritos"
    case readingList = "Lectura"
    case history = "Historial"

    var id: String { rawValue }
}

private enum ReaderThemeMode: String, CaseIterable, Identifiable {
    case dark = "Oscuro"
    case sepia = "Sepia"
    case light = "Claro"

    var id: String { rawValue }

    var background: Color {
        switch self {
        case .dark: return Color(red: 0.086, green: 0.106, blue: 0.153)
        case .sepia: return Color(red: 0.961, green: 0.933, blue: 0.867)
        case .light: return Color(red: 0.980, green: 0.984, blue: 0.992)
        }
    }

    var textPrimary: Color {
        switch self {
        case .dark: return Color(red: 0.929, green: 0.945, blue: 0.969)
        case .sepia: return Color(red: 0.251, green: 0.200, blue: 0.145)
        case .light: return Color(red: 0.094, green: 0.114, blue: 0.161)
        }
    }

    var textSecondary: Color {
        switch self {
        case .dark: return Color(red: 0.580, green: 0.639, blue: 0.722)
        case .sepia: return Color(red: 0.459, green: 0.392, blue: 0.314)
        case .light: return Color(red: 0.392, green: 0.455, blue: 0.545)
        }
    }
}

struct BrowserWorkspaceView: View {
    @ObservedObject var browserManager: BrowserManager

    @State private var sidebarSection: SafariSidebarSection = .bookmarks
    @State private var showingTabOverview = false
    @State private var showingFindBar = false
    @State private var findQuery = ""
    @State private var readerTheme: ReaderThemeMode = .dark
    @State private var readerFontSize: CGFloat = 17

    var body: some View {
        VStack(spacing: 0) {
            // 1. Safari Unified Top Toolbar
            if let activeTab = browserManager.activeTab {
                SafariToolbarView(
                    browserManager: browserManager,
                    activeTab: activeTab,
                    showingTabOverview: $showingTabOverview,
                    showingFindBar: $showingFindBar
                )
            }

            // 2. Safari Tab Bar (auto-hidden on single unpinned tab like macOS Safari)
            if !showingTabOverview && (browserManager.tabs.count > 1 || browserManager.tabs.contains(where: { $0.isPinned })) {
                SafariTabBarView(browserManager: browserManager)
            }

            // 3. Optional Favorites Bar (Bookmarks Strip)
            if browserManager.showBookmarksBar && !showingTabOverview {
                SafariBookmarksBarView(browserManager: browserManager)
            }

            // 4. Optional Find-in-Page Bar
            if showingFindBar, let activeTab = browserManager.activeTab, !showingTabOverview {
                SafariFindBarView(
                    activeTab: activeTab,
                    query: $findQuery,
                    onClose: {
                        showingFindBar = false
                        activeTab.clearFindSelection()
                    }
                )
            }

            // 5. Main Split: Optional Safari Sidebar + Viewport / Start Page / Reader / Tab Overview
            HStack(spacing: 0) {
                if browserManager.showSidebar && !showingTabOverview {
                    SafariSidebarView(
                        browserManager: browserManager,
                        section: $sidebarSection
                    )
                }

                ZStack {
                    // Keep all live WKWebViews mounted cleanly even during Tab Overview
                    ForEach(browserManager.tabs) { tab in
                        let isActive = browserManager.activeTab?.id == tab.id
                        SafariTabViewportContainer(
                            browserManager: browserManager,
                            tab: tab,
                            isActive: isActive,
                            showingTabOverview: showingTabOverview,
                            readerTheme: $readerTheme,
                            readerFontSize: $readerFontSize
                        )
                        .opacity(!showingTabOverview && isActive ? 1 : 0)
                        .allowsHitTesting(!showingTabOverview && isActive)
                        .zIndex(isActive ? 1 : 0)
                    }

                    if showingTabOverview {
                        SafariTabOverviewGrid(
                            browserManager: browserManager,
                            showingTabOverview: $showingTabOverview
                        )
                        .zIndex(10)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)
            }
        }
    }
}

// MARK: - Safari Unified Toolbar

private struct SafariToolbarView: View {
    @ObservedObject var browserManager: BrowserManager
    @ObservedObject var activeTab: BrowserTabController
    @Binding var showingTabOverview: Bool
    @Binding var showingFindBar: Bool

    @State private var addressText: String = ""
    @State private var showingPrivacyPopover = false
    @State private var showingDownloadsPopover = false
    @FocusState private var isAddressFocused: Bool

    private var omniboxDisplayText: String {
        if isAddressFocused {
            return addressText
        }
        if activeTab.isStartPage {
            return ""
        }
        return URL(string: activeTab.urlString)?.host?.replacingOccurrences(of: "www.", with: "") ?? activeTab.urlString
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                // Left Controls: Sidebar + Back + Forward + Privacy Shield
                HStack(spacing: 4) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            browserManager.toggleSidebar()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 13))
                            .foregroundStyle(browserManager.showSidebar ? OrganizaTheme.primaryBlue : OrganizaTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(browserManager.showSidebar ? OrganizaTheme.primaryBlue.opacity(0.16) : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(browserManager.showSidebar ? "Ocultar barra lateral" : "Mostrar barra lateral (Favoritos, Lectura e Historial)")

                    Button {
                        activeTab.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(activeTab.canGoBack || activeTab.readerActive ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary.opacity(0.35))
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!activeTab.canGoBack && !activeTab.readerActive)
                    .help("Atrás")

                    Button {
                        activeTab.goForward()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(activeTab.canGoForward ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary.opacity(0.35))
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!activeTab.canGoForward)
                    .help("Adelante")

                    Button {
                        showingPrivacyPopover.toggle()
                    } label: {
                        Image(systemName: browserManager.contentBlockerEnabled ? "shield.fill" : "shield.slash")
                            .font(.system(size: 12.5))
                            .foregroundStyle(browserManager.contentBlockerEnabled ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Informe de privacidad y bloqueador de rastreadores")
                    .popover(isPresented: $showingPrivacyPopover, arrowEdge: .bottom) {
                        SafariPrivacyPopover(browserManager: browserManager)
                    }
                }

                Spacer(minLength: 10)

                // Center Safari Smart Search / Address Field
                HStack(spacing: 8) {
                    if !activeTab.isStartPage {
                        Button {
                            activeTab.toggleReaderMode()
                        } label: {
                            Image(systemName: "doc.plaintext")
                                .font(.system(size: 11.5))
                                .foregroundStyle(activeTab.readerActive ? OrganizaTheme.primaryBlue : OrganizaTheme.textSecondary)
                                .frame(width: 22, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(activeTab.readerActive ? "Salir del Lector" : "Mostrar Lector de Safari")
                    } else {
                        Image(systemName: activeTab.isPrivate ? "hand.raised.fill" : "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(activeTab.isPrivate ? Color.purple : OrganizaTheme.textSecondary)
                    }

                    if !activeTab.isStartPage && !isAddressFocused {
                        Image(systemName: activeTab.urlString.hasPrefix("https://") ? "lock.fill" : "globe")
                            .font(.system(size: 10))
                            .foregroundStyle(activeTab.urlString.hasPrefix("https://") ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)
                    }

                    TextField(
                        activeTab.isPrivate ? "Búsqueda privada o sitio web..." : "Buscar o ingresar sitio web",
                        text: $addressText
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .multilineTextAlignment(isAddressFocused || activeTab.isStartPage ? .leading : .center)
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .focused($isAddressFocused)
                    .onSubmit {
                        let submitted = addressText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !submitted.isEmpty {
                            browserManager.navigateActiveTab(input: submitted)
                        }
                        isAddressFocused = false
                    }

                    if abs(activeTab.zoomLevel - 1.0) > 0.01 {
                        Button {
                            activeTab.resetZoom()
                        } label: {
                            Text("\(Int((activeTab.zoomLevel * 100).rounded()))%")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(OrganizaTheme.primaryBlue)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(RoundedRectangle(cornerRadius: 4).fill(OrganizaTheme.elevatedBg))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Restablecer zoom a 100%")
                    }

                    if !activeTab.isStartPage {
                        Button {
                            activeTab.reloadOrStop()
                        } label: {
                            Image(systemName: activeTab.isLoading ? "xmark" : "arrow.clockwise")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .frame(width: 22, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(activeTab.isLoading ? "Detener carga" : "Recargar página")
                    }
                }
                .padding(.horizontal, 11)
                .frame(maxWidth: 520, minHeight: 30, maxHeight: 30)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(activeTab.isPrivate ? Color(red: 0.16, green: 0.12, blue: 0.25) : OrganizaTheme.canvasBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(
                            isAddressFocused
                                ? OrganizaTheme.primaryBlue
                                : (activeTab.isPrivate ? Color.purple.opacity(0.6) : OrganizaTheme.borderStrong.opacity(0.7)),
                            lineWidth: 1
                        )
                )
                .overlay(alignment: .bottom) {
                    if activeTab.isLoading && activeTab.estimatedProgress > 0 && activeTab.estimatedProgress < 1 {
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 1)
                                .fill(OrganizaTheme.primaryBlue)
                                .frame(width: max(12, geo.size.width * activeTab.estimatedProgress), height: 2)
                                .animation(.easeOut(duration: 0.15), value: activeTab.estimatedProgress)
                        }
                        .frame(height: 2)
                        .padding(.horizontal, 6)
                    }
                }

                Spacer(minLength: 10)

                // Right Safari Controls: Downloads + Share/Actions + Bookmark + New Tab + Tab Overview
                HStack(spacing: 4) {
                    // Downloads Popover
                    if !browserManager.downloads.isEmpty {
                        Button {
                            showingDownloadsPopover.toggle()
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 13))
                                    .foregroundStyle(browserManager.activeDownloadsCount > 0 ? OrganizaTheme.primaryBlue : Color(red: 0.204, green: 0.827, blue: 0.600))
                                    .frame(width: 28, height: 28)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Descargas")
                        .popover(isPresented: $showingDownloadsPopover, arrowEdge: .bottom) {
                            SafariDownloadsPopover(browserManager: browserManager)
                        }
                    }

                    // Bookmark / Reading List quick toggle
                    if !activeTab.isStartPage {
                        let isBookmarked = browserManager.isBookmarked(url: activeTab.urlString)
                        Button {
                            browserManager.toggleBookmarkForActiveTab()
                        } label: {
                            Image(systemName: isBookmarked ? "star.fill" : "star")
                                .font(.system(size: 12.5))
                                .foregroundStyle(isBookmarked ? Color(red: 0.984, green: 0.749, blue: 0.141) : OrganizaTheme.textSecondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isBookmarked ? "Quitar de Favoritos" : "Agregar a Favoritos")
                    }

                    // Share & Safari Actions Menu
                    Menu {
                        if !activeTab.isStartPage {
                            Button("Agregar a Lista de lectura") {
                                browserManager.addActiveToReadingList()
                            }
                            Button("Copiar enlace") {
                                browserManager.copyURLToPasteboard(activeTab.urlString)
                            }
                            Divider()
                            Button("Buscar en la página...") {
                                showingFindBar = true
                            }
                            Button(activeTab.readerActive ? "Salir del Lector" : "Activar Lector") {
                                activeTab.toggleReaderMode()
                            }
                            Button(activeTab.isMuted ? "Activar sonido" : "Silenciar pestaña") {
                                activeTab.toggleMute()
                            }
                            Divider()
                            Button("Acercar zoom (+)") {
                                activeTab.zoomIn()
                            }
                            Button("Alejar zoom (-)") {
                                activeTab.zoomOut()
                            }
                            Button("Tamaño real (100%)") {
                                activeTab.resetZoom()
                            }
                            Divider()
                            Button("Guardar como PDF en Descargas") {
                                browserManager.exportActiveTabAsPDF()
                                showingDownloadsPopover = true
                            }
                            Button("Imprimir página...") {
                                activeTab.printPage()
                            }
                            Button("Abrir en Google Chrome") {
                                browserManager.openInChromeOrSystemBrowser(activeTab.urlString)
                            }
                            Divider()
                        }

                        Button("Nueva pestaña privada") {
                            browserManager.openNewTab(isPrivate: true, switchTo: true)
                            showingTabOverview = false
                        }
                        if !browserManager.closedTabStack.isEmpty {
                            Button("Reabrir última pestaña cerrada") {
                                browserManager.reopenLastClosedTab()
                                showingTabOverview = false
                            }
                        }
                        Button(browserManager.showBookmarksBar ? "Ocultar barra de favoritos" : "Mostrar barra de favoritos") {
                            browserManager.toggleBookmarksBar()
                        }
                        Button("Ir a Página de inicio") {
                            activeTab.showStartPage()
                        }
                        if !activeTab.isStartPage {
                            Button("Usar página actual como inicio") {
                                browserManager.setActiveAsHomePage()
                            }
                        }
                        Divider()
                        Button("Limpiar historial") {
                            browserManager.clearHistory()
                        }
                        Button("Limpiar cookies y caché", role: .destructive) {
                            browserManager.clearBrowserSession()
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 28, height: 28)
                    .help("Compartir, PDF, Imprimir, Zoom, Privacidad y Opciones")

                    // New Tab
                    Button {
                        browserManager.openNewTab(switchTo: true)
                        showingTabOverview = false
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Nueva pestaña")

                    // Tab Overview Grid
                    Button {
                        if !showingTabOverview {
                            browserManager.refreshAllSnapshots()
                        }
                        withAnimation(.easeInOut(duration: 0.16)) {
                            showingTabOverview.toggle()
                        }
                    } label: {
                        Image(systemName: "square.on.square")
                            .font(.system(size: 12.5))
                            .foregroundStyle(showingTabOverview ? OrganizaTheme.primaryBlue : OrganizaTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(showingTabOverview ? OrganizaTheme.primaryBlue.opacity(0.16) : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Mostrar todas las pestañas")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
        .onAppear {
            syncAddressField(focused: isAddressFocused)
        }
        .onChange(of: isAddressFocused) { _, focused in
            syncAddressField(focused: focused)
        }
        .onChange(of: activeTab.id) { _, _ in
            syncAddressField(focused: isAddressFocused)
        }
        .onChange(of: activeTab.urlString) { _, _ in
            if !isAddressFocused {
                syncAddressField(focused: false)
            }
        }
    }

    private func syncAddressField(focused: Bool) {
        if focused {
            addressText = activeTab.isStartPage ? "" : activeTab.urlString
        } else {
            addressText = omniboxDisplayText
        }
    }
}

// MARK: - Safari Tab Bar (Full-Width Equal Tabs + Left-Edge Close + Pinned Tabs)

private struct SafariTabBarView: View {
    @ObservedObject var browserManager: BrowserManager

    var body: some View {
        HStack(spacing: 4) {
            ForEach(browserManager.tabs) { tab in
                SafariTabItemView(
                    tab: tab,
                    isActive: browserManager.activeTab?.id == tab.id,
                    canClose: browserManager.tabs.count > 1 || !tab.isPinned,
                    onSelect: { browserManager.selectTab(tab.id) },
                    onClose: { browserManager.closeTab(tab.id) },
                    onTogglePin: { browserManager.togglePinTab(tab.id) },
                    onDuplicate: { browserManager.openNewTab(urlString: tab.urlString, isPrivate: tab.isPrivate, switchTo: true) },
                    onCloseOthers: { browserManager.closeOtherTabs(keeping: tab.id) }
                )
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(height: 32)
        .background(OrganizaTheme.canvasBg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrganizaTheme.border).frame(height: 1)
        }
    }
}

private struct SafariTabItemView: View {
    @ObservedObject var tab: BrowserTabController
    let isActive: Bool
    let canClose: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    let onTogglePin: () -> Void
    let onDuplicate: () -> Void
    let onCloseOthers: () -> Void

    @State private var isHovering = false

    var body: some View {
        ZStack {
            HStack(spacing: 6) {
                if tab.isPinned {
                    Image(systemName: tab.isPrivate ? "hand.raised.fill" : "pin.fill")
                        .font(.system(size: 9.5))
                        .foregroundStyle(tab.isPrivate ? Color.purple : Color(red: 0.984, green: 0.749, blue: 0.141))
                    Text(tab.title)
                        .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(isActive ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                        .lineLimit(1)
                } else {
                    if canClose && isHovering {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .frame(width: 16, height: 16)
                                .background(RoundedRectangle(cornerRadius: 4).fill(OrganizaTheme.elevatedBg))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Cerrar pestaña")
                    } else if tab.isLoading {
                        ProgressView()
                            .controlSize(.mini)
                            .frame(width: 14, height: 14)
                    } else if tab.isPrivate {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.purple)
                            .frame(width: 14, height: 14)
                    } else {
                        Image(systemName: tab.isStartPage ? "safari" : "globe")
                            .font(.system(size: 10.5))
                            .foregroundStyle(isActive ? Color(red: 0.376, green: 0.647, blue: 0.980) : OrganizaTheme.textSecondary)
                            .frame(width: 14, height: 14)
                    }

                    Spacer(minLength: 2)

                    Text(tab.title.isEmpty ? "Página de inicio" : tab.title)
                        .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(isActive ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if tab.isMuted {
                        Button {
                            tab.toggleMute()
                        } label: {
                            Image(systemName: "speaker.slash.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .frame(width: 16, height: 16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Activar sonido de pestaña")
                    } else {
                        Color.clear.frame(width: 14, height: 1)
                    }
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: 24)
        }
        .frame(minWidth: tab.isPinned ? 84 : 110, maxWidth: tab.isPinned ? 120 : 220, maxHeight: 24)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(
                    isActive
                        ? (tab.isPrivate ? Color(red: 0.19, green: 0.14, blue: 0.29) : OrganizaTheme.surfaceBg)
                        : (isHovering ? OrganizaTheme.elevatedBg.opacity(0.45) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(
                    isActive
                        ? (tab.isPrivate ? Color.purple.opacity(0.55) : OrganizaTheme.borderStrong.opacity(0.8))
                        : Color.clear,
                    lineWidth: 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { hovering in
            isHovering = hovering
        }
        .help(tab.title)
        .contextMenu {
            Button(tab.isPinned ? "Desfijar pestaña" : "Fijar pestaña") {
                onTogglePin()
            }
            Button(tab.isMuted ? "Activar sonido de pestaña" : "Silenciar pestaña") {
                tab.toggleMute()
            }
            Button("Recargar pestaña") {
                tab.reloadOrStop()
            }
            Button("Duplicar pestaña") {
                onDuplicate()
            }
            if canClose && !tab.isPinned {
                Divider()
                Button("Cerrar pestaña") {
                    onClose()
                }
                Button("Cerrar otras pestañas") {
                    onCloseOthers()
                }
            }
        }
    }
}

// MARK: - Safari Favorites Bar

private struct SafariBookmarksBarView: View {
    @ObservedObject var browserManager: BrowserManager

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(browserManager.bookmarks) { bookmark in
                    Button {
                        browserManager.navigateActiveTab(input: bookmark.url)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141).opacity(0.85))
                            Text(bookmark.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(OrganizaTheme.elevatedBg.opacity(0.55))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .help(bookmark.url)
                    .contextMenu {
                        Button("Abrir en nueva pestaña") {
                            browserManager.openNewTab(urlString: bookmark.url, switchTo: true)
                        }
                        Divider()
                        Button("Eliminar favorito", role: .destructive) {
                            browserManager.removeBookmark(bookmark.id)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(height: 28)
        .background(OrganizaTheme.surfaceBg.opacity(0.75))
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrganizaTheme.border).frame(height: 1)
        }
    }
}

// MARK: - Safari Left Sidebar (Favoritos / Lista de Lectura / Historial)

private struct SafariSidebarView: View {
    @ObservedObject var browserManager: BrowserManager
    @Binding var section: SafariSidebarSection
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $section) {
                ForEach(SafariSidebarSection.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(10)

            TextField("Buscar en \(section.rawValue.lowercased())...", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5))
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            ScrollView {
                LazyVStack(spacing: 4) {
                    switch section {
                    case .bookmarks:
                        let items = browserManager.bookmarks.filter {
                            searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) || $0.url.localizedCaseInsensitiveContains(searchText)
                        }
                        if items.isEmpty {
                            Text("Sin favoritos")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .padding(.top, 24)
                        } else {
                            ForEach(items) { bm in
                                Button {
                                    browserManager.navigateActiveTab(input: bm.url)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(bm.title)
                                                .font(.system(size: 11.5, weight: .medium))
                                                .foregroundStyle(OrganizaTheme.textPrimary)
                                                .lineLimit(1)
                                            Text(bm.url)
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(7)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.canvasBg))
                                    .contentShape(RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Abrir en nueva pestaña") {
                                        browserManager.openNewTab(urlString: bm.url, switchTo: true)
                                    }
                                    Button("Eliminar", role: .destructive) {
                                        browserManager.removeBookmark(bm.id)
                                    }
                                }
                            }
                        }

                    case .readingList:
                        let items = browserManager.readingList.filter {
                            searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) || $0.domain.localizedCaseInsensitiveContains(searchText)
                        }
                        if items.isEmpty {
                            VStack(spacing: 6) {
                                Text("Lista de lectura vacía")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                Text("Guarda páginas desde el botón Compartir para leerlas después.")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.8))
                                    .multilineTextAlignment(.center)
                            }
                            .padding(18)
                        } else {
                            ForEach(items) { item in
                                Button {
                                    browserManager.navigateActiveTab(input: item.url)
                                } label: {
                                    HStack(alignment: .top, spacing: 8) {
                                        Circle()
                                            .fill(item.isRead ? Color.clear : OrganizaTheme.primaryBlue)
                                            .frame(width: 7, height: 7)
                                            .padding(.top, 5)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 11.5, weight: item.isRead ? .regular : .semibold))
                                                .foregroundStyle(OrganizaTheme.textPrimary)
                                                .lineLimit(2)
                                            Text(item.domain)
                                                .font(.system(size: 10))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                        }
                                        Spacer()
                                    }
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.canvasBg))
                                    .contentShape(RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(item.isRead ? "Marcar como no leído" : "Marcar como leído") {
                                        browserManager.toggleReadingItemRead(item.id)
                                    }
                                    Button("Abrir en nueva pestaña") {
                                        browserManager.openNewTab(urlString: item.url, switchTo: true)
                                    }
                                    Divider()
                                    Button("Eliminar", role: .destructive) {
                                        browserManager.removeReadingItem(item.id)
                                    }
                                }
                            }
                        }

                    case .history:
                        let items = browserManager.history.filter {
                            searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) || $0.url.localizedCaseInsensitiveContains(searchText)
                        }
                        if items.isEmpty {
                            Text("Sin historial reciente")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .padding(.top, 24)
                        } else {
                            ForEach(items) { entry in
                                Button {
                                    browserManager.navigateActiveTab(input: entry.url)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.title)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                            .lineLimit(1)
                                        Text(entry.url)
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(7)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.canvasBg))
                                    .contentShape(RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Abrir en nueva pestaña") {
                                        browserManager.openNewTab(urlString: entry.url, switchTo: true)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(8)
            }

            if section == .history && !browserManager.history.isEmpty {
                Rectangle().fill(OrganizaTheme.border).frame(height: 1)
                HStack {
                    Spacer()
                    Button("Borrar historial") {
                        browserManager.clearHistory()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(8)
            }
        }
        .frame(width: 245)
        .background(OrganizaTheme.surfaceBg)
        .overlay(alignment: .trailing) {
            Rectangle().fill(OrganizaTheme.border).frame(width: 1)
        }
    }
}

// MARK: - Safari Tab Viewport Container (Start Page / Live WebView / Reader Mode)

private struct SafariTabViewportContainer: View {
    @ObservedObject var browserManager: BrowserManager
    @ObservedObject var tab: BrowserTabController
    let isActive: Bool
    let showingTabOverview: Bool
    @Binding var readerTheme: ReaderThemeMode
    @Binding var readerFontSize: CGFloat

    var body: some View {
        let shouldShowWebView = !showingTabOverview && isActive && !tab.isStartPage && !tab.readerActive
        ZStack {
            IsolatedWKWebViewRepresentable(webView: tab.webView, isVisible: shouldShowWebView)
                .opacity(tab.isStartPage || tab.readerActive ? 0 : 1)
                .allowsHitTesting(!tab.isStartPage && !tab.readerActive)
                .onAppear {
                    if isActive && !tab.isStartPage {
                        tab.ensureLoaded()
                    }
                }
                .onChange(of: isActive) { _, active in
                    if active && !tab.isStartPage {
                        tab.ensureLoaded()
                    }
                }

            if tab.isStartPage {
                SafariStartPageView(browserManager: browserManager, tab: tab)
            } else if let errorMsg = tab.loadErrorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 28))
                        .foregroundStyle(OrganizaTheme.textSecondary)

                    Text("No se pudo cargar esta página")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Text(errorMsg)
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)

                    HStack(spacing: 10) {
                        Button("Reintentar") {
                            tab.reloadOrStop()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OrganizaTheme.primaryBlue)

                        if let url = URL(string: tab.urlString),
                           let scheme = url.scheme?.lowercased(),
                           scheme == "http" || scheme == "https" {
                            Button("Abrir en Chrome / Sistema") {
                                browserManager.openInChromeOrSystemBrowser(url.absoluteString)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg.opacity(0.96))
            }

            if tab.readerActive, let article = tab.readerArticle {
                SafariReaderOverlay(
                    article: article,
                    theme: $readerTheme,
                    fontSize: $readerFontSize,
                    onClose: { tab.readerActive = false }
                )
            }
        }
        .sheet(
            isPresented: Binding(
                get: { isActive && tab.popupWebView != nil },
                set: { presented in
                    if !presented {
                        tab.popupWebView = nil
                    }
                }
            )
        ) {
            if let popup = tab.popupWebView {
                WebPopupSheetView(
                    popupWebView: popup,
                    title: tab.title.isEmpty ? "Ventana emergente" : tab.title,
                    onOpenInBrowser: { url in
                        browserManager.openNewTab(urlString: url.absoluteString, isPrivate: tab.isPrivate, switchTo: true)
                    },
                    onClose: {
                        tab.popupWebView = nil
                    }
                )
            }
        }
    }
}

// MARK: - Safari Start Page

private struct SafariStartPageView: View {
    @ObservedObject var browserManager: BrowserManager
    @ObservedObject var tab: BrowserTabController
    @State private var searchQuery = ""

    private let columns = [
        GridItem(.adaptive(minimum: 110, maximum: 135), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Header & Search Box
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: tab.isPrivate ? "hand.raised.fill" : "safari.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(tab.isPrivate ? Color.purple : OrganizaTheme.primaryBlue)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(tab.isPrivate ? "Navegación privada" : "Página de inicio")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Text(tab.isPrivate
                                 ? "Las cookies y el historial de esta pestaña no se guardarán al cerrarla."
                                 : "Tus favoritos, lista de lectura y privacidad en un solo lugar.")
                                .font(.system(size: 12))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13))
                            .foregroundStyle(OrganizaTheme.textSecondary)

                        TextField("Buscar en Google o escribir dirección web...", text: $searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13.5))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .onSubmit {
                                let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                tab.load(urlString: trimmed)
                                searchQuery = ""
                            }

                        Button("Ir") {
                            let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            tab.load(urlString: trimmed)
                            searchQuery = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OrganizaTheme.primaryBlue)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(OrganizaTheme.surfaceBg))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(OrganizaTheme.borderStrong.opacity(0.7), lineWidth: 1))
                }

                // Favoritos Grid
                VStack(alignment: .leading, spacing: 12) {
                    Text("Favoritos")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(browserManager.bookmarks) { bm in
                            Button {
                                tab.load(urlString: bm.url)
                            } label: {
                                VStack(spacing: 8) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 14)
                                            .fill(OrganizaTheme.surfaceBg)
                                            .frame(width: 60, height: 60)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14)
                                                    .stroke(OrganizaTheme.borderStrong.opacity(0.6), lineWidth: 1)
                                            )
                                        Text(String(bm.title.prefix(1)).uppercased())
                                            .font(.system(size: 22, weight: .bold))
                                            .foregroundStyle(Color(red: 0.376, green: 0.647, blue: 0.980))
                                    }
                                    Text(bm.title)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .contentShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Abrir en nueva pestaña") {
                                    browserManager.openNewTab(urlString: bm.url, isPrivate: tab.isPrivate, switchTo: true)
                                }
                                Divider()
                                Button("Eliminar favorito", role: .destructive) {
                                    browserManager.removeBookmark(bm.id)
                                }
                            }
                        }
                    }
                }

                // Informe de privacidad card
                VStack(alignment: .leading, spacing: 10) {
                    Text("Informe de privacidad")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    HStack(spacing: 14) {
                        Image(systemName: browserManager.contentBlockerEnabled ? "checkmark.shield.fill" : "shield.slash")
                            .font(.system(size: 26))
                            .foregroundStyle(browserManager.contentBlockerEnabled ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(browserManager.contentBlockerEnabled
                                 ? "\(browserManager.trackersBlockedCount) rastreadores y scripts publicitarios bloqueados"
                                 : "Bloqueador de rastreadores desactivado")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                            Text("La protección de contenido WebKit evita que redes publicitarias sigan tu actividad entre sitios.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 12).fill(OrganizaTheme.surfaceBg))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(OrganizaTheme.border, lineWidth: 1))
                }

                // Lista de lectura preview if present
                if !browserManager.readingList.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Lista de lectura")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        VStack(spacing: 8) {
                            ForEach(browserManager.readingList.prefix(4)) { item in
                                Button {
                                    tab.load(urlString: item.url)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundStyle(OrganizaTheme.textPrimary)
                                                .lineLimit(1)
                                            Text(item.domain)
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                    }
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(OrganizaTheme.surfaceBg))
                                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(OrganizaTheme.border, lineWidth: 1))
                                    .contentShape(RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .frame(maxWidth: .infinity)
        }
        .background(
            tab.isPrivate
                ? Color(red: 0.065, green: 0.045, blue: 0.115)
                : OrganizaTheme.canvasBg
        )
    }
}

// MARK: - Safari Reader Mode Overlay

private struct SafariReaderOverlay: View {
    let article: ReaderArticle
    @Binding var theme: ReaderThemeMode
    @Binding var fontSize: CGFloat
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Lector de Safari · \(article.source)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(theme.textSecondary)

                Spacer()

                HStack(spacing: 6) {
                    ForEach(ReaderThemeMode.allCases) { mode in
                        Button {
                            theme = mode
                        } label: {
                            Circle()
                                .fill(mode.background)
                                .frame(width: 18, height: 18)
                                .overlay(
                                    Circle().stroke(theme == mode ? OrganizaTheme.primaryBlue : OrganizaTheme.borderStrong, lineWidth: theme == mode ? 2 : 1)
                                )
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Tema \(mode.rawValue)")
                    }
                }

                Divider().frame(height: 16)

                Button {
                    fontSize = max(13, fontSize - 1)
                } label: {
                    Text("A-")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    fontSize = min(24, fontSize + 1)
                } label: {
                    Text("A+")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().frame(height: 16)

                Button("Cerrar lector", action: onClose)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(theme.background.opacity(0.95))
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme.textSecondary.opacity(0.2)).frame(height: 1)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(article.title)
                        .font(.system(size: fontSize + 9, weight: .bold, design: .serif))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.bottom, 6)

                    ForEach(article.blocks) { block in
                        if block.tag == "h1" || block.tag == "h2" || block.tag == "h3" {
                            Text(block.text)
                                .font(.system(size: fontSize + 3, weight: .semibold, design: .serif))
                                .foregroundStyle(theme.textPrimary)
                                .padding(.top, 8)
                        } else if block.tag == "blockquote" {
                            Text(block.text)
                                .font(.system(size: fontSize, design: .serif))
                                .italic()
                                .foregroundStyle(theme.textSecondary)
                                .padding(.leading, 14)
                                .overlay(alignment: .leading) {
                                    Rectangle().fill(OrganizaTheme.primaryBlue).frame(width: 3)
                                }
                        } else {
                            Text(block.text)
                                .font(.system(size: fontSize, design: .serif))
                                .lineSpacing(6)
                                .foregroundStyle(theme.textPrimary)
                        }
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, 36)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity)
            }
        }
        .background(theme.background)
    }
}

// MARK: - Safari Tab Overview Grid (Vista de todas las pestañas)

private struct SafariTabOverviewGrid: View {
    @ObservedObject var browserManager: BrowserManager
    @Binding var showingTabOverview: Bool

    private let columns = [
        GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 16)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Pestañas abiertas (\(browserManager.tabs.count))")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Spacer()
                    Button("+ Nueva pestaña") {
                        browserManager.openNewTab(switchTo: true)
                        showingTabOverview = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .controlSize(.small)
                }

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(browserManager.tabs) { tab in
                        SafariOverviewCard(
                            tab: tab,
                            isActive: browserManager.activeTab?.id == tab.id,
                            onSelect: {
                                browserManager.selectTab(tab.id)
                                showingTabOverview = false
                            },
                            onClose: {
                                browserManager.closeTab(tab.id)
                            }
                        )
                    }
                }
            }
            .padding(24)
        }
        .background(OrganizaTheme.canvasBg)
    }
}

private struct SafariOverviewCard: View {
    @ObservedObject var tab: BrowserTabController
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: tab.isPrivate ? "hand.raised.fill" : (tab.isStartPage ? "safari" : "globe"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(tab.isPrivate ? Color.purple : OrganizaTheme.primaryBlue)
                Text(tab.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(OrganizaTheme.elevatedBg))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(OrganizaTheme.surfaceBg)

            ZStack {
                if let img = tab.snapshot, !tab.isStartPage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 138)
                        .clipped()
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: tab.isPrivate ? "hand.raised.fill" : "safari")
                            .font(.system(size: 28))
                            .foregroundStyle(tab.isPrivate ? Color.purple : OrganizaTheme.primaryBlue.opacity(0.8))
                        Text(tab.isStartPage ? "Página de inicio" : (URL(string: tab.urlString)?.host ?? tab.urlString))
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 138)
                    .background(OrganizaTheme.canvasBg)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isActive ? OrganizaTheme.primaryBlue : OrganizaTheme.borderStrong, lineWidth: isActive ? 2 : 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
    }
}

// MARK: - Find in Page & Popovers

private struct SafariFindBarView: View {
    @ObservedObject var activeTab: BrowserTabController
    @Binding var query: String
    let onClose: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(OrganizaTheme.textSecondary)

            TextField("Buscar texto en esta página...", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .focused($focused)
                .onSubmit {
                    activeTab.findInPage(query, backwards: false)
                }
                .onChange(of: query) { _, newVal in
                    activeTab.findInPage(newVal, backwards: false)
                }

            if let match = activeTab.findMatchFound, !query.isEmpty {
                Text(match ? "Coincidencia" : "Sin resultados")
                    .font(.system(size: 10.5))
                    .foregroundStyle(match ? Color(red: 0.204, green: 0.827, blue: 0.600) : Color(red: 0.973, green: 0.443, blue: 0.443))
            }

            Button {
                activeTab.findInPage(query, backwards: true)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 22)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                activeTab.findInPage(query, backwards: false)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 22)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button("Listo", action: onClose)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(OrganizaTheme.surfaceBg)
        .overlay(alignment: .bottom) {
            Rectangle().fill(OrganizaTheme.border).frame(height: 1)
        }
        .onAppear {
            focused = true
        }
    }
}

private struct SafariPrivacyPopover: View {
    @ObservedObject var browserManager: BrowserManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: browserManager.contentBlockerEnabled ? "checkmark.shield.fill" : "shield.slash")
                    .font(.system(size: 22))
                    .foregroundStyle(browserManager.contentBlockerEnabled ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Protección de privacidad")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("\(browserManager.trackersBlockedCount) rastreadores bloqueados")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
            }

            Toggle("Bloquear rastreadores y anuncios", isOn: Binding(
                get: { browserManager.contentBlockerEnabled },
                set: { _ in browserManager.toggleContentBlocker() }
            ))
            .font(.system(size: 12))
        }
        .padding(14)
        .frame(width: 300)
        .background(OrganizaTheme.surfaceBg)
    }
}

private struct SafariDownloadsPopover: View {
    @ObservedObject var browserManager: BrowserManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Descargas")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                if !browserManager.downloads.isEmpty {
                    Button("Limpiar") {
                        browserManager.clearDownloadsList()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }

            if browserManager.downloads.isEmpty {
                VStack(spacing: 4) {
                    Text("No hay descargas recientes")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    Text("Los archivos y PDFs se guardan en Descargas.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.8))
                }
                .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(browserManager.downloads) { item in
                            HStack(spacing: 8) {
                                if item.isCompleted {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                                } else if item.errorMessage != nil {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(Color.red)
                                } else {
                                    ProgressView()
                                        .controlSize(.small)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.filename)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(
                                        item.errorMessage
                                            ?? (item.isCompleted
                                                ? "Guardado en Descargas"
                                                : "Descargando \(Int((item.fractionCompleted * 100).rounded()))%...")
                                    )
                                    .font(.system(size: 10))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                }

                                Spacer()

                                if item.isCompleted {
                                    Button("Mostrar") {
                                        browserManager.revealDownloadInFinder(item)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.canvasBg))
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        }
        .padding(14)
        .frame(width: 340)
        .background(OrganizaTheme.surfaceBg)
    }
}

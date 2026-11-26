import SwiftUI
import AppKit

struct BrowserWorkspaceView: View {
    @ObservedObject var browserManager: BrowserManager

    var body: some View {
        VStack(spacing: 0) {
            // 1. Browser Tab Strip
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(browserManager.tabs) { tab in
                            BrowserTabPill(
                                tab: tab,
                                isActive: browserManager.activeTab?.id == tab.id,
                                canClose: browserManager.tabs.count > 1,
                                onSelect: { browserManager.selectTab(tab.id) },
                                onClose: { browserManager.closeTab(tab.id) },
                                onDuplicate: { browserManager.openNewTab(urlString: tab.urlString, switchTo: true) },
                                onCloseOthers: { browserManager.closeOtherTabs(keeping: tab.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }

                Button {
                    browserManager.openNewTab(switchTo: true)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 26, height: 24)
                        .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.elevatedBg.opacity(0.6)))
                }
                .buttonStyle(.plain)
                .help("Nueva pestaña")
                .padding(.trailing, 10)
            }
            .frame(height: 35)
            .background(OrganizaTheme.canvasBg)
            .overlay(alignment: .bottom) {
                Rectangle().fill(OrganizaTheme.border).frame(height: 1)
            }

            // 2. Navigation + Omnibox Toolbar
            if let activeTab = browserManager.activeTab {
                BrowserNavigationToolbar(
                    browserManager: browserManager,
                    activeTab: activeTab
                )
            }

            // 3. Bookmarks Strip
            if browserManager.showBookmarksBar {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(browserManager.bookmarks) { bookmark in
                                Button {
                                    browserManager.navigateActiveTab(input: bookmark.url)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color(red: 0.376, green: 0.647, blue: 0.980))
                                        Text(bookmark.title)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                            .lineLimit(1)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5)
                                            .fill(OrganizaTheme.elevatedBg.opacity(0.65))
                                    )
                                }
                                .buttonStyle(.plain)
                                .help(bookmark.url)
                                .contextMenu {
                                    Button("Abrir en nueva pestaña") {
                                        browserManager.openNewTab(urlString: bookmark.url, switchTo: true)
                                    }
                                    Divider()
                                    Button("Eliminar marcador", role: .destructive) {
                                        browserManager.removeBookmark(bookmark.id)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                    }

                    Button {
                        browserManager.toggleBookmarkForActiveTab()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("Marcador")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(OrganizaTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Agregar o quitar página actual de marcadores")
                    .padding(.trailing, 12)
                }
                .frame(height: 30)
                .background(OrganizaTheme.surfaceBg.opacity(0.85))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(OrganizaTheme.border).frame(height: 1)
                }
            }

            // 4. Web Content ZStack (all tabs stay alive in memory)
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    ForEach(browserManager.tabs) { tab in
                        IsolatedWKWebViewRepresentable(webView: tab.webView)
                            .opacity(browserManager.activeTab?.id == tab.id ? 1 : 0)
                            .allowsHitTesting(browserManager.activeTab?.id == tab.id)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let download = browserManager.latestDownload {
                    HStack(spacing: 8) {
                        if download.isCompleted {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                        } else if download.errorMessage != nil {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.red)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                        }

                        VStack(alignment: .leading, spacing: 1) {
                            Text(download.filename)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                            Text(
                                download.errorMessage
                                    ?? (download.isCompleted ? "Guardado en Descargas" : "Descargando...")
                            )
                            .font(.system(size: 10))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        }

                        if download.isCompleted {
                            Button("Mostrar") {
                                browserManager.revealDownloadInFinder(download)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }

                        Button {
                            browserManager.latestDownload = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(OrganizaTheme.surfaceBg)
                            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(OrganizaTheme.borderStrong, lineWidth: 1)
                    )
                    .padding(14)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg)
        }
    }
}

private struct BrowserTabPill: View {
    @ObservedObject var tab: BrowserTabController
    let isActive: Bool
    let canClose: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    let onDuplicate: () -> Void
    let onCloseOthers: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 6) {
            if tab.isLoading {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 12, height: 12)
            } else {
                Image(systemName: "globe")
                    .font(.system(size: 10.5))
                    .foregroundStyle(isActive ? Color(red: 0.376, green: 0.647, blue: 0.980) : OrganizaTheme.textSecondary)
                    .frame(width: 12, height: 12)
            }

            Text(tab.title.isEmpty ? "Nueva pestaña" : tab.title)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: 155, alignment: .leading)

            if canClose && (isActive || isHovering) {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(OrganizaTheme.elevatedBg.opacity(0.9)))
                }
                .buttonStyle(.plain)
                .help("Cerrar pestaña")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(isActive ? OrganizaTheme.surfaceBg : (isHovering ? OrganizaTheme.elevatedBg.opacity(0.5) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(isActive ? OrganizaTheme.borderStrong : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
        .onHover { hovering in
            isHovering = hovering
        }
        .contextMenu {
            Button("Recargar pestaña") {
                tab.reloadOrStop()
            }
            Button("Duplicar pestaña") {
                onDuplicate()
            }
            if canClose {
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

private struct BrowserNavigationToolbar: View {
    @ObservedObject var browserManager: BrowserManager
    @ObservedObject var activeTab: BrowserTabController

    @State private var addressText: String = ""
    @FocusState private var isAddressFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Button {
                        activeTab.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(activeTab.canGoBack ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary.opacity(0.45))
                            .frame(width: 28, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!activeTab.canGoBack)
                    .help("Atrás")

                    Button {
                        activeTab.goForward()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(activeTab.canGoForward ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary.opacity(0.45))
                            .frame(width: 28, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!activeTab.canGoForward)
                    .help("Adelante")

                    Button {
                        activeTab.reloadOrStop()
                    } label: {
                        Image(systemName: activeTab.isLoading ? "xmark" : "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .frame(width: 28, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(activeTab.isLoading ? "Detener carga" : "Recargar página")

                    Button {
                        activeTab.load(urlString: browserManager.homeURL)
                    } label: {
                        Image(systemName: "house")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .frame(width: 28, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Ir a página de inicio")
                }

                // Omnibox (URL or Google search)
                HStack(spacing: 8) {
                    Image(systemName: activeTab.urlString.hasPrefix("https://") ? "lock.fill" : "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(activeTab.urlString.hasPrefix("https://") ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)

                    TextField("Escribe una URL o busca en Google...", text: $addressText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .focused($isAddressFocused)
                        .onSubmit {
                            browserManager.navigateActiveTab(input: addressText)
                            isAddressFocused = false
                        }

                    let bookmarked = browserManager.isBookmarked(url: activeTab.urlString)
                    Button {
                        browserManager.toggleBookmarkForActiveTab()
                    } label: {
                        Image(systemName: bookmarked ? "star.fill" : "star")
                            .font(.system(size: 12))
                            .foregroundStyle(bookmarked ? Color(red: 0.984, green: 0.749, blue: 0.141) : OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help(bookmarked ? "Quitar de marcadores" : "Guardar en marcadores")
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(OrganizaTheme.canvasBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(isAddressFocused ? OrganizaTheme.primaryBlue : OrganizaTheme.border, lineWidth: 1)
                )

                Button {
                    browserManager.toggleBookmarksBar()
                } label: {
                    Image(systemName: browserManager.showBookmarksBar ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 12))
                        .foregroundStyle(browserManager.showBookmarksBar ? OrganizaTheme.primaryBlue : OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.elevatedBg.opacity(0.6)))
                }
                .buttonStyle(.plain)
                .help(browserManager.showBookmarksBar ? "Ocultar barra de marcadores" : "Mostrar barra de marcadores")

                Menu {
                    Button("Nueva pestaña") {
                        browserManager.openNewTab(switchTo: true)
                    }
                    Button("Usar página actual como inicio") {
                        browserManager.setActiveAsHomePage()
                    }
                    if let url = URL(string: activeTab.urlString) {
                        Button("Abrir en navegador del sistema") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Divider()
                    Button("Limpiar cookies y caché del navegador", role: .destructive) {
                        browserManager.clearBrowserSession()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.elevatedBg.opacity(0.6)))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28, height: 28)
                .help("Opciones del navegador")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(OrganizaTheme.surfaceBg)

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                if activeTab.isLoading && activeTab.estimatedProgress > 0 && activeTab.estimatedProgress < 1 {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(OrganizaTheme.primaryBlue)
                            .frame(width: max(12, geo.size.width * activeTab.estimatedProgress), height: 2)
                            .animation(.easeOut(duration: 0.15), value: activeTab.estimatedProgress)
                    }
                    .frame(height: 2)
                }
            }
        }
        .onAppear {
            addressText = activeTab.urlString
        }
        .onChange(of: activeTab.id) { _, _ in
            addressText = activeTab.urlString
        }
        .onChange(of: activeTab.urlString) { _, newURL in
            if !isAddressFocused {
                addressText = newURL
            }
        }
    }
}

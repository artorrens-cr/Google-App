import SwiftUI

// MARK: - Safari Start Page

struct SafariStartPageView: View {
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

// MARK: - Find in Page Floating Bar (⌘F)

struct SafariFindBarView: View {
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

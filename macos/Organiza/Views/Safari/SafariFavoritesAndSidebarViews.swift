import SwiftUI

// MARK: - Optional Favorites Bar

struct SafariFavoritesBarView: View {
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

struct SafariSidebarView: View {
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

struct AddFavoriteSheet: View {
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

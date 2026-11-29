import SwiftUI

private enum NotesScope: Hashable {
    case all
    case pinned
    case checklists
    case locked
    case trash
    case folder(String)
    case tag(String)
}

private enum NotesDisplayMode: String, CaseIterable {
    case list
    case gallery
}

struct NotesView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow

    @State private var scope: NotesScope = .all
    @State private var showFoldersSidebar = true
    @State private var displayMode: NotesDisplayMode = .list
    @State private var sortOption: NoteSortOption = .updatedDesc
    @State private var selectedNoteId: String?
    @State private var searchText = ""

    // Folder creation / editing sheet
    @State private var showingFolderSheet = false
    @State private var editingFolder: NoteFolder? = nil
    @State private var folderNameInput = ""
    @State private var folderParentId = ""
    @State private var folderColor: NoteFolderColor = .blue

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .short
        df.timeStyle = .short
        return df
    }()

    private var activeNotesCount: Int {
        store.notes.filter { !$0.isTrashed }.count
    }

    private var pinnedNotesCount: Int {
        store.notes.filter { !$0.isTrashed && $0.isPinned }.count
    }

    private var checklistNotesCount: Int {
        store.notes.filter { !$0.isTrashed && !NoteMarkdownHelper.checklistItems(in: $0.content).isEmpty }.count
    }

    private var lockedNotesCount: Int {
        store.notes.filter { !$0.isTrashed && $0.isLocked }.count
    }

    private var trashedNotesCount: Int {
        store.notes.filter { $0.isTrashed }.count
    }

    private var scopedNotes: [NoteItem] {
        let base: [NoteItem]
        switch scope {
        case .all:
            base = store.notes.filter { !$0.isTrashed }
        case .pinned:
            base = store.notes.filter { !$0.isTrashed && $0.isPinned }
        case .checklists:
            base = store.notes.filter { !$0.isTrashed && !NoteMarkdownHelper.checklistItems(in: $0.content).isEmpty }
        case .locked:
            base = store.notes.filter { !$0.isTrashed && $0.isLocked }
        case .trash:
            base = store.notes.filter { $0.isTrashed }
        case .folder(let folderId):
            let childIDs = Set(store.noteFolders.filter { $0.parentId == folderId }.map(\.id))
            base = store.notes.filter { !$0.isTrashed && ($0.folderId == folderId || childIDs.contains($0.folderId)) }
        case .tag(let tag):
            base = store.notes.filter { !$0.isTrashed && NoteMarkdownHelper.mergedTags(for: $0).contains(tag.lowercased()) }
        }

        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched = q.isEmpty ? base : base.filter { note in
            note.title.localizedCaseInsensitiveContains(q)
                || note.content.localizedCaseInsensitiveContains(q)
                || NoteMarkdownHelper.mergedTags(for: note).contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }

        return searched.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned && scope != .trash {
                return lhs.isPinned
            }
            switch sortOption {
            case .updatedDesc: return lhs.updatedAt > rhs.updatedAt
            case .updatedAsc: return lhs.updatedAt < rhs.updatedAt
            case .createdDesc: return lhs.createdAt > rhs.createdAt
            case .titleAsc:
                let a = lhs.title.isEmpty ? "Sin título" : lhs.title
                let b = rhs.title.isEmpty ? "Sin título" : rhs.title
                return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
        }
    }

    private var groupedSections: [(title: String, items: [NoteItem])] {
        if scope == .trash || sortOption != .updatedDesc {
            return scopedNotes.isEmpty ? [] : [(scope == .trash ? "Eliminadas recientemente" : "Notas", scopedNotes)]
        }
        let cal = Calendar.current
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)
        let sevenDaysAgo = cal.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday

        var pinned: [NoteItem] = []
        var today: [NoteItem] = []
        var last7Days: [NoteItem] = []
        var older: [NoteItem] = []

        for note in scopedNotes {
            if note.isPinned {
                pinned.append(note)
            } else if note.updatedAt >= startOfToday {
                today.append(note)
            } else if note.updatedAt >= sevenDaysAgo {
                last7Days.append(note)
            } else {
                older.append(note)
            }
        }

        var groups: [(String, [NoteItem])] = []
        if !pinned.isEmpty { groups.append(("Fijadas", pinned)) }
        if !today.isEmpty { groups.append(("Hoy", today)) }
        if !last7Days.isEmpty { groups.append(("Últimos 7 días", last7Days)) }
        if !older.isEmpty { groups.append(("Anteriores", older)) }
        return groups
    }

    private var selectedNote: NoteItem? {
        guard let id = selectedNoteId else { return nil }
        return scopedNotes.first(where: { $0.id == id }) ?? store.notes.first(where: { $0.id == id })
    }

    private var activeFolderIdForCreation: String {
        if case .folder(let fid) = scope { return fid }
        return ""
    }

    var body: some View {
        HStack(spacing: 0) {
            if showFoldersSidebar {
                foldersSidebarPane
                Rectangle().fill(OrganizaTheme.border).frame(width: 1)
            }

            if displayMode == .gallery && selectedNoteId == nil {
                galleryGridFullPane
            } else {
                notesListPane
                Rectangle().fill(OrganizaTheme.border).frame(width: 1)
                editorAreaPane
            }
        }
        .background(OrganizaTheme.canvasBg)
        .onAppear {
            if selectedNoteId == nil {
                selectedNoteId = scopedNotes.first?.id
            }
        }
        .onChange(of: scope) { _, _ in
            if let current = selectedNoteId, !scopedNotes.contains(where: { $0.id == current }) {
                selectedNoteId = scopedNotes.first?.id
            }
        }
        .sheet(isPresented: $showingFolderSheet) {
            folderEditorSheet
        }
    }

    // MARK: - Column 1: Folders, Smart Views & Tags

    private var foldersSidebarPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Carpetas")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                Button {
                    openCreateFolderSheet(parentId: "")
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 13))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Nueva carpeta")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vistas inteligentes")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 10)
                        .padding(.bottom, 4)

                    scopeRow(scope: .all, title: "Todas las notas", icon: "note.text", color: OrganizaTheme.primaryBlue, count: activeNotesCount)
                    scopeRow(scope: .pinned, title: "Fijadas", icon: "pin.fill", color: Color(red: 0.984, green: 0.749, blue: 0.141), count: pinnedNotesCount)
                    scopeRow(scope: .checklists, title: "Con pendientes", icon: "checklist", color: Color(red: 0.204, green: 0.827, blue: 0.600), count: checklistNotesCount)
                    scopeRow(scope: .locked, title: "Bloqueadas", icon: "lock.fill", color: Color(red: 0.984, green: 0.749, blue: 0.141), count: lockedNotesCount)
                    scopeRow(scope: .trash, title: "Eliminadas", icon: "trash", color: OrganizaTheme.textSecondary, count: trashedNotesCount)

                    // Custom Folders Tree
                    HStack {
                        Text("Mis carpetas")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 14)
                    .padding(.bottom, 4)

                    if store.sortedNoteFolders.isEmpty {
                        Button {
                            openCreateFolderSheet(parentId: "")
                        } label: {
                            Text("+ Crear primera carpeta")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    } else {
                        let topFolders = store.sortedNoteFolders.filter { $0.parentId.isEmpty }
                        ForEach(topFolders) { folder in
                            folderRow(folder, indent: 0)
                            let children = store.sortedNoteFolders.filter { $0.parentId == folder.id }
                            ForEach(children) { child in
                                folderRow(child, indent: 14)
                            }
                        }
                    }

                    // Tags
                    if !store.allNoteTags.isEmpty {
                        Text("Etiquetas")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 14)
                            .padding(.bottom, 4)

                        ForEach(store.allNoteTags, id: \.self) { tag in
                            let tagCount = store.notes.filter { !$0.isTrashed && NoteMarkdownHelper.mergedTags(for: $0).contains(tag) }.count
                            scopeRow(
                                scope: .tag(tag),
                                title: "#\(tag)",
                                icon: "number",
                                color: Color(red: 0.984, green: 0.749, blue: 0.141),
                                count: tagCount
                            )
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }
        }
        .frame(width: 215)
        .background(OrganizaTheme.surfaceBg)
    }

    private func scopeRow(scope target: NotesScope, title: String, icon: String, color: Color, count: Int) -> some View {
        let isActive = scope == target
        return Button {
            scope = target
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(isActive ? color : OrganizaTheme.textSecondary)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                    .lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(OrganizaTheme.textSecondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isActive ? Color.white.opacity(0.10) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func folderRow(_ folder: NoteFolder, indent: CGFloat) -> some View {
        let count = store.notes.filter { !$0.isTrashed && $0.folderId == folder.id }.count
        return scopeRow(
            scope: .folder(folder.id),
            title: folder.name,
            icon: "folder.fill",
            color: folder.color.swiftUIColor,
            count: count
        )
        .padding(.leading, indent)
        .contextMenu {
            Button("Nueva nota aquí") {
                let created = store.createNote(folderId: folder.id)
                scope = .folder(folder.id)
                selectedNoteId = created.id
            }
            if folder.parentId.isEmpty {
                Button("Crear subcarpeta...") {
                    openCreateFolderSheet(parentId: folder.id)
                }
            }
            Button("Renombrar o cambiar color...") {
                editingFolder = folder
                folderNameInput = folder.name
                folderParentId = folder.parentId
                folderColor = folder.color
                showingFolderSheet = true
            }
            Divider()
            Button("Eliminar carpeta", role: .destructive) {
                if scope == .folder(folder.id) { scope = .all }
                store.deleteNoteFolder(folder.id)
            }
        }
    }

    // MARK: - Column 2: Notes List

    private var notesListPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if !showFoldersSidebar {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showFoldersSidebar = true
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 12.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Mostrar carpetas")
                }

                Text(scopeDisplayTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)

                Spacer()

                Button {
                    displayMode = (displayMode == .list) ? .gallery : .list
                    if displayMode == .gallery {
                        selectedNoteId = nil
                    }
                } label: {
                    Image(systemName: displayMode == .gallery ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help(displayMode == .gallery ? "Vista de lista" : "Vista de galería")

                Menu {
                    ForEach(NoteSortOption.allCases) { opt in
                        Button {
                            sortOption = opt
                        } label: {
                            if sortOption == opt {
                                Label(opt.rawValue, systemImage: "checkmark")
                            } else {
                                Text(opt.rawValue)
                            }
                        }
                    }
                    Divider()
                    Button {
                        let imported = NoteExportManager.importNotesFromDisk()
                        for item in imported {
                            let created = store.createNote(title: item.title, content: item.content, folderId: activeFolderIdForCreation)
                            selectedNoteId = created.id
                        }
                    } label: {
                        Label("Importar .md / .txt...", systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 24)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Ordenar o importar notas")

                if scope == .trash {
                    if trashedNotesCount > 0 {
                        Button("Vaciar") {
                            selectedNoteId = nil
                            store.emptyNotesTrash()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(red: 0.973, green: 0.443, blue: 0.443))
                    }
                } else {
                    Button {
                        let created = store.createNote(folderId: activeFolderIdForCreation)
                        selectedNoteId = created.id
                        displayMode = .list
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Nueva")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.primaryBlue))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .help("Crear nueva nota")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                TextField("Buscar notas o #etiquetas...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.canvasBg.opacity(0.75)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(OrganizaTheme.border, lineWidth: 1))
            .padding(10)

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            if scopedNotes.isEmpty {
                VStack(spacing: 8) {
                    Text(scope == .trash ? "Papelera vacía" : "Sin notas aquí")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    if scope != .trash {
                        Button("Nueva nota") {
                            let created = store.createNote(folderId: activeFolderIdForCreation)
                            selectedNoteId = created.id
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OrganizaTheme.primaryBlue)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(groupedSections, id: \.title) { group in
                            Text(group.title.uppercased())
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.top, 10)
                                .padding(.bottom, 4)

                            ForEach(group.items) { note in
                                noteRowCard(note)
                            }
                        }
                    }
                    .padding(8)
                }
            }
        }
        .frame(width: 265)
        .background(OrganizaTheme.surfaceBg)
    }

    private func noteRowCard(_ note: NoteItem) -> some View {
        let isSelected = selectedNoteId == note.id
        let isLockedHidden = note.isLocked && !store.unlockedNoteIDs.contains(note.id)
        let preview = isLockedHidden
            ? "Nota bloqueada"
            : NoteMarkdownHelper.plainPreview(from: note.content)
        let stats = NoteMarkdownHelper.checklistStats(in: note.content)

        return Button {
            selectedNoteId = note.id
            displayMode = .list
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    if note.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color(red: 1.0, green: 0.624, blue: 0.039))
                    }
                    if note.isLocked {
                        Image(systemName: isLockedHidden ? "lock.fill" : "lock.open.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141))
                    }
                    Text(note.title.isEmpty ? "Sin título" : note.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .lineLimit(1)
                }

                Text(preview.isEmpty ? "Nota vacía" : preview)
                    .font(.system(size: 11.5))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text(Self.shortDateFormatter.string(from: note.updatedAt))
                    if stats.total > 0 && !isLockedHidden {
                        Text("·")
                        Text("\(stats.done)/\(stats.total)")
                            .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                    }
                    if let folder = store.noteFolders.first(where: { $0.id == note.folderId }) {
                        Text("·")
                        Text(folder.name)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10.5))
                .monospacedDigit()
                .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.85))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.11) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if note.isTrashed {
                Button("Restaurar nota") { store.restoreNoteFromTrash(note.id) }
                Button("Eliminar definitivamente", role: .destructive) {
                    if selectedNoteId == note.id { selectedNoteId = nil }
                    store.deleteNote(note.id)
                }
            } else {
                Button(note.isPinned ? "Desfijar" : "Fijar") { store.toggleNotePin(note.id) }
                Button("Abrir en ventana independiente") {
                    openWindow(id: "note-window", value: note.id)
                }
                Button("Duplicar") {
                    if let copy = store.duplicateNote(note.id) {
                        selectedNoteId = copy.id
                    }
                }
                Menu("Mover a carpeta") {
                    Button("Sin carpeta") { store.moveNote(note.id, toFolderId: "") }
                    ForEach(store.sortedNoteFolders) { f in
                        Button(f.name) { store.moveNote(note.id, toFolderId: f.id) }
                    }
                }
                Divider()
                Button("Mover a Papelera", role: .destructive) {
                    if selectedNoteId == note.id { selectedNoteId = nil }
                    store.moveNoteToTrash(note.id)
                }
            }
        }
    }

    // MARK: - Gallery Grid Mode

    private var galleryGridFullPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if !showFoldersSidebar {
                    Button {
                        withAnimation { showFoldersSidebar = true }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 13))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }

                Text(scopeDisplayTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                Text("\(scopedNotes.count) notas")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(OrganizaTheme.textSecondary)

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    TextField("Buscar...", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: 210)
                .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.surfaceBg))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(OrganizaTheme.border, lineWidth: 1))

                Button {
                    displayMode = .list
                    selectedNoteId = scopedNotes.first?.id
                } label: {
                    Label("Lista", systemImage: "list.bullet")
                        .font(.system(size: 12))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7).fill(OrganizaTheme.surfaceBg))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                }
                .buttonStyle(.plain)

                if scope != .trash {
                    Button {
                        let created = store.createNote(folderId: activeFolderIdForCreation)
                        displayMode = .list
                        selectedNoteId = created.id
                    } label: {
                        Label("Nueva nota", systemImage: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 7).fill(OrganizaTheme.primaryBlue))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 280), spacing: 14)], spacing: 14) {
                    ForEach(scopedNotes) { note in
                        let isLockedHidden = note.isLocked && !store.unlockedNoteIDs.contains(note.id)
                        let preview = isLockedHidden ? "Contenido bloqueado con Touch ID" : NoteMarkdownHelper.plainPreview(from: note.content)
                        Button {
                            selectedNoteId = note.id
                            displayMode = .list
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    if note.isPinned {
                                        Image(systemName: "pin.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color(red: 1.0, green: 0.624, blue: 0.039))
                                    }
                                    if note.isLocked {
                                        Image(systemName: isLockedHidden ? "lock.fill" : "lock.open.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141))
                                    }
                                    Text(note.title.isEmpty ? "Sin título" : note.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .lineLimit(1)
                                }

                                Text(preview.isEmpty ? "Nota vacía" : preview)
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .lineLimit(5)
                                    .multilineTextAlignment(.leading)

                                Spacer()

                                Text(Self.shortDateFormatter.string(from: note.updatedAt))
                                    .font(.system(size: 10.5))
                                    .monospacedDigit()
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            .padding(14)
                            .frame(height: 155, alignment: .topLeading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(OrganizaTheme.surfaceBg))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(OrganizaTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(22)
            }
        }
        .background(OrganizaTheme.canvasBg)
    }

    // MARK: - Column 3: Editor Area

    private var editorAreaPane: some View {
        Group {
            if let note = selectedNote {
                NoteDetailEditorPane(
                    note: note,
                    isStandaloneWindow: false,
                    showSidebarToggle: true,
                    isFoldersSidebarVisible: $showFoldersSidebar,
                    onSelectNoteId: { nextId in
                        selectedNoteId = nextId
                    },
                    onDeletedOrTrashed: {
                        selectedNoteId = scopedNotes.first(where: { $0.id != note.id })?.id
                    }
                )
            } else {
                VStack(spacing: 12) {
                    Text("Selecciona o crea una nota")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    if scope != .trash {
                        Button {
                            let created = store.createNote(folderId: activeFolderIdForCreation)
                            selectedNoteId = created.id
                        } label: {
                            Label("Nueva nota", systemImage: "plus")
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 7).fill(OrganizaTheme.primaryBlue))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)
            }
        }
    }

    // MARK: - Folder Modal

    private var folderEditorSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(editingFolder == nil ? "Nueva carpeta" : "Editar carpeta")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(OrganizaTheme.textPrimary)

            TextField("Nombre de la carpeta", text: $folderNameInput)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 10) {
                Text("Color:")
                    .font(.system(size: 12))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                ForEach(NoteFolderColor.allCases) { color in
                    Button {
                        folderColor = color
                    } label: {
                        Circle()
                            .fill(color.swiftUIColor)
                            .frame(width: 20, height: 20)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: folderColor == color ? 2 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                Spacer()
                Button("Cancelar") {
                    showingFolderSheet = false
                }
                .buttonStyle(.bordered)
                Button(editingFolder == nil ? "Crear carpeta" : "Guardar") {
                    if var existing = editingFolder {
                        existing.name = folderNameInput
                        existing.color = folderColor
                        store.updateNoteFolder(existing)
                    } else if let created = store.createNoteFolder(name: folderNameInput, parentId: folderParentId, color: folderColor) {
                        scope = .folder(created.id)
                    }
                    showingFolderSheet = false
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .disabled(folderNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(OrganizaTheme.surfaceBg)
    }

    // MARK: - Helpers

    private var scopeDisplayTitle: String {
        switch scope {
        case .all: return "Todas las notas"
        case .pinned: return "Fijadas"
        case .checklists: return "Con pendientes"
        case .locked: return "Bloqueadas"
        case .trash: return "Eliminadas"
        case .folder(let id): return store.noteFolders.first(where: { $0.id == id })?.name ?? "Carpeta"
        case .tag(let tag): return "#\(tag)"
        }
    }

    private func openCreateFolderSheet(parentId: String) {
        editingFolder = nil
        folderNameInput = ""
        folderParentId = parentId
        folderColor = .blue
        showingFolderSheet = true
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct NoteDetailEditorPane: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow

    let note: NoteItem
    var isStandaloneWindow: Bool = false
    var showSidebarToggle: Bool = false
    @Binding var isFoldersSidebarVisible: Bool
    var onSelectNoteId: (String) -> Void
    var onDeletedOrTrashed: () -> Void

    @StateObject private var editorController = NoteEditorController()
    @State private var showFormatBar = true
    @State private var showFindBar = false
    @State private var findQuery = ""
    @State private var showTagPopover = false
    @State private var newTagInput = ""
    @State private var showInfoPopover = false
    @State private var attachments: [NoteAttachmentItem] = []
    @State private var statusBanner: String? = nil

    // Organiza integration sheets
    @State private var taskSheetTitle = ""
    @State private var taskSheetDetails = ""
    @State private var showTaskSheet = false

    @State private var maintSheetTitle = ""
    @State private var maintSheetAsset = ""
    @State private var maintSheetNotes = ""
    @State private var showMaintSheet = false

    private var isLockedAndHidden: Bool {
        note.isLocked && !store.unlockedNoteIDs.contains(note.id)
    }

    private var currentNote: NoteItem {
        store.notes.first(where: { $0.id == note.id }) ?? note
    }

    private var noteTags: [String] {
        NoteMarkdownHelper.mergedTags(for: currentNote)
    }

    private static let infoDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    var body: some View {
        VStack(spacing: 0) {
            if isLockedAndHidden {
                lockedNoteGate
            } else {
                topActionHeader
                Divider().overlay(OrganizaTheme.border)

                if showFormatBar && !currentNote.isTrashed {
                    formattingToolbar
                    Divider().overlay(OrganizaTheme.border)
                }

                if showFindBar {
                    findBar
                    Divider().overlay(OrganizaTheme.border)
                }

                if currentNote.isTrashed {
                    trashedBanner
                    Divider().overlay(OrganizaTheme.border)
                }

                if let statusBanner {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                        Text(statusBanner)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 7)
                    .background(Color(red: 0.204, green: 0.827, blue: 0.600).opacity(0.12))
                }

                NotesRichEditor(
                    noteId: currentNote.id,
                    text: Binding(
                        get: { store.notes.first(where: { $0.id == note.id })?.content ?? currentNote.content },
                        set: { newVal in
                            guard var updated = store.notes.first(where: { $0.id == note.id }), !updated.isTrashed else { return }
                            updated.content = newVal
                            store.updateNote(updated)
                        }
                    ),
                    controller: editorController,
                    onRequestFindBar: {
                        showFindBar = true
                        editorController.updateFindMatches(query: findQuery, scrollToFirst: true)
                    },
                    onOpenWikiLink: { targetTitle in
                        openOrCreateWikiNote(title: targetTitle)
                    },
                    onPasteImage: { image in
                        if NoteAttachmentManager.saveImage(image, for: currentNote.id) != nil {
                            reloadAttachments()
                            showTransientStatus("Imagen adjuntada localmente")
                        }
                    },
                    onDropFiles: { urls in
                        var added = 0
                        for url in urls {
                            if NoteAttachmentManager.importFile(from: url, for: currentNote.id) != nil {
                                added += 1
                            }
                        }
                        if added > 0 {
                            reloadAttachments()
                            showTransientStatus("\(added) archivo(s) adjuntado(s)")
                        }
                    }
                )
                .background(OrganizaTheme.canvasBg)

                NotesInteractiveBlocks(
                    note: currentNote,
                    allNotes: store.notes,
                    attachments: attachments,
                    onToggleChecklistLine: { lineIdx in
                        guard var updated = store.notes.first(where: { $0.id == note.id }) else { return }
                        updated.content = NoteMarkdownHelper.toggleChecklistLine(in: updated.content, lineIndex: lineIdx)
                        store.updateNote(updated, immediateRemote: true)
                    },
                    onMoveCompletedChecklists: {
                        guard var updated = store.notes.first(where: { $0.id == note.id }) else { return }
                        updated.content = NoteMarkdownHelper.moveCompletedChecklistsToBottom(in: updated.content)
                        store.updateNote(updated, immediateRemote: true)
                    },
                    onSaveTable: { block in
                        guard var updated = store.notes.first(where: { $0.id == note.id }) else { return }
                        updated.content = NoteMarkdownHelper.replaceTable(in: updated.content, block: block)
                        store.updateNote(updated, immediateRemote: true)
                    },
                    onOpenWikiNote: { title in
                        openOrCreateWikiNote(title: title)
                    },
                    onSendLineToTask: { lineText in
                        taskSheetTitle = String(lineText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
                        taskSheetDetails = "Creada desde nota: \(currentNote.title.isEmpty ? "Sin título" : currentNote.title)"
                        showTaskSheet = true
                    },
                    onDeleteAttachment: { att in
                        NoteAttachmentManager.deleteAttachment(att, for: currentNote.id)
                        reloadAttachments()
                    }
                )
            }
        }
        .background(OrganizaTheme.canvasBg)
        .onAppear { reloadAttachments() }
        .onChange(of: note.id) { _, _ in
            reloadAttachments()
            if showFindBar {
                editorController.updateFindMatches(query: findQuery)
            }
        }
        .sheet(isPresented: $showTaskSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Crear tarea desde nota")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                TextField("Título de la tarea", text: $taskSheetTitle)
                    .textFieldStyle(.roundedBorder)
                TextField("Detalles", text: $taskSheetDetails, axis: .vertical)
                    .lineLimit(3...5)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancelar") { showTaskSheet = false }.buttonStyle(.bordered)
                    Button("Crear en Tareas") {
                        store.createTaskFromNote(title: taskSheetTitle, details: taskSheetDetails)
                        showTaskSheet = false
                        showTransientStatus("Tarea enviada al módulo Tareas")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .disabled(taskSheetTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(22)
            .frame(width: 420)
            .background(OrganizaTheme.surfaceBg)
        }
        .sheet(isPresented: $showMaintSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Crear trabajo de mantenimiento")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                TextField("Título del trabajo", text: $maintSheetTitle)
                    .textFieldStyle(.roundedBorder)
                TextField("Equipo o área", text: $maintSheetAsset)
                    .textFieldStyle(.roundedBorder)
                TextField("Notas técnicas", text: $maintSheetNotes, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    Button("Cancelar") { showMaintSheet = false }.buttonStyle(.bordered)
                    Button("Crear en Mantenimiento") {
                        store.createMaintenanceFromNote(
                            title: maintSheetTitle,
                            assetName: maintSheetAsset.isEmpty ? "General" : maintSheetAsset,
                            notes: maintSheetNotes
                        )
                        showMaintSheet = false
                        showTransientStatus("Trabajo enviado a Mantenimiento")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .disabled(maintSheetTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(22)
            .frame(width: 440)
            .background(OrganizaTheme.surfaceBg)
        }
    }

    // MARK: - Locked Note Gate

    private var lockedNoteGate: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.system(size: 36))
                .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141))
            Text("Esta nota está bloqueada")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(OrganizaTheme.textPrimary)
            Text("Usa Touch ID o la contraseña de tu Mac para ver y editar el contenido.")
                .font(.system(size: 12.5))
                .foregroundStyle(OrganizaTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            Button {
                Task {
                    _ = await store.authenticateAndUnlockNote(currentNote.id)
                }
            } label: {
                Label("Desbloquear nota", systemImage: "touchid")
                    .font(.system(size: 12.5, weight: .medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.primaryBlue))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrganizaTheme.canvasBg)
    }

    // MARK: - Top Header & Metadata Bar

    private var topActionHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if showSidebarToggle {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isFoldersSidebarVisible.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 13))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: 6).fill(isFoldersSidebarVisible ? OrganizaTheme.elevatedBg : Color.clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(isFoldersSidebarVisible ? "Ocultar carpetas" : "Mostrar carpetas")
                }

                TextField(
                    "Título de la nota",
                    text: Binding(
                        get: { store.notes.first(where: { $0.id == note.id })?.title ?? currentNote.title },
                        set: { newVal in
                            guard var updated = store.notes.first(where: { $0.id == note.id }), !updated.isTrashed else { return }
                            updated.title = newVal
                            store.updateNote(updated)
                        }
                    )
                )
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .textFieldStyle(.plain)
                .disabled(currentNote.isTrashed)

                // Folder Picker Menu
                Menu {
                    Button("Sin carpeta") {
                        store.moveNote(currentNote.id, toFolderId: "")
                    }
                    if !store.sortedNoteFolders.isEmpty {
                        Divider()
                        ForEach(store.sortedNoteFolders) { folder in
                            Button {
                                store.moveNote(currentNote.id, toFolderId: folder.id)
                            } label: {
                                Label(folder.name, systemImage: currentNote.folderId == folder.id ? "checkmark" : "folder")
                            }
                        }
                    }
                } label: {
                    let folderName = store.noteFolders.first(where: { $0.id == currentNote.folderId })?.name ?? "Sin carpeta"
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.system(size: 11))
                        Text(folderName)
                            .font(.system(size: 11.5))
                            .lineLimit(1)
                    }
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.surfaceBg))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(OrganizaTheme.border, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Mover a carpeta")

                // Tag Editor Popover
                Button {
                    showTagPopover.toggle()
                } label: {
                    Image(systemName: "number")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(noteTags.isEmpty ? OrganizaTheme.textSecondary : Color(red: 0.984, green: 0.749, blue: 0.141))
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(showTagPopover ? OrganizaTheme.elevatedBg : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Etiquetas de la nota")
                .popover(isPresented: $showTagPopover, arrowEdge: .bottom) {
                    tagEditorPopover
                }

                // Format Bar Toggle
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showFormatBar.toggle()
                    }
                } label: {
                    Image(systemName: "textformat")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(showFormatBar ? OrganizaTheme.primaryBlue : OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(showFormatBar ? OrganizaTheme.primaryBlue.opacity(0.14) : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Barra de formato")

                // In-Note Find (Cmd+F)
                Button {
                    showFindBar.toggle()
                    if showFindBar {
                        editorController.updateFindMatches(query: findQuery, scrollToFirst: true)
                    } else {
                        findQuery = ""
                        editorController.updateFindMatches(query: "")
                    }
                } label: {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 12.5))
                        .foregroundStyle(showFindBar ? OrganizaTheme.primaryBlue : OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(showFindBar ? OrganizaTheme.primaryBlue.opacity(0.14) : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Buscar dentro de la nota (⌘F)")

                // Lock / Unlock
                Menu {
                    if currentNote.isLocked {
                        Button("Bloquear ahora") {
                            store.lockNoteSession(currentNote.id)
                        }
                        Button("Quitar bloqueo permanentemente") {
                            Task { _ = await store.toggleNoteLock(currentNote.id) }
                        }
                    } else {
                        Button("Bloquear con Touch ID / Contraseña") {
                            Task { _ = await store.toggleNoteLock(currentNote.id) }
                        }
                    }
                } label: {
                    Image(systemName: currentNote.isLocked ? "lock.open.fill" : "lock")
                        .font(.system(size: 12.5))
                        .foregroundStyle(currentNote.isLocked ? Color(red: 0.984, green: 0.749, blue: 0.141) : OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(currentNote.isLocked ? "Nota protegida" : "Bloquear nota")

                // Pin
                Button {
                    store.toggleNotePin(currentNote.id)
                } label: {
                    Image(systemName: currentNote.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 12.5))
                        .foregroundStyle(currentNote.isPinned ? Color(red: 0.984, green: 0.749, blue: 0.141) : OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6).fill(currentNote.isPinned ? Color.orange.opacity(0.15) : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(currentNote.isPinned ? "Desfijar nota" : "Fijar nota")

                // Organiza Actions Menu (Task / Maintenance / Export / Pop-out)
                Menu {
                    Button {
                        let sel = editorController.selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
                        taskSheetTitle = sel.isEmpty ? (currentNote.title.isEmpty ? "Tarea desde nota" : currentNote.title) : String(sel.prefix(200))
                        taskSheetDetails = sel.isEmpty ? String(currentNote.content.prefix(1500)) : "Desde nota: \(currentNote.title)"
                        showTaskSheet = true
                    } label: {
                        Label("Enviar a Tareas", systemImage: "checklist")
                    }

                    Button {
                        maintSheetTitle = currentNote.title.isEmpty ? "Mantenimiento desde nota" : currentNote.title
                        maintSheetAsset = ""
                        maintSheetNotes = String(currentNote.content.prefix(1500))
                        showMaintSheet = true
                    } label: {
                        Label("Crear trabajo en Mantenimiento", systemImage: "wrench.and.screwdriver")
                    }

                    Divider()

                    Button {
                        NoteExportManager.exportPDF(note: currentNote)
                    } label: {
                        Label("Exportar como PDF...", systemImage: "doc.richtext")
                    }
                    Button {
                        NoteExportManager.exportMarkdown(note: currentNote)
                    } label: {
                        Label("Exportar como Markdown (.md)...", systemImage: "arrow.down.doc")
                    }
                    Button {
                        NoteExportManager.exportPlainText(note: currentNote)
                    } label: {
                        Label("Exportar como Texto (.txt)...", systemImage: "doc.plaintext")
                    }

                    if !isStandaloneWindow {
                        Divider()
                        Button {
                            openWindow(id: "note-window", value: currentNote.id)
                        } label: {
                            Label("Abrir en ventana independiente", systemImage: "macwindow.badge.plus")
                        }
                    }

                    Divider()
                    Button {
                        if let copy = store.duplicateNote(currentNote.id) {
                            onSelectNoteId(copy.id)
                        }
                    } label: {
                        Label("Duplicar nota", systemImage: "plus.square.on.square")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Más acciones, Organiza y Exportar")

                // Info Popover
                Button {
                    showInfoPopover.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Detalles de la nota")
                .popover(isPresented: $showInfoPopover, arrowEdge: .bottom) {
                    noteInfoPopover
                }

                // Trash / Delete
                Button {
                    if currentNote.isTrashed {
                        store.deleteNote(currentNote.id)
                    } else {
                        store.moveNoteToTrash(currentNote.id)
                    }
                    onDeletedOrTrashed()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(currentNote.isTrashed ? "Eliminar permanentemente" : "Mover a Eliminadas recientemente")
            }

            // Quiet Metadata & Inline Tags Line (Zero-pill discipline)
            HStack(spacing: 8) {
                Text("Editada \(Self.infoDateFormatter.string(from: currentNote.updatedAt))")
                Text("·")
                let words = NoteMarkdownHelper.wordCount(of: currentNote.content)
                let stats = NoteMarkdownHelper.checklistStats(in: currentNote.content)
                Text("\(words) palabras")
                if stats.total > 0 {
                    Text("·")
                    Text("\(stats.done)/\(stats.total) pendientes")
                }
                if !noteTags.isEmpty {
                    Text("·")
                    ForEach(noteTags, id: \.self) { tag in
                        Text("#\(tag)")
                            .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141))
                    }
                }
                Spacer()
            }
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(OrganizaTheme.textSecondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(OrganizaTheme.canvasBg)
    }

    // MARK: - Formatting Toolbar

    private var formattingToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Menu {
                    Button("Título (#)") { editorController.applyHeading(level: 1) }
                    Button("Encabezado (##)") { editorController.applyHeading(level: 2) }
                    Button("Subtítulo (###)") { editorController.applyHeading(level: 3) }
                    Button("Cuerpo normal") { editorController.applyHeading(level: 0) }
                } label: {
                    HStack(spacing: 4) {
                        Text("Aa")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 5).fill(OrganizaTheme.surfaceBg))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Estilos de párrafo")

                toolbarDivider

                formatBtn(icon: "bold", tip: "Negrita (⌘B)") { editorController.toggleBold() }
                formatBtn(icon: "italic", tip: "Cursiva (⌘I)") { editorController.toggleItalic() }
                formatBtn(icon: "underline", tip: "Subrayado (⌘U)") { editorController.toggleUnderline() }
                formatBtn(icon: "strikethrough", tip: "Tachado (⌘⇧K)") { editorController.toggleStrikethrough() }
                formatBtn(icon: "highlighter", tip: "Resaltar (⌘⇧H)") { editorController.toggleHighlight() }
                formatBtn(icon: "chevron.left.forwardslash.chevron.right", tip: "Código en línea") { editorController.toggleInlineCode() }

                toolbarDivider

                formatBtn(icon: "checklist", tip: "Lista de verificación (⌘⇧L)") { editorController.toggleChecklist() }
                formatBtn(icon: "list.bullet", tip: "Lista con viñetas") { editorController.toggleBulletList() }
                formatBtn(icon: "list.number", tip: "Lista numerada") { editorController.toggleNumberedList() }
                formatBtn(icon: "text.quote", tip: "Cita") { editorController.toggleBlockquote() }

                toolbarDivider

                formatBtn(icon: "tablecells", tip: "Insertar tabla") { editorController.insertTable(rows: 3, cols: 3) }
                formatBtn(icon: "rectangle.compress.vertical", tip: "Sección desplegable") { editorController.insertCollapsibleSection() }
                formatBtn(icon: "curlybraces.square", tip: "Bloque de código") { editorController.insertCodeBlock() }

                Menu {
                    let candidates = store.sortedNotes.filter { $0.id != currentNote.id }
                    if candidates.isEmpty {
                        Text("Sin otras notas para enlazar")
                    } else {
                        ForEach(candidates.prefix(20)) { other in
                            Button(other.title.isEmpty ? "Sin título" : other.title) {
                                editorController.insertWikiLink(noteTitle: other.title.isEmpty ? "Nota" : other.title)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "link")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 26, height: 24)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Insertar enlace [[Nota]]")

                formatBtn(icon: "paperclip", tip: "Adjuntar imagen o archivo local") {
                    pickAttachmentFile()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
        }
        .background(OrganizaTheme.surfaceBg.opacity(0.6))
    }

    private var toolbarDivider: some View {
        Rectangle()
            .fill(OrganizaTheme.border)
            .frame(width: 1, height: 16)
            .padding(.horizontal, 4)
    }

    private func formatBtn(icon: String, tip: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(OrganizaTheme.textSecondary)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tip)
    }

    // MARK: - Inline Find Bar

    private var findBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundStyle(OrganizaTheme.textSecondary)
            TextField("Buscar en la nota...", text: $findQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .onChange(of: findQuery) { _, val in
                    editorController.updateFindMatches(query: val, scrollToFirst: true)
                }
                .onSubmit {
                    editorController.nextMatch()
                }

            if !findQuery.isEmpty {
                let count = editorController.findMatches.count
                let pos = count == 0 ? 0 : editorController.activeMatchIndex + 1
                Text("\(pos) / \(count)")
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(OrganizaTheme.textSecondary)
            }

            Button {
                editorController.previousMatch()
            } label: {
                Image(systemName: "chevron.up").font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .disabled(editorController.findMatches.isEmpty)

            Button {
                editorController.nextMatch()
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .disabled(editorController.findMatches.isEmpty)

            Button {
                showFindBar = false
                findQuery = ""
                editorController.updateFindMatches(query: "")
            } label: {
                Image(systemName: "xmark").font(.system(size: 11))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 7)
        .background(OrganizaTheme.surfaceBg)
    }

    private var trashedBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "trash")
                .foregroundStyle(OrganizaTheme.textSecondary)
            Text("Esta nota está en Eliminadas recientemente (solo lectura).")
                .font(.system(size: 12))
                .foregroundStyle(OrganizaTheme.textSecondary)
            Spacer()
            Button("Restaurar") {
                store.restoreNoteFromTrash(currentNote.id)
            }
            .buttonStyle(.borderedProminent)
            .tint(OrganizaTheme.primaryBlue)
            Button("Eliminar definitivamente") {
                store.deleteNote(currentNote.id)
                onDeletedOrTrashed()
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .background(OrganizaTheme.surfaceBg)
    }

    // MARK: - Popovers

    private var tagEditorPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Etiquetas")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(OrganizaTheme.textPrimary)
            HStack(spacing: 6) {
                TextField("Nueva etiqueta...", text: $newTagInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
                    .onSubmit { addTagFromInput() }
                Button("Añadir") { addTagFromInput() }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
            }
            if !currentNote.tags.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(currentNote.tags, id: \.self) { tag in
                        HStack {
                            Text("#\(tag)")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(red: 0.984, green: 0.749, blue: 0.141))
                            Spacer()
                            Button {
                                store.removeTag(tag, fromNoteId: currentNote.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 240)
    }

    private var noteInfoPopover: some View {
        let words = NoteMarkdownHelper.wordCount(of: currentNote.content)
        let chars = NoteMarkdownHelper.characterCount(of: currentNote.content)
        let stats = NoteMarkdownHelper.checklistStats(in: currentNote.content)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Información de la nota")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(OrganizaTheme.textPrimary)
            infoRow("Creada", Self.infoDateFormatter.string(from: currentNote.createdAt))
            infoRow("Modificada", Self.infoDateFormatter.string(from: currentNote.updatedAt))
            infoRow("Palabras", "\(words)")
            infoRow("Caracteres", "\(chars)")
            if stats.total > 0 {
                infoRow("Checklist", "\(stats.done) de \(stats.total)")
            }
            infoRow("Adjuntos locales", "\(attachments.count)")
        }
        .padding(14)
        .frame(width: 250)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(OrganizaTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(OrganizaTheme.textPrimary)
        }
    }

    // MARK: - Helpers

    private func addTagFromInput() {
        store.addTag(newTagInput, toNoteId: currentNote.id)
        newTagInput = ""
    }

    private func reloadAttachments() {
        attachments = NoteAttachmentManager.attachments(for: currentNote.id)
    }

    private func pickAttachmentFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.title = "Adjuntar archivo o imagen"
        guard panel.runModal() == .OK else { return }
        var added = 0
        for url in panel.urls {
            if NoteAttachmentManager.importFile(from: url, for: currentNote.id) != nil {
                added += 1
            }
        }
        if added > 0 {
            reloadAttachments()
            showTransientStatus("\(added) archivo(s) adjuntado(s)")
        }
    }

    private func openOrCreateWikiNote(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let existing = store.notes.first(where: { !$0.isTrashed && $0.title.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) {
            onSelectNoteId(existing.id)
        } else {
            let created = store.createNote(title: trimmed, content: "", folderId: currentNote.folderId)
            onSelectNoteId(created.id)
        }
    }

    private func showTransientStatus(_ msg: String) {
        statusBanner = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            if statusBanner == msg {
                statusBanner = nil
            }
        }
    }
}

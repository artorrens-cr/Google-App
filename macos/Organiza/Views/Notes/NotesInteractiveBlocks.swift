import SwiftUI
import AppKit

// MARK: - Interactive Blocks Drawer (Checklists, Tables, Collapsibles, Attachments, Links)

struct NotesInteractiveBlocks: View {
    let note: NoteItem
    let allNotes: [NoteItem]
    let attachments: [NoteAttachmentItem]
    var onToggleChecklistLine: (Int) -> Void
    var onMoveCompletedChecklists: () -> Void
    var onSaveTable: (NoteTableBlock) -> Void
    var onOpenWikiNote: (String) -> Void
    var onSendLineToTask: (String) -> Void
    var onDeleteAttachment: (NoteAttachmentItem) -> Void

    @State private var editingTable: NoteTableBlock?
    @State private var expandedSections: Set<Int> = []

    private var checklists: [NoteChecklistItem] {
        NoteMarkdownHelper.checklistItems(in: note.content)
    }

    private var tables: [NoteTableBlock] {
        NoteMarkdownHelper.extractTables(from: note.content)
    }

    private var collapsibles: [NoteCollapsibleSection] {
        NoteMarkdownHelper.extractCollapsibleSections(from: note.content)
    }

    private var wikiLinks: [String] {
        NoteMarkdownHelper.extractWikiLinks(from: note.content)
    }

    private var urls: [URL] {
        NoteMarkdownHelper.extractURLs(from: note.content)
    }

    private var backlinks: [NoteItem] {
        let titleLower = note.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !titleLower.isEmpty else { return [] }
        return allNotes.filter { other in
            guard other.id != note.id, !other.isTrashed else { return false }
            return NoteMarkdownHelper.extractWikiLinks(from: other.content)
                .contains { $0.lowercased() == titleLower }
        }
    }

    private var hasAnyBlocks: Bool {
        !checklists.isEmpty || !tables.isEmpty || !collapsibles.isEmpty || !attachments.isEmpty || !urls.isEmpty || !wikiLinks.isEmpty || !backlinks.isEmpty
    }

    var body: some View {
        if hasAnyBlocks {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. Interactive Checklists
                    if !checklists.isEmpty {
                        let done = checklists.filter(\.isChecked).count
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label("Lista de verificación (\(done)/\(checklists.count))", systemImage: "checklist")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .monospacedDigit()
                                Spacer()
                                if done > 0 && done < checklists.count {
                                    Button("Mover completados abajo") {
                                        onMoveCompletedChecklists()
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.primaryBlue)
                                }
                            }
                            ForEach(checklists) { item in
                                HStack(spacing: 8) {
                                    Button {
                                        onToggleChecklistLine(item.lineIndex)
                                    } label: {
                                        Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 14))
                                            .foregroundStyle(item.isChecked ? Color(red: 0.204, green: 0.827, blue: 0.600) : OrganizaTheme.textSecondary)
                                    }
                                    .buttonStyle(.plain)

                                    Text(item.text.isEmpty ? "Elemento sin texto" : item.text)
                                        .font(.system(size: 12.5))
                                        .strikethrough(item.isChecked)
                                        .foregroundStyle(item.isChecked ? OrganizaTheme.textSecondary : OrganizaTheme.textPrimary)
                                        .lineLimit(1)

                                    Spacer()

                                    if !item.text.trimmingCharacters(in: .whitespaces).isEmpty {
                                        Button {
                                            onSendLineToTask(item.text)
                                        } label: {
                                            Image(systemName: "arrow.up.right.square")
                                                .font(.system(size: 11))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                        }
                                        .buttonStyle(.plain)
                                        .help("Convertir en tarea de Organiza")
                                    }
                                }
                                .padding(.leading, CGFloat(item.indentLevel * 14))
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.surfaceBg))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(OrganizaTheme.border, lineWidth: 1))
                    }

                    // 2. Interactive Tables
                    if !tables.isEmpty {
                        ForEach(tables) { table in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label("Tabla (\(table.headers.count) cols · \(table.rows.count) filas)", systemImage: "tablecells")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                        .monospacedDigit()
                                    Spacer()
                                    Button("Editar tabla") {
                                        editingTable = table
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.primaryBlue)
                                }

                                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                                    GridRow {
                                        ForEach(Array(table.headers.enumerated()), id: \.offset) { _, head in
                                            Text(head)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(OrganizaTheme.textPrimary)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                    Divider().overlay(OrganizaTheme.border)
                                    ForEach(Array(table.rows.prefix(6).enumerated()), id: \.offset) { _, row in
                                        GridRow {
                                            ForEach(0..<table.headers.count, id: \.self) { col in
                                                Text(col < row.count ? row[col] : "")
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.surfaceBg))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(OrganizaTheme.border, lineWidth: 1))
                        }
                    }

                    // 3. Collapsible Sections
                    if !collapsibles.isEmpty {
                        ForEach(collapsibles) { sec in
                            let isOpen = expandedSections.contains(sec.id)
                            VStack(alignment: .leading, spacing: 6) {
                                Button {
                                    if isOpen {
                                        expandedSections.remove(sec.id)
                                    } else {
                                        expandedSections.insert(sec.id)
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                        Text(sec.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if isOpen && !sec.body.isEmpty {
                                    Text(sec.body)
                                        .font(.system(size: 12))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                        .textSelection(.enabled)
                                        .padding(.leading, 16)
                                }
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.surfaceBg))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(OrganizaTheme.border, lineWidth: 1))
                        }
                    }

                    // 4. Attachments (Images & Files)
                    if !attachments.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Adjuntos locales (\(attachments.count))", systemImage: "paperclip")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .monospacedDigit()
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(attachments) { att in
                                        HStack(spacing: 8) {
                                            if att.isImage, let nsImg = NSImage(contentsOf: att.url) {
                                                Image(nsImage: nsImg)
                                                    .resizable()
                                                    .scaledToFill()
                                                    .frame(width: 44, height: 44)
                                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                            } else {
                                                Image(systemName: "doc.fill")
                                                    .font(.system(size: 18))
                                                    .foregroundStyle(OrganizaTheme.primaryBlue)
                                                    .frame(width: 44, height: 44)
                                                    .background(RoundedRectangle(cornerRadius: 6).fill(OrganizaTheme.elevatedBg))
                                            }

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(att.fileName)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                                    .lineLimit(1)
                                                    .frame(maxWidth: 130, alignment: .leading)
                                                Text(ByteCountFormatter.string(fromByteCount: att.byteSize, countStyle: .file))
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                                    .monospacedDigit()
                                            }

                                            Button {
                                                NSWorkspace.shared.open(att.url)
                                            } label: {
                                                Image(systemName: "arrow.up.forward.app")
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                            }
                                            .buttonStyle(.plain)
                                            .help("Abrir adjunto")

                                            Button {
                                                onDeleteAttachment(att)
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 10.5))
                                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                            }
                                            .buttonStyle(.plain)
                                            .help("Eliminar adjunto")
                                        }
                                        .padding(8)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(OrganizaTheme.surfaceBg))
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(OrganizaTheme.border, lineWidth: 1))
                                    }
                                }
                            }
                        }
                    }

                    // 5. URL Link Previews & Wiki Links / Backlinks
                    if !urls.isEmpty || !wikiLinks.isEmpty || !backlinks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            if !urls.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(urls, id: \.absoluteString) { url in
                                            Button {
                                                NSWorkspace.shared.open(url)
                                            } label: {
                                                HStack(spacing: 7) {
                                                    Image(systemName: "globe")
                                                        .font(.system(size: 11.5))
                                                        .foregroundStyle(OrganizaTheme.primaryBlue)
                                                    VStack(alignment: .leading, spacing: 1) {
                                                        Text(url.host ?? url.absoluteString)
                                                            .font(.system(size: 11.5, weight: .medium))
                                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                                            .lineLimit(1)
                                                        Text(url.absoluteString)
                                                            .font(.system(size: 10))
                                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                                            .lineLimit(1)
                                                    }
                                                    .frame(maxWidth: 200, alignment: .leading)
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 7)
                                                .background(RoundedRectangle(cornerRadius: 7).fill(OrganizaTheme.surfaceBg))
                                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(OrganizaTheme.border, lineWidth: 1))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            if !wikiLinks.isEmpty || !backlinks.isEmpty {
                                HStack(spacing: 12) {
                                    if !wikiLinks.isEmpty {
                                        HStack(spacing: 6) {
                                            Text("Enlaces:")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                            ForEach(wikiLinks, id: \.self) { linkTitle in
                                                Button("[[\(linkTitle)]]") {
                                                    onOpenWikiNote(linkTitle)
                                                }
                                                .buttonStyle(.plain)
                                                .font(.system(size: 11.5, weight: .medium))
                                                .foregroundStyle(OrganizaTheme.primaryBlue)
                                            }
                                        }
                                    }
                                    if !backlinks.isEmpty {
                                        HStack(spacing: 6) {
                                            Text("Citada en:")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                            ForEach(backlinks) { ref in
                                                Button(ref.title.isEmpty ? "Sin título" : ref.title) {
                                                    onOpenWikiNote(ref.title)
                                                }
                                                .buttonStyle(.plain)
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .frame(maxHeight: 220)
            .background(OrganizaTheme.canvasBg)
            .overlay(alignment: .top) {
                Rectangle().fill(OrganizaTheme.border).frame(height: 1)
            }
            .sheet(item: $editingTable) { block in
                NoteTableEditorSheet(initialTable: block) { updated in
                    onSaveTable(updated)
                }
            }
        }
    }
}

// MARK: - Visual Table Editor Sheet

struct NoteTableEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var headers: [String]
    @State private var rows: [[String]]
    let startLine: Int
    let endLine: Int
    var onSave: (NoteTableBlock) -> Void

    init(initialTable: NoteTableBlock, onSave: @escaping (NoteTableBlock) -> Void) {
        self.startLine = initialTable.startLine
        self.endLine = initialTable.endLine
        let colCount = max(initialTable.headers.count, initialTable.rows.map(\.count).max() ?? 0, 2)
        let normHeaders = (0..<colCount).map { $0 < initialTable.headers.count ? initialTable.headers[$0] : "Col \($0 + 1)" }
        let normRows = initialTable.rows.map { r in
            (0..<colCount).map { $0 < r.count ? r[$0] : "" }
        }
        _headers = State(initialValue: normHeaders)
        _rows = State(initialValue: normRows.isEmpty ? [Array(repeating: "", count: colCount)] : normRows)
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Editar tabla")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                Spacer()
                Button("+ Columna") {
                    headers.append("Col \(headers.count + 1)")
                    for i in rows.indices { rows[i].append("") }
                }
                .buttonStyle(.bordered)
                Button("+ Fila") {
                    rows.append(Array(repeating: "", count: headers.count))
                }
                .buttonStyle(.bordered)
            }

            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        ForEach(headers.indices, id: \.self) { col in
                            TextField("Encabezado", text: $headers[col])
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12, weight: .semibold))
                                .frame(width: 130)
                        }
                    }
                    Divider()
                    ForEach(rows.indices, id: \.self) { r in
                        HStack(spacing: 6) {
                            ForEach(headers.indices, id: \.self) { col in
                                TextField("", text: Binding(
                                    get: { col < rows[r].count ? rows[r][col] : "" },
                                    set: { val in
                                        while rows[r].count <= col { rows[r].append("") }
                                        rows[r][col] = val
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 12))
                                .frame(width: 130)
                            }
                            if rows.count > 1 {
                                Button {
                                    rows.remove(at: r)
                                } label: {
                                    Image(systemName: "minus.circle")
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .frame(minHeight: 200, maxHeight: 340)

            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                    .buttonStyle(.bordered)
                Button("Aplicar a la nota") {
                    onSave(NoteTableBlock(id: startLine, startLine: startLine, endLine: endLine, headers: headers, rows: rows))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
            }
        }
        .padding(22)
        .frame(width: 560)
        .background(OrganizaTheme.surfaceBg)
    }
}

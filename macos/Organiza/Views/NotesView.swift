import SwiftUI

struct NotesView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var selectedNoteId: String?
    @State private var searchText = ""

    private var filteredNotes: [NoteItem] {
        store.sortedNotes.filter { note in
            searchText.isEmpty ||
                note.title.localizedCaseInsensitiveContains(searchText) ||
                note.content.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var selectedNote: NoteItem? {
        guard let id = selectedNoteId else { return nil }
        return store.notes.first(where: { $0.id == id })
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar Pane
            VStack(spacing: 0) {
                HStack {
                    Text("Notas")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Spacer()
                    Button {
                        let created = store.createNote()
                        selectedNoteId = created.id
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Nueva")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(OrganizaTheme.primaryBlue)
                        )
                        .foregroundStyle(.white)
                        .contentShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help("Crear nueva nota")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    TextField("Buscar notas...", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(OrganizaTheme.canvasBg.opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(OrganizaTheme.border, lineWidth: 1)
                )
                .padding(12)

                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                if filteredNotes.isEmpty {
                    VStack(spacing: 8) {
                        Text("Sin notas")
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(filteredNotes) { note in
                                let isSelected = selectedNoteId == note.id
                                Button {
                                    selectedNoteId = note.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            if note.isPinned {
                                                Image(systemName: "pin.fill")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(Color(red: 1.0, green: 0.624, blue: 0.039))
                                            }
                                            Text(note.title.isEmpty ? "Sin título" : note.title)
                                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                                .foregroundStyle(OrganizaTheme.textPrimary)
                                                .lineLimit(1)
                                        }
                                        Text(note.content.isEmpty ? "Nota vacía" : note.content)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(OrganizaTheme.textSecondary)
                                            .lineLimit(2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSelected ? Color.white.opacity(0.11) : Color.clear)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                    }
                }
            }
            .frame(width: 265)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(width: 1)

            // Right Editor Pane
            if let note = selectedNote {
                let noteId = note.id
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        TextField(
                            "Título de la nota",
                            text: Binding(
                                get: { store.notes.first(where: { $0.id == noteId })?.title ?? note.title },
                                set: { newVal in
                                    guard var updated = store.notes.first(where: { $0.id == noteId }) else { return }
                                    updated.title = newVal
                                    store.updateNote(updated)
                                }
                            )
                        )
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .textFieldStyle(.plain)

                        Button {
                            guard var updated = store.notes.first(where: { $0.id == noteId }) else { return }
                            updated.isPinned.toggle()
                            store.updateNote(updated)
                        } label: {
                            Image(systemName: note.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 13))
                                .foregroundStyle(note.isPinned ? Color(red: 0.984, green: 0.749, blue: 0.141) : OrganizaTheme.textSecondary)
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(note.isPinned ? Color.orange.opacity(0.15) : Color.clear)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help(note.isPinned ? "Desfijar nota" : "Fijar nota")

                        Button {
                            let idToDelete = note.id
                            selectedNoteId = nil
                            store.deleteNote(idToDelete)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Eliminar nota")
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)

                    Rectangle()
                        .fill(OrganizaTheme.border)
                        .frame(height: 1)

                    TextEditor(
                        text: Binding(
                            get: { store.notes.first(where: { $0.id == noteId })?.content ?? note.content },
                            set: { newVal in
                                guard var updated = store.notes.first(where: { $0.id == noteId }) else { return }
                                updated.content = newVal
                                store.updateNote(updated)
                            }
                        )
                    )
                    .font(.system(size: 14))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(20)
                    .background(OrganizaTheme.canvasBg)
                }
                .background(OrganizaTheme.canvasBg)
            } else {
                VStack(spacing: 12) {
                    Text("Selecciona o crea una nota")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Button {
                        let created = store.createNote()
                        selectedNoteId = created.id
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Nueva nota")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(OrganizaTheme.primaryBlue)
                        )
                        .foregroundStyle(.white)
                        .contentShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)
            }
        }
        .onAppear {
            if selectedNoteId == nil {
                selectedNoteId = store.sortedNotes.first?.id
            }
        }
    }
}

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

    private var selectedNoteIndex: Int? {
        guard let id = selectedNoteId else { return nil }
        return store.notes.firstIndex(where: { $0.id == id })
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                HStack {
                    Text("Notas")
                        .font(.title3.weight(.semibold))
                    Spacer()
                    Button {
                        let created = store.createNote()
                        selectedNoteId = created.id
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .buttonStyle(.borderless)
                    .help("Crear nueva nota")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Buscar notas...", text: $searchText)
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(nsColor: .controlBackgroundColor))

                Divider()

                if filteredNotes.isEmpty {
                    ContentUnavailableView(
                        "Sin notas",
                        systemImage: "note.text",
                        description: Text("Crea una nota nueva con el botón superior.")
                    )
                } else {
                    List(filteredNotes, selection: $selectedNoteId) { note in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if note.isPinned {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.orange)
                                }
                                Text(note.title.isEmpty ? "Sin título" : note.title)
                                    .font(.headline)
                                    .lineLimit(1)
                            }
                            Text(note.content.isEmpty ? "Nota vacía" : note.content)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            Text(note.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                        .tag(note.id)
                    }
                    .listStyle(.inset)
                }
            }
            .frame(minWidth: 250, idealWidth: 280, maxWidth: 340)

            if let index = selectedNoteIndex {
                let note = store.notes[index]
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        TextField(
                            "Título de la nota",
                            text: Binding(
                                get: { store.notes[index].title },
                                set: { newVal in
                                    var updated = store.notes[index]
                                    updated.title = newVal
                                    store.updateNote(updated)
                                }
                            )
                        )
                        .font(.title2.weight(.semibold))
                        .textFieldStyle(.plain)

                        Button {
                            var updated = store.notes[index]
                            updated.isPinned.toggle()
                            store.updateNote(updated)
                        } label: {
                            Image(systemName: note.isPinned ? "pin.fill" : "pin")
                                .foregroundStyle(note.isPinned ? .orange : .secondary)
                        }
                        .buttonStyle(.borderless)
                        .help(note.isPinned ? "Desfijar nota" : "Fijar nota")

                        Button(role: .destructive) {
                            let idToDelete = note.id
                            selectedNoteId = nil
                            store.deleteNote(idToDelete)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                        .help("Eliminar nota")
                    }
                    .padding(18)

                    Divider()

                    TextEditor(
                        text: Binding(
                            get: { store.notes[index].content },
                            set: { newVal in
                                var updated = store.notes[index]
                                updated.content = newVal
                                store.updateNote(updated)
                            }
                        )
                    )
                    .font(.body)
                    .padding(16)
                }
            } else {
                ContentUnavailableView(
                    "Selecciona una nota",
                    systemImage: "doc.text",
                    description: Text("Elige una nota de la lista o crea una nueva.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if selectedNoteId == nil {
                selectedNoteId = store.sortedNotes.first?.id
            }
        }
    }
}

import SwiftUI

struct StandaloneNoteWindowView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss
    let noteId: String

    @State private var sidebarDummy = false
    @State private var currentNoteId: String

    init(noteId: String) {
        self.noteId = noteId
        _currentNoteId = State(initialValue: noteId)
    }

    private var note: NoteItem? {
        store.notes.first(where: { $0.id == currentNoteId })
    }

    var body: some View {
        Group {
            if let note {
                NoteDetailEditorPane(
                    note: note,
                    isStandaloneWindow: true,
                    showSidebarToggle: false,
                    isFoldersSidebarVisible: $sidebarDummy,
                    onSelectNoteId: { nextId in
                        currentNoteId = nextId
                    },
                    onDeletedOrTrashed: {
                        dismiss()
                    }
                )
            } else {
                VStack(spacing: 10) {
                    Text("Nota no disponible")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Button("Cerrar ventana") {
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)
            }
        }
        .background(OrganizaTheme.canvasBg)
    }
}

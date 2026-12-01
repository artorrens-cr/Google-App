import SwiftUI

struct NotesPopoverView: View {
    @EnvironmentObject private var store: WorkspaceStore

    @State private var filterMode: NoteFilterMode = .activeChat
    @State private var draftText: String = ""
    @State private var draftContact: String = ""
    @State private var draftScope: QuickReplyScope = .all
    @State private var hasReminder: Bool = false
    @State private var draftReminderDate: Date = Date().addingTimeInterval(3600)
    @State private var editingNoteId: String? = nil

    private enum NoteFilterMode: String, CaseIterable {
        case activeChat = "Actual"
        case account = "Cuenta"
        case all = "Todas"
    }

    private var activeChatTitle: String {
        store.activeChatTitleForSelectedTab.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredNotes: [WorkspaceNote] {
        let currentChat = activeChatTitle.lowercased()
        return store.notes.filter { note in
            switch filterMode {
            case .activeChat:
                if !currentChat.isEmpty {
                    let contact = note.contactName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    return contact == currentChat || (!contact.isEmpty && (contact.contains(currentChat) || currentChat.contains(contact)))
                }
                return note.scope.applies(to: store.selectedTab)
            case .account:
                return note.scope.applies(to: store.selectedTab)
            case .all:
                return true
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "note.text")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.831, blue: 0.231))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Notas y recordatorios")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Text(store.isCloudConnected ? "Sincronizado · ⌘⇧L" : "Local · Conecta Firebase para sincronizar")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Spacer()

                if store.isCloudConnected {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(OrganizaTheme.whatsappGreen)
                            .frame(width: 6, height: 6)
                        Text("En la nube")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Quick Composer
            VStack(alignment: .leading, spacing: 8) {
                TextField(
                    activeChatTitle.isEmpty
                        ? "Escribe una nota o recordatorio…"
                        : "Nota sobre \(activeChatTitle)…",
                    text: $draftText,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .lineLimit(1...3)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(OrganizaTheme.canvasBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
                )

                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "person.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        TextField("Contacto (opcional)", text: $draftContact)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11.5))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(OrganizaTheme.canvasBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(OrganizaTheme.border, lineWidth: 1)
                    )

                    Picker("Cuenta", selection: $draftScope) {
                        ForEach(QuickReplyScope.allCases) { scope in
                            Text(scope.displayName(using: store.settings)).tag(scope)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 126)
                }

                HStack(spacing: 8) {
                    Toggle(isOn: $hasReminder) {
                        HStack(spacing: 4) {
                            Image(systemName: "alarm.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(hasReminder ? Color(red: 1.0, green: 0.831, blue: 0.231) : OrganizaTheme.textSecondary)
                            Text("Recordar")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                        }
                    }
                    .toggleStyle(.checkbox)

                    if hasReminder {
                        DatePicker(
                            "",
                            selection: $draftReminderDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .controlSize(.small)
                    }

                    Spacer()

                    if editingNoteId != nil {
                        Button("Cancelar") {
                            resetComposer()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button(editingNoteId == nil ? "Guardar" : "Actualizar") {
                        saveComposer()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 1.0, green: 0.831, blue: 0.231))
                    .controlSize(.small)
                    .disabled(draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.02))

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Filter Bar
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    ForEach(NoteFilterMode.allCases, id: \.rawValue) { mode in
                        let selected = filterMode == mode
                        Button {
                            filterMode = mode
                        } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(selected ? Color.white.opacity(0.14) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(OrganizaTheme.canvasBg)
                )

                Spacer()

                if !activeChatTitle.isEmpty {
                    Text(activeChatTitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            // Notes List
            if filteredNotes.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "note.text")
                        .font(.system(size: 24))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.6))
                    Text(filterMode == .activeChat && !activeChatTitle.isEmpty ? "Sin notas para \(activeChatTitle)" : "Sin notas guardadas")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Guarda seguimientos o recordatorios y sincronízalos entre tus Macs.")
                        .font(.system(size: 11))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 260)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(18)
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(filteredNotes) { note in
                            NoteRowView(
                                note: note,
                                scopeLabel: note.scope.displayName(using: store.settings),
                                onToggleDone: {
                                    store.toggleNoteDone(note)
                                },
                                onJumpToChat: {
                                    store.jumpToNoteChat(note)
                                },
                                onEdit: {
                                    beginEdit(note)
                                },
                                onDelete: {
                                    if editingNoteId == note.id {
                                        resetComposer()
                                    }
                                    store.deleteNote(id: note.id)
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
            }
        }
        .frame(width: 410, height: 470)
        .background(OrganizaTheme.surfaceBg)
        .onAppear {
            store.refreshActiveChatTitle()
            resetComposer()
        }
        .onChange(of: store.activeChatTitleForSelectedTab) { _, newTitle in
            if editingNoteId == nil && draftContact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !newTitle.isEmpty {
                draftContact = newTitle
            }
        }
    }

    private func defaultScopeForSelectedTab() -> QuickReplyScope {
        switch store.selectedTab {
        case .whatsapp1: return .whatsapp1
        case .whatsapp2: return .whatsapp2
        case .whatsapp3: return .whatsapp3
        }
    }

    private func resetComposer() {
        editingNoteId = nil
        draftText = ""
        draftContact = activeChatTitle
        draftScope = defaultScopeForSelectedTab()
        hasReminder = false
        draftReminderDate = Date().addingTimeInterval(3600)
    }

    private func beginEdit(_ note: WorkspaceNote) {
        editingNoteId = note.id
        draftText = note.text
        draftContact = note.contactName
        draftScope = note.scope
        if let reminderAt = note.reminderAt {
            hasReminder = true
            draftReminderDate = reminderAt
        } else {
            hasReminder = false
            draftReminderDate = Date().addingTimeInterval(3600)
        }
    }

    private func saveComposer() {
        let text = String(draftText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard !text.isEmpty else { return }
        let contactName = String(draftContact.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        let reminderAt: Date? = hasReminder ? draftReminderDate : nil

        let existing = editingNoteId.flatMap { id in store.notes.first(where: { $0.id == id }) }
        let reminderChanged = existing?.reminderAt != reminderAt
        let fired = reminderAt != nil ? (reminderChanged ? false : (existing?.reminderFired ?? false)) : false

        let note = WorkspaceNote(
            id: editingNoteId ?? "note_\(Int(Date().timeIntervalSince1970 * 1000))",
            text: text,
            contactName: contactName,
            scope: draftScope,
            isDone: existing?.isDone ?? false,
            reminderAt: reminderAt,
            reminderFired: fired,
            updatedAt: Date()
        )
        store.saveNote(note)
        resetComposer()
    }
}

private struct NoteRowView: View {
    let note: WorkspaceNote
    let scopeLabel: String
    let onToggleDone: () -> Void
    let onJumpToChat: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.dateFormat = "d MMM, HH:mm"
        return f
    }()

    private var isDue: Bool {
        guard !note.isDone, let reminderAt = note.reminderAt else { return false }
        return reminderAt <= Date()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Button(action: onToggleDone) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            note.isDone ? OrganizaTheme.whatsappGreen : Color.white.opacity(0.28),
                            lineWidth: 1.4
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(note.isDone ? OrganizaTheme.whatsappGreen : Color.clear)
                        )
                        .frame(width: 16, height: 16)

                    if note.isDone {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(red: 0.04, green: 0.12, blue: 0.07))
                    }
                }
                .padding(.top, 2)
            }
            .buttonStyle(.plain)
            .help(note.isDone ? "Marcar como pendiente" : "Completar nota")

            VStack(alignment: .leading, spacing: 5) {
                Text(note.text)
                    .font(.system(size: 12))
                    .foregroundStyle(note.isDone ? OrganizaTheme.textSecondary : OrganizaTheme.textPrimary)
                    .strikethrough(note.isDone, color: OrganizaTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    if !note.contactName.isEmpty {
                        Button(action: onJumpToChat) {
                            HStack(spacing: 3.5) {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(OrganizaTheme.primaryBlue)
                                Text(note.contactName)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Ir al chat de \(note.contactName)")
                    }

                    Text(scopeLabel)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                        )

                    if let reminderAt = note.reminderAt {
                        HStack(spacing: 3) {
                            Image(systemName: "alarm.fill")
                                .font(.system(size: 8.5))
                            Text(Self.dateFormatter.string(from: reminderAt))
                                .font(.system(size: 9.5, weight: isDue ? .semibold : .medium))
                        }
                        .foregroundStyle(
                            isDue
                                ? Color(red: 1.0, green: 0.831, blue: 0.231)
                                : OrganizaTheme.textSecondary
                        )
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(
                                    isDue
                                        ? Color(red: 1.0, green: 0.831, blue: 0.231).opacity(0.16)
                                        : Color.white.opacity(0.06)
                                )
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 2) {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Editar nota")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Eliminar nota")
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? OrganizaTheme.elevatedBg : OrganizaTheme.canvasBg.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isDue ? Color(red: 1.0, green: 0.831, blue: 0.231).opacity(0.45) : OrganizaTheme.border,
                    lineWidth: 1
                )
        )
        .opacity(note.isDone ? 0.65 : 1)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

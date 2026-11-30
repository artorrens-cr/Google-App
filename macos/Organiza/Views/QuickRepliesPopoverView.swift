import SwiftUI

struct QuickRepliesPopoverView: View {
    @EnvironmentObject private var store: WorkspaceStore

    @State private var searchQuery: String = ""
    @State private var scopeFilter: QuickReplyFilter = .activeTab
    @State private var isEditing: Bool = false
    @State private var editingId: String? = nil
    @State private var draftTitle: String = ""
    @State private var draftBody: String = ""
    @State private var draftScope: QuickReplyScope = .all
    @State private var statusBanner: String? = nil

    private enum QuickReplyFilter {
        case activeTab
        case all
    }

    private var filteredReplies: [QuickReplyTemplate] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.quickReplies.filter { reply in
            if scopeFilter == .activeTab && !reply.scope.applies(to: store.selectedTab) {
                return false
            }
            guard !q.isEmpty else { return true }
            return reply.title.lowercased().contains(q) || reply.body.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color(red: 1.0, green: 0.702, blue: 0.251))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Respuestas rápidas")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Text(store.isCloudConnected ? "Sincronizadas con Firebase · ⌘⇧R" : "Locales · Conecta Firebase para sincronizar")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Spacer()

                if !isEditing {
                    Button {
                        startNew()
                    } label: {
                        Label("Nueva", systemImage: "plus")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.whatsappGreen)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if isEditing {
                editorForm
            } else {
                listContent
            }
        }
        .frame(width: 400, height: 440)
        .background(OrganizaTheme.surfaceBg)
    }

    private var editorForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Título")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                TextField("Ej. Datos bancarios", text: $draftTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OrganizaTheme.canvasBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Cuenta")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                Picker("Cuenta", selection: $draftScope) {
                    ForEach(QuickReplyScope.allCases) { scope in
                        Text(scope.displayName(using: store.settings)).tag(scope)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Texto de la plantilla")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                TextEditor(text: $draftBody)
                    .font(.system(size: 12.5))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OrganizaTheme.canvasBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
                    )
            }

            HStack {
                Button("Cancelar") {
                    isEditing = false
                    editingId = nil
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Guardar plantilla") {
                    saveDraft()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 1.0, green: 0.702, blue: 0.251))
                .disabled(
                    draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                    draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
        }
        .padding(14)
    }

    private var listContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    TextField("Buscar plantilla…", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(OrganizaTheme.canvasBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(OrganizaTheme.border, lineWidth: 1)
                )

                HStack(spacing: 2) {
                    filterButton(title: store.label(for: store.selectedTab), filter: .activeTab)
                    filterButton(title: "Todas", filter: .all)
                }
                .padding(2)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(OrganizaTheme.canvasBg)
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            if let statusBanner {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.whatsappGreen)
                    Text(statusBanner)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(OrganizaTheme.whatsappGreen.opacity(0.12))
            }

            if filteredReplies.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bolt.slash")
                        .font(.system(size: 24))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.65))
                    Text("Sin plantillas disponibles")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Crea una respuesta rápida para insertarla con un clic en el chat activo.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 260)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(filteredReplies) { reply in
                            QuickReplyRowView(
                                reply: reply,
                                scopeLabel: reply.scope.displayName(using: store.settings),
                                onInsert: {
                                    insert(reply)
                                },
                                onEdit: {
                                    startEdit(reply)
                                },
                                onDelete: {
                                    store.deleteQuickReply(id: reply.id)
                                }
                            )
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    private func filterButton(title: String, filter: QuickReplyFilter) -> some View {
        let selected = scopeFilter == filter
        return Button {
            scopeFilter = filter
        } label: {
            Text(title)
                .font(.system(size: 11, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? Color.white.opacity(0.14) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func startNew() {
        editingId = nil
        draftTitle = ""
        draftBody = ""
        draftScope = .all
        isEditing = true
    }

    private func startEdit(_ item: QuickReplyTemplate) {
        editingId = item.id
        draftTitle = item.title
        draftBody = item.body
        draftScope = item.scope
        isEditing = true
    }

    private func saveDraft() {
        let title = String(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        let body = String(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        guard !title.isEmpty, !body.isEmpty else { return }

        let template = QuickReplyTemplate(
            id: editingId ?? "qr_\(Int(Date().timeIntervalSince1970 * 1000))",
            title: title,
            body: body,
            scope: draftScope,
            updatedAt: Date()
        )
        store.saveQuickReply(template)
        isEditing = false
        editingId = nil
    }

    private func insert(_ reply: QuickReplyTemplate) {
        store.insertQuickReply(reply) { inserted in
            if inserted {
                store.showingQuickRepliesPopover = false
            } else {
                statusBanner = "Copiado al portapapeles (abre un chat para pegar)"
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                    if statusBanner?.contains("Copiado") == true {
                        statusBanner = nil
                    }
                }
            }
        }
    }
}

private struct QuickReplyRowView: View {
    let reply: QuickReplyTemplate
    let scopeLabel: String
    let onInsert: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(reply.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)

                Text(scopeLabel)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )

                Spacer()

                HStack(spacing: 4) {
                    Button(action: onInsert) {
                        Text("Insertar")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(OrganizaTheme.whatsappGreen.opacity(0.85))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Insertar en el chat abierto")

                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Editar plantilla")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Eliminar plantilla")
                }
            }

            Text(reply.body)
                .font(.system(size: 11.5))
                .foregroundStyle(OrganizaTheme.textSecondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? OrganizaTheme.elevatedBg : OrganizaTheme.canvasBg.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(OrganizaTheme.border, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onTapGesture(perform: onInsert)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

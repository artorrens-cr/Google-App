import SwiftUI
import AppKit

private enum GlobalSearchFilter: Hashable {
    case all
    case tab(SidebarTab)
}

private enum GlobalSearchItem: Identifiable {
    case chat(GlobalChatSearchHit)
    case note(WorkspaceNote)
    case reply(QuickReplyTemplate)
    case download(DownloadHistoryItem)

    var id: String {
        switch self {
        case .chat(let h): return "chat_\(h.id)"
        case .note(let n): return "note_\(n.id)"
        case .reply(let r): return "qr_\(r.id)"
        case .download(let d): return "dl_\(d.id)"
        }
    }
}

struct GlobalSearchPopoverView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var query: String = ""
    @State private var filter: GlobalSearchFilter = .all
    @State private var copiedId: String? = nil
    @FocusState private var searchFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingItems: [GlobalSearchItem] {
        let q = trimmedQuery.lowercased()
        var items: [GlobalSearchItem] = []

        // 1. Live chats across all 3 accounts
        let tabsToScan: [SidebarTab] = {
            switch filter {
            case .all: return SidebarTab.mainBarTabs
            case .tab(let t): return [t]
            }
        }()

        for tab in tabsToScan {
            let chats = store.cachedChatsByTab[tab] ?? []
            for chat in chats {
                if q.isEmpty ||
                    chat.chatTitle.lowercased().contains(q) ||
                    chat.snippet.lowercased().contains(q) {
                    items.append(.chat(chat))
                }
            }
        }

        // 2. Synced notes
        for note in store.notes {
            if case .tab(let t) = filter, note.scope != .all && !note.scope.applies(to: t) {
                continue
            }
            if q.isEmpty ||
                note.text.lowercased().contains(q) ||
                note.contactName.lowercased().contains(q) {
                items.append(.note(note))
            }
        }

        // 3. Quick replies
        for reply in store.quickReplies {
            if case .tab(let t) = filter, reply.scope != .all && !reply.scope.applies(to: t) {
                continue
            }
            if q.isEmpty ||
                reply.title.lowercased().contains(q) ||
                reply.body.lowercased().contains(q) {
                items.append(.reply(reply))
            }
        }

        // 4. Downloads & PDFs
        for dl in store.downloadHistory {
            if case .tab(let t) = filter, dl.tab != t {
                continue
            }
            if q.isEmpty || dl.filename.lowercased().contains(q) {
                items.append(.download(dl))
            }
        }

        return Array(items.prefix(36))
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search Bar
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.353, green: 0.784, blue: 0.980))

                TextField("Buscar chats en las 3 cuentas, notas, PDFs…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .focused($searchFocused)
                    .onSubmit {
                        if let first = matchingItems.first {
                            activate(first)
                        } else if !trimmedQuery.isEmpty {
                            let targetTab: SidebarTab = {
                                if case .tab(let t) = filter { return t }
                                return store.selectedTab
                            }()
                            store.jumpToChatResult(tab: targetTab, chatTitle: trimmedQuery)
                        }
                    }

                if store.isRefreshingGlobalChats {
                    ProgressView()
                        .scaleEffect(0.55)
                        .frame(width: 16, height: 16)
                } else {
                    Button {
                        store.refreshGlobalSearchChats()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Actualizar chats visibles")
                }

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Account Scope Filter Bar
            HStack(spacing: 6) {
                filterButton(title: "Todas", dotColor: nil, value: .all)
                ForEach(SidebarTab.mainBarTabs) { tab in
                    filterButton(
                        title: store.label(for: tab),
                        dotColor: store.accountColor(for: tab).accentColor,
                        value: .tab(tab)
                    )
                }
                Spacer()
                Text("\(matchingItems.count)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(OrganizaTheme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.02))

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Results
            if matchingItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 24))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.6))
                    Text(trimmedQuery.isEmpty ? "Cargando chats de tus cuentas…" : "Sin coincidencias visibles para \"\(trimmedQuery)\"")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    if !trimmedQuery.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(SidebarTab.mainBarTabs) { tab in
                                Button {
                                    store.jumpToChatResult(tab: tab, chatTitle: trimmedQuery)
                                } label: {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(store.accountColor(for: tab).accentColor)
                                            .frame(width: 6, height: 6)
                                        Text("Buscar en \(store.label(for: tab))")
                                            .font(.system(size: 11, weight: .medium))
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(matchingItems) { item in
                            resultRow(item)
                        }
                    }
                    .padding(8)
                }
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            HStack {
                Text("Enter abre el primer resultado · ⌘⇧K")
                    .font(.system(size: 10.5))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .frame(width: 450, height: 470)
        .background(OrganizaTheme.surfaceBg)
        .onAppear {
            store.refreshGlobalSearchChats()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                searchFocused = true
            }
        }
    }

    @ViewBuilder
    private func filterButton(title: String, dotColor: Color?, value: GlobalSearchFilter) -> some View {
        let selected = filter == value
        Button {
            filter = value
        } label: {
            HStack(spacing: 5) {
                if let dotColor {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.14) : Color.white.opacity(0.04))
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func resultRow(_ item: GlobalSearchItem) -> some View {
        switch item {
        case .chat(let hit):
            GlobalSearchRowButton(
                dotColor: store.accountColor(for: hit.tab).accentColor,
                iconName: "bubble.left.and.bubble.right.fill",
                iconColor: store.accountColor(for: hit.tab).accentColor,
                title: hit.chatTitle,
                subtitle: hit.snippet.isEmpty ? store.label(for: hit.tab) : hit.snippet,
                accountLabel: store.label(for: hit.tab),
                trailingText: hit.timeLabel,
                unreadCount: hit.unreadCount
            ) {
                activate(item)
            }

        case .note(let note):
            let noteColor: Color = {
                switch note.scope {
                case .whatsapp1: return store.accountColor(for: .whatsapp1).accentColor
                case .whatsapp2: return store.accountColor(for: .whatsapp2).accentColor
                case .whatsapp3: return store.accountColor(for: .whatsapp3).accentColor
                case .all: return Color(red: 1.0, green: 0.831, blue: 0.231)
                }
            }()
            GlobalSearchRowButton(
                dotColor: noteColor,
                iconName: note.isDone ? "checkmark.circle.fill" : "note.text",
                iconColor: Color(red: 1.0, green: 0.831, blue: 0.231),
                title: note.contactName.isEmpty ? "Nota sincronizada" : "\(note.contactName) · Nota",
                subtitle: note.text,
                accountLabel: note.scope.displayName(using: store.settings),
                trailingText: "",
                unreadCount: 0
            ) {
                activate(item)
            }

        case .reply(let reply):
            GlobalSearchRowButton(
                dotColor: Color(red: 1.0, green: 0.702, blue: 0.251),
                iconName: "bolt.fill",
                iconColor: Color(red: 1.0, green: 0.702, blue: 0.251),
                title: reply.title,
                subtitle: reply.body,
                accountLabel: reply.scope.displayName(using: store.settings),
                trailingText: copiedId == item.id ? "Copiada" : "Copiar",
                unreadCount: 0
            ) {
                activate(item)
            }

        case .download(let dl):
            GlobalSearchRowButton(
                dotColor: store.accountColor(for: dl.tab).accentColor,
                iconName: dl.filename.lowercased().hasSuffix(".pdf") ? "doc.richtext.fill" : "arrow.down.doc.fill",
                iconColor: OrganizaTheme.primaryBlue,
                title: dl.filename,
                subtitle: "\(store.label(for: dl.tab)) · \(dl.formattedSize)",
                accountLabel: store.label(for: dl.tab),
                trailingText: dl.fileExists ? "Abrir" : "",
                unreadCount: 0
            ) {
                activate(item)
            }
        }
    }

    private func activate(_ item: GlobalSearchItem) {
        switch item {
        case .chat(let hit):
            store.jumpToChatResult(tab: hit.tab, chatTitle: hit.chatTitle)
        case .note(let note):
            store.showingGlobalSearchPopover = false
            store.jumpToNoteChat(note)
        case .reply(let reply):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(reply.body, forType: .string)
            copiedId = item.id
            store.insertQuickReply(reply)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                copiedId = nil
            }
        case .download(let dl):
            if dl.fileExists {
                NSWorkspace.shared.open(dl.fileURL)
            }
            store.showingGlobalSearchPopover = false
        }
    }
}

private struct GlobalSearchRowButton: View {
    let dotColor: Color
    let iconName: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let accountLabel: String
    let trailingText: String
    let unreadCount: Int
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .frame(width: 28, height: 28)
                    Image(systemName: iconName)
                        .font(.system(size: 12.5))
                        .foregroundStyle(iconColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 3.5) {
                            Circle()
                                .fill(dotColor)
                                .frame(width: 5.5, height: 5.5)
                            Text(accountLabel)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                if unreadCount > 0 {
                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                } else if !trailingText.isEmpty {
                    Text(trailingText)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? Color.white.opacity(0.09) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

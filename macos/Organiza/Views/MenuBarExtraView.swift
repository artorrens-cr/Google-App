import SwiftUI
import AppKit

struct MenuBarExtraView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.openWindow) private var openWindow

    private var pendingNotes: [WorkspaceNote] {
        Array(store.notes.filter { !$0.isDone }.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image("OrganizaMark")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 20, height: 20)

                Text("WhatsApp +")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                if store.totalUnreadCount > 0 {
                    Text("\(store.totalUnreadCount)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                }

                Spacer()

                Button {
                    store.setAllDnd(!store.areAllTabsDnd)
                } label: {
                    Image(systemName: store.areAllTabsDnd ? "bell.slash.fill" : "bell.badge")
                        .font(.system(size: 11.5))
                        .foregroundStyle(store.areAllTabsDnd ? Color(red: 1.0, green: 0.624, blue: 0.039) : OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(store.areAllTabsDnd ? "Activar notificaciones en todas" : "Silenciar todas las cuentas")

                Button {
                    store.togglePrivacyMode()
                } label: {
                    Image(systemName: store.isPrivacyModeEnabled ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(store.isPrivacyModeEnabled ? Color(red: 0.820, green: 0.498, blue: 0.976) : OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(store.isPrivacyModeEnabled ? "Desactivar Modo Privacidad" : "Activar Modo Privacidad (Blur)")

                Button("Abrir app") {
                    store.activateOrOpenMainWindow(openWindow: openWindow)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // 3 WhatsApp Accounts
            VStack(spacing: 4) {
                ForEach(SidebarTab.mainBarTabs) { tab in
                    MenuBarAccountRow(
                        tab: tab,
                        label: store.label(for: tab),
                        colorKey: store.accountColor(for: tab),
                        unreadCount: store.unreadCount(for: tab),
                        isDnd: store.isDnd(for: tab),
                        isSelected: store.selectedTab == tab,
                        isLoaded: store.isTabLoadedInMemory(tab),
                        onToggleDnd: {
                            store.toggleDnd(for: tab)
                        }
                    ) {
                        store.selectTab(tab)
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                    }
                }
            }
            .padding(8)

            // Pending Notes & Reminders quick view
            if !pendingNotes.isEmpty {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Pendientes y recordatorios")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        Spacer()
                        Text("\(store.pendingNotesCount)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 1.0, green: 0.831, blue: 0.231))
                    }
                    .padding(.horizontal, 4)

                    ForEach(pendingNotes) { note in
                        HStack(spacing: 7) {
                            Button {
                                store.toggleNoteDone(note)
                            } label: {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.32), lineWidth: 1.2)
                                    .frame(width: 14, height: 14)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Marcar como completada")

                            Button {
                                store.activateOrOpenMainWindow(openWindow: openWindow)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                                    if !note.contactName.isEmpty {
                                        store.jumpToNoteChat(note)
                                    } else {
                                        store.openNotesModal()
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(note.text)
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(OrganizaTheme.textPrimary)
                                            .lineLimit(1)
                                        if !note.contactName.isEmpty {
                                            Text(note.contactName)
                                                .font(.system(size: 9.5))
                                                .foregroundStyle(OrganizaTheme.textSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3.5)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }

            // Recent Downloads quick list
            if !store.downloadHistory.isEmpty {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Descargas recientes")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .padding(.horizontal, 4)

                    ForEach(store.downloadHistory.prefix(3)) { item in
                        Button {
                            if item.fileExists {
                                NSWorkspace.shared.open(item.fileURL)
                            } else {
                                store.activateOrOpenMainWindow(openWindow: openWindow)
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(store.accountColor(for: item.tab).accentColor)
                                    .frame(width: 6, height: 6)
                                Text(item.filename)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(item.formattedSize)
                                    .font(.system(size: 10))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Quick Actions Grid (Buscar, Transcribir, Nuevo chat, Plantillas, Notas)
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    menuQuickButton(title: "Buscar", symbol: "magnifyingglass", help: "Buscador global (⌘⇧K)") {
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.openGlobalSearchModal()
                        }
                    }

                    menuQuickButton(title: "Audio a texto", symbol: "waveform", help: "Transcribir notas de voz (⌘⇧T)") {
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.openVoiceTranscribeModal()
                        }
                    }
                }

                HStack(spacing: 6) {
                    menuQuickButton(title: "Nuevo chat", symbol: "plus.bubble.fill", help: "Abrir chat sin guardar contacto (⌘⇧N)") {
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.openNewChatModal()
                        }
                    }

                    menuQuickButton(title: "Plantillas", symbol: "bolt.fill", help: "Respuestas rápidas (⌘⇧R)") {
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.openQuickRepliesModal()
                        }
                    }

                    menuQuickButton(title: "Notas", symbol: "note.text", help: "Notas y recordatorios (⌘⇧L)") {
                        store.activateOrOpenMainWindow(openWindow: openWindow)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            store.openNotesModal()
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Footer Actions
            HStack(spacing: 8) {
                Button {
                    store.activateOrOpenMainWindow(openWindow: openWindow)
                } label: {
                    Label("Mostrar ventana", systemImage: "macwindow")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(OrganizaTheme.textSecondary)

                Spacer()

                Button("Salir") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(OrganizaTheme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
        .frame(width: 326)
        .background(OrganizaTheme.surfaceBg)
    }

    @ViewBuilder
    private func menuQuickButton(
        title: String,
        symbol: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct MenuBarAccountRow: View {
    let tab: SidebarTab
    let label: String
    let colorKey: AccountColorKey
    let unreadCount: Int
    let isDnd: Bool
    let isSelected: Bool
    let isLoaded: Bool
    let onToggleDnd: () -> Void
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Button(action: action) {
                HStack(spacing: 10) {
                    BrandTabIcon(tab: tab, isSelected: isSelected, colorKey: colorKey, size: 24)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(colorKey.accentColor)
                                .frame(width: 6.5, height: 6.5)
                            Text(label)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(OrganizaTheme.textPrimary)
                                .lineLimit(1)
                        }

                        Text(isDnd ? "No molestar activo" : (isSelected ? "Abierta en ventana principal" : (isLoaded ? "Activa en segundo plano" : "En espera")))
                            .font(.system(size: 10.5))
                            .foregroundStyle(isDnd ? Color(red: 1.0, green: 0.624, blue: 0.039) : OrganizaTheme.textSecondary)
                    }

                    Spacer()

                    if unreadCount > 0 && !isDnd {
                        Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(red: 1.0, green: 0.231, blue: 0.188)))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleDnd) {
                Image(systemName: isDnd ? "bell.slash.fill" : "bell.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(isDnd ? Color(red: 1.0, green: 0.624, blue: 0.039) : OrganizaTheme.textSecondary.opacity(0.75))
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isDnd ? Color(red: 1.0, green: 0.624, blue: 0.039).opacity(0.14) : Color.clear)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isDnd ? "Activar notificaciones de \(label)" : "Silenciar \(label) (No molestar)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? Color.white.opacity(0.10) : (isSelected ? Color.white.opacity(0.06) : Color.clear))
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

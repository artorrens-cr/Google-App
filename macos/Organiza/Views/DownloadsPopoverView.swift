import SwiftUI
import AppKit

struct DownloadsPopoverView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var selectedFilter: SidebarTab? = nil

    private var filteredItems: [DownloadHistoryItem] {
        guard let selectedFilter else {
            return store.downloadHistory
        }
        return store.downloadHistory.filter { $0.tab == selectedFilter }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(OrganizaTheme.primaryBlue)

                Text("Historial de descargas")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                Spacer()

                if !store.downloadHistory.isEmpty {
                    Button("Limpiar") {
                        store.clearDownloadHistory()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Account filter strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    FilterChip(
                        title: "Todas (\(store.downloadHistory.count))",
                        color: nil,
                        isSelected: selectedFilter == nil
                    ) {
                        selectedFilter = nil
                    }

                    ForEach(SidebarTab.mainBarTabs) { tab in
                        let count = store.downloadHistory.filter { $0.tab == tab }.count
                        FilterChip(
                            title: count > 0 ? "\(store.label(for: tab)) (\(count))" : store.label(for: tab),
                            color: store.accountColor(for: tab).accentColor,
                            isSelected: selectedFilter == tab
                        ) {
                            selectedFilter = (selectedFilter == tab) ? nil : tab
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if filteredItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 26))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.65))
                    Text("Sin descargas recientes")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Los archivos que descargues desde cualquiera de los 3 WhatsApp aparecerán aquí.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 260)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredItems) { item in
                            DownloadRowView(item: item)
                        }
                    }
                    .padding(10)
                }
            }
        }
        .frame(width: 390, height: 420)
        .background(OrganizaTheme.surfaceBg)
    }
}

private struct FilterChip: View {
    let title: String
    let color: Color?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let color {
                    Circle()
                        .fill(color)
                        .frame(width: 6.5, height: 6.5)
                }
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.14) : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isSelected ? Color.white.opacity(0.18) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct DownloadRowView: View {
    @EnvironmentObject private var store: WorkspaceStore
    let item: DownloadHistoryItem
    @State private var isHovered = false

    private var fileIcon: NSImage {
        let ext = item.fileURL.pathExtension
        if item.fileExists {
            return NSWorkspace.shared.icon(forFile: item.filePath)
        }
        return NSWorkspace.shared.icon(forFileType: ext.isEmpty ? "public.data" : ext)
    }

    var body: some View {
        let exists = item.fileExists
        let color = store.accountColor(for: item.tab).accentColor

        HStack(spacing: 10) {
            Image(nsImage: fileIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .opacity(exists ? 1.0 : 0.45)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(item.filename)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(exists ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(color)
                            .frame(width: 6, height: 6)
                        Text(store.label(for: item.tab))
                            .lineLimit(1)
                    }

                    Text("·")

                    Text(exists ? item.formattedSize : "Movido o eliminado")

                    Text("·")

                    Text(item.downloadedAt, style: .relative)
                }
                .font(.system(size: 10.5))
                .foregroundStyle(OrganizaTheme.textSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                if exists {
                    Button {
                        NSWorkspace.shared.open(item.fileURL)
                    } label: {
                        Image(systemName: "arrow.up.forward.square")
                            .font(.system(size: 12))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .help("Abrir archivo")

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([item.fileURL])
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 11.5))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .help("Mostrar en Finder")
                }

                Button {
                    store.removeDownloadHistoryItem(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.75))
                .help("Quitar del historial")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? OrganizaTheme.elevatedBg : OrganizaTheme.canvasBg.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(OrganizaTheme.border, lineWidth: 1)
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

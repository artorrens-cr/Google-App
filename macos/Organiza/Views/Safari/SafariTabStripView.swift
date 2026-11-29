import SwiftUI

// MARK: - Conditional Safari Tab Strip (Shown only when 2+ tabs are open)

struct SafariTabStripView: View {
    @ObservedObject var browser: SafariBrowserStore

    var body: some View {
        HStack(spacing: 0) {
            GeometryReader { geo in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(browser.tabs) { tab in
                            SafariTabStripItem(
                                tab: tab,
                                isSelected: tab.id == browser.activeTabID,
                                onSelect: { browser.selectTab(tab.id) },
                                onClose: { browser.closeTab(tab.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(minWidth: geo.size.width, alignment: .center)
                }
            }
            .frame(height: 30)

            Button {
                browser.createTab(initialURL: "", select: true)
                browser.triggerAddressBarFocus()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Nueva pestaña")
            .padding(.trailing, 4)
        }
        .frame(height: 30)
        .background(Color(red: 0.098, green: 0.104, blue: 0.118))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)
        }
    }
}

private struct SafariTabStripItem: View {
    @ObservedObject var tab: SafariTabState
    let isSelected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .frame(width: 15, height: 15)
                    .background(
                        Circle()
                            .fill(Color.white.opacity(isHovered ? 0.14 : 0))
                    )
                    .opacity(isHovered || isSelected ? 1 : 0)
            }
            .buttonStyle(.plain)
            .help("Cerrar pestaña (⌘W)")

            Spacer(minLength: 0)

            HStack(spacing: 5) {
                if tab.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                } else if let icon = tab.favicon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 13, height: 13)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                } else {
                    Image(systemName: tab.isStartPage ? "safari" : "globe")
                        .font(.system(size: 11))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Text(tab.displayTabTitle)
                    .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? OrganizaTheme.textPrimary : OrganizaTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Spacer().frame(width: 15)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 140, maxWidth: 220, minHeight: 28, maxHeight: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    isSelected
                        ? OrganizaTheme.elevatedBg
                        : (isHovered ? Color.white.opacity(0.05) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isSelected ? OrganizaTheme.borderStrong.opacity(0.75) : Color.clear, lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Safari Tab Overview Grid

struct SafariTabOverviewGrid: View {
    @ObservedObject var browser: SafariBrowserStore

    private let columns = [GridItem(.adaptive(minimum: 230, maximum: 280), spacing: 18)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("\(browser.tabs.count) \(browser.tabs.count == 1 ? "pestaña abierta" : "pestañas abiertas")")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Spacer()

                    Button {
                        browser.createTab(initialURL: "", select: true)
                        browser.triggerAddressBarFocus()
                    } label: {
                        Label("Nueva pestaña", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                    .controlSize(.small)

                    Button("Listo") {
                        withAnimation(.easeOut(duration: 0.14)) {
                            browser.showTabOverview = false
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(browser.tabs) { tab in
                        SafariTabOverviewCard(
                            tab: tab,
                            isSelected: tab.id == browser.activeTabID,
                            onSelect: { browser.selectTab(tab.id) },
                            onClose: { browser.closeTab(tab.id) }
                        )
                    }
                }
            }
            .padding(28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrganizaTheme.canvasBg.opacity(0.96))
        .zIndex(5)
    }
}

private struct SafariTabOverviewCard: View {
    @ObservedObject var tab: SafariTabState
    let isSelected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                if let icon = tab.favicon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                } else {
                    Image(systemName: tab.isStartPage ? "safari" : "globe")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.primaryBlue)
                }

                Text(tab.displayTabTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)
                    .lineLimit(1)

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(isHovered ? 0.12 : 0.05)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(OrganizaTheme.elevatedBg)

            VStack(alignment: .leading, spacing: 6) {
                Text(tab.isStartPage ? "Favoritos y recientes" : (tab.displayDomain.isEmpty ? tab.urlString : tab.displayDomain))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .lineLimit(1)

                if !tab.urlString.isEmpty {
                    Text(tab.urlString)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.75))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(OrganizaTheme.surfaceBg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isSelected ? OrganizaTheme.primaryBlue : (isHovered ? OrganizaTheme.borderStrong : OrganizaTheme.border),
                    lineWidth: isSelected ? 2 : 1
                )
        )
        .shadow(color: Color.black.opacity(0.32), radius: 8, y: 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { isHovered = $0 }
    }
}

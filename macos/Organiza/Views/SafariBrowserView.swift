import SwiftUI

struct SafariBrowserView: View {
    @ObservedObject var browser: SafariBrowserStore
    var refreshNonce: Int = 0
    @State private var showingDownloadsPopover = false
    @State private var showingSettingsPopover = false
    @State private var showingPasswordsSheet = false
    @State private var showingAddFavoriteSheet = false

    var body: some View {
        let currentTab = browser.activeTab

        VStack(spacing: 0) {
            SafariToolbarView(
                browser: browser,
                activeTab: currentTab,
                showingDownloadsPopover: $showingDownloadsPopover,
                showingSettingsPopover: $showingSettingsPopover,
                showingPasswordsSheet: $showingPasswordsSheet
            )
            .zIndex(20)

            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    if browser.showFavoritesBar && !browser.bookmarks.isEmpty {
                        SafariFavoritesBarView(browser: browser)
                    }

                    if browser.shouldShowSeparateTabStrip {
                        SafariTabStripView(browser: browser)
                    }

                    HStack(spacing: 0) {
                        if browser.showSidebar {
                            SafariSidebarView(browser: browser)
                            Rectangle()
                                .fill(OrganizaTheme.border)
                                .frame(width: 1)
                        }

                        ZStack(alignment: .bottomTrailing) {
                            ZStack(alignment: .topTrailing) {
                                ZStack {
                                    ForEach(browser.tabs) { tab in
                                        SafariTabWebLayer(
                                            tab: tab,
                                            isActive: tab.id == browser.activeTabID,
                                            isOverviewOpen: browser.showTabOverview,
                                            refreshNonce: refreshNonce
                                        )
                                    }

                                    SafariActiveOverlayLayer(
                                        browser: browser,
                                        tab: currentTab,
                                        showingAddFavoriteSheet: $showingAddFavoriteSheet
                                    )

                                    if browser.showTabOverview {
                                        SafariTabOverviewGrid(browser: browser)
                                            .transition(.opacity.combined(with: .scale(scale: 0.985)))
                                    }
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(OrganizaTheme.canvasBg)

                                if browser.showFindBar && !currentTab.isStartPage && !browser.showTabOverview {
                                    SafariFindBarView(browser: browser)
                                        .padding(.top, 10)
                                        .padding(.trailing, 14)
                                }
                            }

                            if let toast = browser.activeDownloadToast {
                                SafariDownloadToastView(
                                    record: toast,
                                    onDismiss: { browser.dismissDownloadToast() }
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if browser.isEditingAddressBar && !browser.autocompleteSuggestions.isEmpty {
                    SafariAutocompleteDropdown(browser: browser)
                        .padding(.top, 6)
                        .zIndex(30)
                }

                if let pendingSave = browser.pendingPasswordSave {
                    SafariSavePasswordBanner(
                        pending: pendingSave,
                        onSave: { browser.confirmPendingPasswordSave() },
                        onDismiss: { browser.dismissPendingPasswordSave() }
                    )
                    .padding(.top, 8)
                    .zIndex(28)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(OrganizaTheme.canvasBg)
        .sheet(isPresented: $showingAddFavoriteSheet) {
            AddFavoriteSheet(
                folderOptions: browser.allFolderOptions
            ) { title, url, folderID in
                browser.addFavorite(title: title, urlString: url, parentFolderID: folderID)
            }
        }
        .sheet(isPresented: $showingPasswordsSheet) {
            SafariPasswordsSheet(browser: browser)
        }
    }
}

// MARK: - WebLayer & Active Overlay (Start Page / Error)

private struct SafariTabWebLayer: View {
    @ObservedObject var tab: SafariTabState
    let isActive: Bool
    let isOverviewOpen: Bool
    var refreshNonce: Int = 0

    var body: some View {
        let shouldShowWeb = isActive && !tab.isStartPage && !isOverviewOpen
        IsolatedWKWebViewRepresentable(
            webView: tab.controller.webView,
            isVisible: shouldShowWeb,
            refreshNonce: refreshNonce
        )
        .opacity(shouldShowWeb ? 1 : 0)
        .allowsHitTesting(shouldShowWeb)
        .zIndex(shouldShowWeb ? 1 : 0)
    }
}

private struct SafariActiveOverlayLayer: View {
    @ObservedObject var browser: SafariBrowserStore
    @ObservedObject var tab: SafariTabState
    @Binding var showingAddFavoriteSheet: Bool

    var body: some View {
        if tab.isStartPage && !browser.showTabOverview {
            SafariStartPageView(
                browser: browser,
                onAddFavorite: { showingAddFavoriteSheet = true }
            )
            .zIndex(2)
        } else if let errorMsg = tab.loadErrorMessage, !browser.showTabOverview {
            VStack(spacing: 12) {
                Image(systemName: "safari")
                    .font(.system(size: 30))
                    .foregroundStyle(OrganizaTheme.textSecondary)

                Text("Safari no puede abrir la página")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                Text(errorMsg)
                    .font(.system(size: 12))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)

                HStack(spacing: 10) {
                    Button("Reintentar") {
                        tab.controller.reloadOrStop()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)

                    Button("Página de inicio") {
                        tab.controller.showStartPage()
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.top, 4)
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OrganizaTheme.canvasBg.opacity(0.96))
            .zIndex(3)
        }
    }
}

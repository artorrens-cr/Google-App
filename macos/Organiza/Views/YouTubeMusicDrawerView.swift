import SwiftUI

struct YouTubeMusicMiniBarView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Binding var showingSettingsSheet: Bool

    var body: some View {
        let state = store.musicState
        VStack(spacing: 0) {
            if state.hasTrack && state.durationSeconds > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(OrganizaTheme.border)
                        Rectangle()
                            .fill(OrganizaTheme.pinkAccent)
                            .frame(width: geo.size.width * state.progress)
                    }
                }
                .frame(height: 2)
            } else {
                Rectangle()
                    .fill(OrganizaTheme.border)
                    .frame(height: 1)
            }

            HStack(spacing: 14) {
                // Left Cluster: Artwork + Metadata + Transport + Expand Button (matches Web Preview)
                HStack(spacing: 12) {
                    artworkView(urlString: state.artworkURL, isPlaying: state.isPlaying)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        HStack(spacing: 4) {
                            Text(state.artist)
                            if state.hasTrack && state.durationSeconds > 0 {
                                Text("·")
                                Text("\(state.formattedElapsed) / \(state.formattedDuration)")
                                    .monospacedDigit()
                            }
                        }
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .frame(maxWidth: 240, alignment: .leading)

                    if let controller = store.controller(for: .youtubeMusic) {
                        HStack(spacing: 10) {
                            Button {
                                controller.previousYouTubeMusicTrack()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .frame(width: 26, height: 26)
                            }
                            .buttonStyle(.plain)
                            .help("Anterior")

                            Button {
                                if !state.hasTrack {
                                    store.showYouTubeMusicBrowser = true
                                } else {
                                    controller.toggleYouTubeMusicPlayPause()
                                }
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(OrganizaTheme.pinkAccent)
                                        .frame(width: 30, height: 30)
                                    Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white)
                                        .offset(x: state.isPlaying ? 0 : 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .help(state.isPlaying ? "Pausar" : "Reproducir")

                            Button {
                                controller.nextYouTubeMusicTrack()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                    .frame(width: 26, height: 26)
                            }
                            .buttonStyle(.plain)
                            .help("Siguiente")
                        }
                    }

                    Button {
                        store.showYouTubeMusicBrowser.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.showYouTubeMusicBrowser ? "chevron.down" : "chevron.up")
                                .font(.system(size: 10, weight: .semibold))
                            Text(store.showYouTubeMusicBrowser ? "Minimizar" : "YouTube Music")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(store.showYouTubeMusicBrowser ? OrganizaTheme.pinkAccent.opacity(0.22) : OrganizaTheme.elevatedBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(store.showYouTubeMusicBrowser ? OrganizaTheme.pinkAccent.opacity(0.6) : OrganizaTheme.borderStrong.opacity(0.5), lineWidth: 1)
                        )
                        .foregroundStyle(store.showYouTubeMusicBrowser ? Color.pink : OrganizaTheme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .help("Mostrar u ocultar explorador de YouTube Music")
                }

                Spacer()

                // Right Cluster: Firebase Sync Status (cleanly matching Web Preview bottom bar)
                HStack(spacing: 12) {
                    Rectangle()
                        .fill(OrganizaTheme.border)
                        .frame(width: 1, height: 20)

                    if store.isCloudConnected {
                        Button {
                            Task { await store.syncFromCloud() }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "cloud.fill")
                                    .font(.system(size: 11))
                                Text(store.cloudUserEmail.isEmpty ? "Sincronizado" : store.cloudUserEmail)
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(Color(red: 0.204, green: 0.827, blue: 0.600))
                        }
                        .buttonStyle(.plain)
                        .help("Clic para sincronizar ahora")
                    } else {
                        Button {
                            showingSettingsSheet = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "cloud")
                                    .font(.system(size: 11))
                                Text("Conectar Google")
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(Color(red: 0.376, green: 0.647, blue: 0.980))
                        }
                        .buttonStyle(.plain)
                        .help("Configurar sincronización con Firebase")
                    }
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 54)
            .background(OrganizaTheme.surfaceBg)
        }
    }

    @ViewBuilder
    private func artworkView(urlString: String, isPlaying: Bool) -> some View {
        if let url = URL(string: urlString), !urlString.isEmpty {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                default:
                    fallbackArtwork(isPlaying: isPlaying)
                }
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 7))
        } else {
            fallbackArtwork(isPlaying: isPlaying)
        }
    }

    private func fallbackArtwork(isPlaying: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(OrganizaTheme.pinkAccent.opacity(isPlaying ? 0.24 : 0.14))
            RoundedRectangle(cornerRadius: 7)
                .stroke(OrganizaTheme.pinkAccent.opacity(0.35), lineWidth: 1)
            Image(systemName: isPlaying ? "waveform" : "music.note")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(red: 0.957, green: 0.447, blue: 0.714))
        }
        .frame(width: 36, height: 36)
    }
}

struct YouTubeMusicBrowserPanel: View {
    @EnvironmentObject private var store: WorkspaceStore

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "music.note")
                    .foregroundStyle(Color(red: 0.957, green: 0.447, blue: 0.714))
                Text("YouTube Music")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(OrganizaTheme.textPrimary)

                Spacer()

                if let controller = store.controller(for: .youtubeMusic) {
                    Button {
                        controller.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Recargar YouTube Music")
                }

                Button {
                    store.showYouTubeMusicBrowser = false
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
                .buttonStyle(.borderless)
                .help("Minimizar al mini reproductor")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if let controller = store.controller(for: .youtubeMusic) {
                IsolatedWKWebViewRepresentable(webView: controller.webView)
            }
        }
        .background(OrganizaTheme.surfaceBg)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(OrganizaTheme.borderStrong.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 24, x: 0, y: 10)
    }
}

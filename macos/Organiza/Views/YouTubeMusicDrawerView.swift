import SwiftUI

struct YouTubeMusicMiniBarView: View {
    @EnvironmentObject private var store: WorkspaceStore

    var body: some View {
        let state = store.musicState
        VStack(spacing: 0) {
            if state.hasTrack && state.durationSeconds > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                        Rectangle()
                            .fill(Color.pink)
                            .frame(width: geo.size.width * state.progress)
                    }
                }
                .frame(height: 2)
            } else {
                Divider()
            }

            HStack(spacing: 14) {
                // Artwork & Track Metadata
                HStack(spacing: 10) {
                    artworkView(urlString: state.artworkURL, isPlaying: state.isPlaying)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(.primary)

                        Text(state.artist)
                            .font(.caption)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: 260, alignment: .leading)
                }

                Spacer()

                // Transport Controls
                if let controller = store.controller(for: .youtubeMusic) {
                    HStack(spacing: 16) {
                        Button {
                            controller.previousYouTubeMusicTrack()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.borderless)
                        .help("Anterior")

                        Button {
                            if !state.hasTrack {
                                store.showYouTubeMusicBrowser = true
                            } else {
                                controller.toggleYouTubeMusicPlayPause()
                            }
                        } label: {
                            Image(systemName: state.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(.pink)
                        }
                        .buttonStyle(.borderless)
                        .help(state.isPlaying ? "Pausar" : "Reproducir")

                        Button {
                            controller.nextYouTubeMusicTrack()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 13))
                        }
                        .buttonStyle(.borderless)
                        .help("Siguiente")
                    }
                }

                Spacer()

                // Elapsed Time & Expand Browser Button
                HStack(spacing: 12) {
                    if state.hasTrack && state.durationSeconds > 0 {
                        Text("\(state.formattedElapsed) / \(state.formattedDuration)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        store.showYouTubeMusicBrowser.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.showYouTubeMusicBrowser ? "chevron.down" : "chevron.up")
                                .font(.caption2.weight(.semibold))
                            Text(store.showYouTubeMusicBrowser ? "Minimizar" : "YouTube Music")
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(store.showYouTubeMusicBrowser ? Color.pink.opacity(0.22) : Color.white.opacity(0.08))
                        )
                        .foregroundStyle(store.showYouTubeMusicBrowser ? .pink : .primary)
                    }
                    .buttonStyle(.plain)
                    .help("Mostrar u ocultar explorador de YouTube Music")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 54)
            .background(Color(nsColor: .windowBackgroundColor))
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
                .fill(Color.pink.opacity(isPlaying ? 0.24 : 0.14))
            Image(systemName: isPlaying ? "waveform" : "music.note")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.pink)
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
                    .foregroundStyle(.pink)
                Text("YouTube Music")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                if let controller = store.controller(for: .youtubeMusic) {
                    Button {
                        controller.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("Recargar YouTube Music")
                }

                Button {
                    store.showYouTubeMusicBrowser = false
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("Minimizar al mini reproductor")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            if let controller = store.controller(for: .youtubeMusic) {
                IsolatedWKWebViewRepresentable(webView: controller.webView)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 20, x: 0, y: 8)
    }
}

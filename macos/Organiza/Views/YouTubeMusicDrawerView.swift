import SwiftUI

struct YouTubeMusicTopBarPlayer: View {
    @EnvironmentObject private var store: WorkspaceStore
    let role: WindowRole

    private var isDropdownOpenHere: Bool {
        store.showYouTubeMusicBrowser && store.youtubeMusicDropdownRole == role
    }

    var body: some View {
        let state = store.musicState
        HStack(spacing: 10) {
            Button {
                store.toggleYouTubeMusicBrowser(from: role)
            } label: {
                HStack(spacing: 8) {
                    artworkView(urlString: state.artworkURL, isPlaying: state.isPlaying)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .foregroundStyle(OrganizaTheme.textPrimary)

                        Text(state.hasTrack ? state.artist : "YouTube Music")
                            .font(.system(size: 10))
                            .lineLimit(1)
                            .foregroundStyle(OrganizaTheme.textSecondary)
                    }
                    .frame(maxWidth: 150, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Abrir o minimizar reproductor de YouTube Music")

            if let controller = store.controller(for: .youtubeMusic) {
                HStack(spacing: 6) {
                    Button {
                        controller.previousYouTubeMusicTrack()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Anterior")

                    Button {
                        if !state.hasTrack {
                            store.youtubeMusicDropdownRole = role
                            store.showYouTubeMusicBrowser = true
                            controller.ensureLoaded()
                        } else {
                            controller.toggleYouTubeMusicPlayPause()
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(OrganizaTheme.pinkAccent)
                                .frame(width: 26, height: 26)
                            Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white)
                                .offset(x: state.isPlaying ? 0 : 0.5)
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(state.isPlaying ? "Pausar" : "Reproducir")

                    Button {
                        controller.nextYouTubeMusicTrack()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Siguiente")
                }
            }

            Button {
                store.toggleYouTubeMusicBrowser(from: role)
            } label: {
                Image(systemName: isDropdownOpenHere ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isDropdownOpenHere ? Color.pink : OrganizaTheme.textSecondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isDropdownOpenHere ? "Minimizar YouTube Music" : "Desplegar YouTube Music")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(OrganizaTheme.canvasBg.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(isDropdownOpenHere ? OrganizaTheme.pinkAccent.opacity(0.6) : OrganizaTheme.border, lineWidth: 1)
        )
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
            .frame(width: 26, height: 26)
            .clipShape(RoundedRectangle(cornerRadius: 5))
        } else {
            fallbackArtwork(isPlaying: isPlaying)
        }
    }

    private func fallbackArtwork(isPlaying: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(OrganizaTheme.pinkAccent.opacity(isPlaying ? 0.24 : 0.14))
            RoundedRectangle(cornerRadius: 5)
                .stroke(OrganizaTheme.pinkAccent.opacity(0.35), lineWidth: 1)
            Image(systemName: isPlaying ? "waveform" : "music.note")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color(red: 0.957, green: 0.447, blue: 0.714))
        }
        .frame(width: 26, height: 26)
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
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Recargar YouTube Music")
                }

                Button {
                    store.showYouTubeMusicBrowser = false
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption)
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Minimizar al mini reproductor")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if let controller = store.controller(for: .youtubeMusic) {
                IsolatedWKWebViewRepresentable(webView: controller.webView, isVisible: true)
                    .onAppear {
                        controller.ensureLoaded()
                    }
            }
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(OrganizaTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 24, x: 0, y: 10)
    }
}

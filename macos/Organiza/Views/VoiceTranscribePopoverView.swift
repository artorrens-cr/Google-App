import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct VoiceTranscribePopoverView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var copiedEntryId: UUID? = nil
    @State private var savedNoteIds: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(red: 0.188, green: 0.820, blue: 0.345))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Notas de voz a texto")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)

                    Text("Transcripción automática con IA · ⌘⇧T")
                        .font(.system(size: 10.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Spacer()

                Toggle(isOn: Binding(
                    get: { store.autoTranscribeOnPlay },
                    set: { store.setAutoTranscribeOnPlay($0) }
                )) {
                    Text("Auto al reproducir")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                }
                .toggleStyle(.checkbox)
                .help("Transcribe automáticamente cada nota de voz cuando la reproduces en WhatsApp Web")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Action Bar
            HStack(spacing: 8) {
                Button {
                    store.transcribeLatestVoiceNote()
                } label: {
                    Label("Transcribir último audio", systemImage: "play.circle.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.188, green: 0.820, blue: 0.345))
                .controlSize(.small)
                .disabled(store.isTranscribingVoice)

                Button {
                    pickAudioFile()
                } label: {
                    Label("Subir archivo…", systemImage: "doc.badge.plus")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.isTranscribingVoice)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.02))

            if store.isTranscribingVoice {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.65)
                    Text("Transcribiendo nota de voz…")
                        .font(.system(size: 12))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(red: 0.188, green: 0.820, blue: 0.345).opacity(0.10))
            }

            if let err = store.voiceTranscribeError, !err.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.red)
                    Text(err)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.red)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Color.red.opacity(0.10))
            }

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            // Transcripts List
            if store.voiceTranscripts.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.and.magnifyingglass")
                        .font(.system(size: 26))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.6))
                    Text("Sin transcripciones aún")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Haz clic en \"Transcribir\" junto a cualquier nota de voz en WhatsApp o activa \"Auto al reproducir\".")
                        .font(.system(size: 11))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(store.voiceTranscripts) { entry in
                            TranscriptCardRow(
                                entry: entry,
                                accountLabel: store.label(for: entry.tab),
                                accountColor: store.accountColor(for: entry.tab).accentColor,
                                isCopied: copiedEntryId == entry.id,
                                isSavedNote: savedNoteIds.contains(entry.id),
                                onCopy: {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(entry.text, forType: .string)
                                    copiedEntryId = entry.id
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                                        if copiedEntryId == entry.id { copiedEntryId = nil }
                                    }
                                },
                                onSaveNote: {
                                    store.saveTranscriptAsNote(entry)
                                    savedNoteIds.insert(entry.id)
                                },
                                onJumpToChat: {
                                    store.showingVoiceTranscribePopover = false
                                    if !entry.contactName.isEmpty {
                                        store.jumpToChatResult(tab: entry.tab, chatTitle: entry.contactName)
                                    } else {
                                        store.selectTab(entry.tab)
                                    }
                                }
                            )
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(width: 420, height: 460)
        .background(OrganizaTheme.surfaceBg)
    }

    private func pickAudioFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.audio, .mpeg4Audio, .mp3, .wav]
        panel.begin { response in
            guard response == .OK, let url = panel.url,
                  let data = try? Data(contentsOf: url), !data.isEmpty else {
                return
            }
            let ext = url.pathExtension.lowercased()
            let mime: String = {
                switch ext {
                case "ogg", "opus": return "audio/ogg"
                case "mp3": return "audio/mpeg"
                case "m4a", "mp4": return "audio/mp4"
                case "wav": return "audio/wav"
                case "webm": return "audio/webm"
                default: return "audio/ogg"
                }
            }()
            let currentTab = store.selectedTab
            let contact = store.activeChatTitleForSelectedTab
            Task { @MainActor in
                await store.transcribeAudioData(
                    data,
                    mimeType: mime,
                    tab: currentTab,
                    contactName: contact,
                    autoTriggered: false
                )
            }
        }
    }
}

private struct TranscriptCardRow: View {
    let entry: VoiceTranscriptEntry
    let accountLabel: String
    let accountColor: Color
    let isCopied: Bool
    let isSavedNote: Bool
    let onCopy: () -> Void
    let onSaveNote: () -> Void
    let onJumpToChat: () -> Void

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(accountColor)
                    .frame(width: 6.5, height: 6.5)

                Button(action: onJumpToChat) {
                    Text(entry.contactName.isEmpty ? accountLabel : "\(entry.contactName) · \(accountLabel)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)

                Spacer()

                Text(Self.timeFormatter.string(from: entry.createdAt))
                    .font(.system(size: 10, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(OrganizaTheme.textSecondary)
            }

            Text(entry.text)
                .font(.system(size: 12))
                .foregroundStyle(OrganizaTheme.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Button(action: onCopy) {
                    Label(isCopied ? "Copiado" : "Copiar", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button(action: onSaveNote) {
                    Label(isSavedNote ? "Guardada en Notas" : "Guardar en Notas", systemImage: isSavedNote ? "checkmark.circle.fill" : "note.text.badge.plus")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .tint(isSavedNote ? OrganizaTheme.whatsappGreen : Color(red: 1.0, green: 0.831, blue: 0.231))
                .controlSize(.mini)
                .disabled(isSavedNote)

                Spacer()
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(OrganizaTheme.canvasBg.opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(OrganizaTheme.border, lineWidth: 1)
        )
    }
}

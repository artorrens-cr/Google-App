import SwiftUI
import PDFKit
import AppKit

struct PDFPreviewPayload: Identifiable, Equatable {
    let id = UUID()
    let filename: String
    let data: Data
}

private struct PDFKitRepresentableView: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = NSColor(red: 0.098, green: 0.102, blue: 0.118, alpha: 1.0)
        pdfView.document = PDFDocument(data: data)
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        if pdfView.document == nil {
            pdfView.document = PDFDocument(data: data)
        }
    }
}

struct PDFPreviewSheet: View {
    let payload: PDFPreviewPayload
    let onSaveToDownloads: (String, Data) -> URL?
    let onClose: () -> Void

    @State private var savedURL: URL? = nil
    @State private var saveError: String? = nil

    private var pdfDocument: PDFDocument? {
        PDFDocument(data: payload.data)
    }

    private var pageCountText: String {
        guard let count = pdfDocument?.pageCount, count > 0 else { return "" }
        return count == 1 ? "1 página" : "\(count) páginas"
    }

    private var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(payload.data.count), countStyle: .file)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 1.0, green: 0.271, blue: 0.227).opacity(0.18))
                        .frame(width: 32, height: 32)
                    Image(systemName: "doc.richtext.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.373, blue: 0.341))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(payload.filename)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(formattedSize)
                        if !pageCountText.isEmpty {
                            Text("·")
                            Text(pageCountText)
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(OrganizaTheme.textSecondary)
                }

                Spacer()

                if let saveError {
                    Text(saveError)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.red)
                        .lineLimit(1)
                } else if savedURL != nil {
                    Label("Guardado en Descargas", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(red: 0.188, green: 0.820, blue: 0.345))
                }

                Button {
                    saveToDownloads()
                } label: {
                    Label(savedURL == nil ? "Guardar en Descargas" : "Mostrar en Finder", systemImage: savedURL == nil ? "arrow.down.circle.fill" : "folder")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .controlSize(.small)

                Button {
                    openInPreviewApp()
                } label: {
                    Label("Abrir en Vista Previa", systemImage: "arrow.up.forward.app")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                        .frame(width: 26, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Cerrar (Esc)")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(OrganizaTheme.surfaceBg)

            Rectangle()
                .fill(OrganizaTheme.border)
                .frame(height: 1)

            if pdfDocument != nil {
                PDFKitRepresentableView(data: payload.data)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "doc.badge.exclamationmark")
                        .font(.system(size: 32))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                    Text("No se pudo renderizar la vista previa de este PDF")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Button("Guardar en Descargas") {
                        saveToDownloads()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(OrganizaTheme.primaryBlue)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OrganizaTheme.canvasBg)
            }
        }
        .frame(minWidth: 780, idealWidth: 920, minHeight: 580, idealHeight: 680)
        .background(OrganizaTheme.canvasBg)
    }

    private func saveToDownloads() {
        if let existing = savedURL {
            NSWorkspace.shared.activateFileViewerSelecting([existing])
            return
        }
        saveError = nil
        if let url = onSaveToDownloads(payload.filename, payload.data) {
            savedURL = url
        } else {
            saveError = "No se pudo guardar el archivo"
        }
    }

    private func openInPreviewApp() {
        if let existing = savedURL {
            NSWorkspace.shared.open(existing)
            return
        }
        let tempName = payload.filename.hasSuffix(".pdf") ? payload.filename : "\(payload.filename).pdf"
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("organiza-preview-\(UUID().uuidString)-\(tempName.replacingOccurrences(of: "/", with: "-"))")
        do {
            try payload.data.write(to: tempURL, options: .atomic)
            NSWorkspace.shared.open(tempURL)
        } catch {
            saveError = error.localizedDescription
        }
    }
}

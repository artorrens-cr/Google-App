import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct MailAccountCustomizerSheet: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedAccount: MailAccount
    @State private var draggingAccount: MailAccount?
    @State private var dropTargetAccount: MailAccount?

    init(initialAccount: MailAccount) {
        _selectedAccount = State(initialValue: initialAccount)
    }

    private var currentCustom: MailAccountCustomization {
        store.customization(for: selectedAccount)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cuentas de correo")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(OrganizaTheme.textPrimary)
                    Text("Arrastra o usa las flechas para ordenar; elige el icono y color de cada cuenta.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(OrganizaTheme.textSecondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.85))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(OrganizaTheme.surfaceBg)

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            HStack(spacing: 0) {
                // Left column: Orderable account list
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("ORDEN EN LA BARRA")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(OrganizaTheme.textSecondary)
                        Spacer()
                        if !store.isMailOrderDefault {
                            Button("Restablecer") {
                                withAnimation(.snappy(duration: 0.18)) {
                                    store.resetMailAccountOrder()
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(OrganizaTheme.primaryBlue)
                        }
                    }
                    .padding(.horizontal, 4)

                    VStack(spacing: 5) {
                        ForEach(Array(store.mailAccountOrder.enumerated()), id: \.element.id) { idx, account in
                            let isSelected = selectedAccount == account
                            let isDropTarget = dropTargetAccount == account && draggingAccount != account

                            HStack(spacing: 8) {
                                Image(systemName: "line.3.horizontal")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary.opacity(0.65))

                                MailAccountBrandIcon(
                                    account: account,
                                    customization: store.customization(for: account),
                                    size: 24
                                )

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(store.mailTitle(for: account))
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                        .foregroundStyle(OrganizaTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(account.subtitle)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(OrganizaTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 2)

                                HStack(spacing: 2) {
                                    Button {
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.moveMailAccountStep(account, delta: -1)
                                        }
                                    } label: {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 10, weight: .semibold))
                                            .frame(width: 20, height: 20)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(idx == 0 ? OrganizaTheme.textSecondary.opacity(0.28) : OrganizaTheme.textSecondary)
                                    .disabled(idx == 0)

                                    Button {
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.moveMailAccountStep(account, delta: 1)
                                        }
                                    } label: {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 10, weight: .semibold))
                                            .frame(width: 20, height: 20)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(idx == store.mailAccountOrder.count - 1 ? OrganizaTheme.textSecondary.opacity(0.28) : OrganizaTheme.textSecondary)
                                    .disabled(idx == store.mailAccountOrder.count - 1)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? Color.white.opacity(0.11) : Color.white.opacity(0.03))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        isDropTarget
                                            ? OrganizaTheme.primaryBlue
                                            : (isSelected ? OrganizaTheme.borderStrong : OrganizaTheme.border),
                                        lineWidth: isDropTarget ? 1.5 : 1
                                    )
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onTapGesture {
                                selectedAccount = account
                            }
                            .onDrag {
                                draggingAccount = account
                                return NSItemProvider(object: account.rawValue as NSString)
                            }
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: SheetMailOrderDropDelegate(
                                    targetAccount: account,
                                    draggingAccount: $draggingAccount,
                                    dropTargetAccount: $dropTargetAccount,
                                    onMove: { dragged, target in
                                        withAnimation(.snappy(duration: 0.18)) {
                                            store.moveMailAccount(dragged, toTarget: target)
                                        }
                                    }
                                )
                            )
                        }
                    }

                    Spacer()
                }
                .padding(14)
                .frame(width: 238)
                .background(OrganizaTheme.canvasBg.opacity(0.55))

                Rectangle().fill(OrganizaTheme.border).frame(width: 1)

                // Right column: Icon & label editor
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 14) {
                            MailAccountBrandIcon(
                                account: selectedAccount,
                                customization: currentCustom,
                                size: 46
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(store.mailTitle(for: selectedAccount))
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundStyle(OrganizaTheme.textPrimary)
                                Text("Cuenta base: \(selectedAccount.title)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }

                            Spacer()

                            if store.mailCustomizations[selectedAccount] != nil {
                                Button("Restablecer icono") {
                                    store.resetMailCustomization(for: selectedAccount)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Nombre visible (opcional)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                            TextField(
                                selectedAccount.title,
                                text: Binding(
                                    get: { currentCustom.customLabel },
                                    set: { newVal in
                                        var copy = currentCustom
                                        copy.customLabel = newVal
                                        store.updateMailCustomization(copy, for: selectedAccount)
                                    }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Estilo de icono")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(OrganizaTheme.textSecondary)

                            Picker(
                                "Estilo de icono",
                                selection: Binding(
                                    get: { currentCustom.mode },
                                    set: { newMode in
                                        var copy = currentCustom
                                        copy.mode = newMode
                                        store.updateMailCustomization(copy, for: selectedAccount)
                                    }
                                )
                            ) {
                                ForEach(MailIconMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        if currentCustom.mode == .symbol {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Símbolo macOS")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary)

                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                                    ForEach(MailAccountCustomization.curatedSymbols, id: \.symbol) { entry in
                                        let active = currentCustom.symbolName == entry.symbol
                                        Button {
                                            var copy = currentCustom
                                            copy.mode = .symbol
                                            copy.symbolName = entry.symbol
                                            store.updateMailCustomization(copy, for: selectedAccount)
                                        } label: {
                                            VStack(spacing: 3) {
                                                Image(systemName: entry.symbol)
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundStyle(active ? .white : OrganizaTheme.textPrimary)
                                                    .frame(width: 36, height: 34)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                            .fill(active ? OrganizaTheme.primaryBlue : OrganizaTheme.elevatedBg.opacity(0.7))
                                                    )
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                            .strokeBorder(active ? Color.white.opacity(0.28) : OrganizaTheme.border, lineWidth: 1)
                                                    )
                                            }
                                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .help(entry.label)
                                    }
                                }
                            }
                        }

                        if currentCustom.mode == .monogram {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Iniciales o emoji (máx. 3 caracteres)")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                                TextField(
                                    "Ej. AR o 💼",
                                    text: Binding(
                                        get: { currentCustom.monogram },
                                        set: { newVal in
                                            var copy = currentCustom
                                            copy.mode = .monogram
                                            copy.monogram = String(newVal.prefix(3))
                                            store.updateMailCustomization(copy, for: selectedAccount)
                                        }
                                    )
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 150)
                            }
                        }

                        if currentCustom.mode == .symbol || currentCustom.mode == .monogram {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Color del mosaico")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary)

                                HStack(spacing: 8) {
                                    ForEach(MailIconColorPreset.allCases) { preset in
                                        let active = currentCustom.colorPreset == preset
                                        Button {
                                            var copy = currentCustom
                                            copy.colorPreset = preset
                                            store.updateMailCustomization(copy, for: selectedAccount)
                                        } label: {
                                            Circle()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [preset.topColor, preset.bottomColor],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .frame(width: 22, height: 22)
                                                .overlay(
                                                    Circle()
                                                        .strokeBorder(Color.white.opacity(active ? 0.95 : 0.22), lineWidth: active ? 2 : 0.75)
                                                )
                                                .shadow(color: Color.black.opacity(0.25), radius: 1, y: 0.5)
                                                .contentShape(Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .help(preset.displayName)
                                    }
                                }
                            }
                        }

                        if currentCustom.mode == .image {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Imagen personalizada desde tu Mac")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(OrganizaTheme.textSecondary)

                                HStack(spacing: 10) {
                                    Button("Elegir imagen…") {
                                        pickCustomImage(for: selectedAccount)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(OrganizaTheme.primaryBlue)

                                    if currentCustom.customImageBase64 != nil {
                                        Button("Quitar imagen") {
                                            var copy = currentCustom
                                            copy.customImageBase64 = nil
                                            copy.mode = .brand
                                            store.updateMailCustomization(copy, for: selectedAccount)
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                }

                                Text("Se recorta automáticamente con esquinas continuas estilo macOS.")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(OrganizaTheme.textSecondary)
                            }
                        }

                        if currentCustom.mode == .brand {
                            Text("Usando el icono nativo predeterminado de \(selectedAccount.title). Cambia a Símbolo, Texto / Emoji o Imagen para personalizarlo.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(OrganizaTheme.textSecondary)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(OrganizaTheme.canvasBg.opacity(0.6))
                                )
                        }
                    }
                    .padding(18)
                }
            }

            Rectangle().fill(OrganizaTheme.border).frame(height: 1)

            HStack {
                Spacer()
                Button("Listo") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(OrganizaTheme.primaryBlue)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(OrganizaTheme.surfaceBg)
        }
        .frame(width: 650, height: 470)
        .background(OrganizaTheme.surfaceBg)
    }

    private func pickCustomImage(for account: MailAccount) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Seleccionar icono para \(store.mailTitle(for: account))"
        if panel.runModal() == .OK, let url = panel.url, let png = resizedPNGData(from: url) {
            var copy = store.customization(for: account)
            copy.mode = .image
            copy.customImageBase64 = png.base64EncodedString()
            store.updateMailCustomization(copy, for: account)
        }
    }

    private func resizedPNGData(from url: URL, maxDimension: CGFloat = 128) -> Data? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        let srcSize = image.size
        guard srcSize.width > 0 && srcSize.height > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(srcSize.width, srcSize.height))
        let targetSize = NSSize(
            width: max(1, (srcSize.width * scale).rounded()),
            height: max(1, (srcSize.height * scale).rounded())
        )
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = targetSize
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            image.draw(
                in: NSRect(origin: .zero, size: targetSize),
                from: NSRect(origin: .zero, size: srcSize),
                operation: .copy,
                fraction: 1.0
            )
            ctx.flushGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

private struct SheetMailOrderDropDelegate: DropDelegate {
    let targetAccount: MailAccount
    @Binding var draggingAccount: MailAccount?
    @Binding var dropTargetAccount: MailAccount?
    let onMove: (MailAccount, MailAccount) -> Void

    func dropEntered(info: DropInfo) {
        dropTargetAccount = targetAccount
        if let dragged = draggingAccount, dragged != targetAccount {
            onMove(dragged, targetAccount)
        }
    }

    func dropExited(info: DropInfo) {
        if dropTargetAccount == targetAccount {
            dropTargetAccount = nil
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingAccount = nil
        dropTargetAccount = nil
        return true
    }
}

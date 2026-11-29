import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Rich Note Editor Controller

@MainActor
final class NoteEditorController: ObservableObject {
    weak var textView: OrganizaNoteNSTextView?
    @Published var currentSelection: NSRange = NSRange(location: 0, length: 0)
    @Published var selectedText: String = ""
    @Published var findMatches: [NSRange] = []
    @Published var activeMatchIndex: Int = 0

    func toggleBold() { wrapSelection(prefix: "**", suffix: "**") }
    func toggleItalic() { wrapSelection(prefix: "*", suffix: "*") }
    func toggleUnderline() { wrapSelection(prefix: "<u>", suffix: "</u>") }
    func toggleStrikethrough() { wrapSelection(prefix: "~~", suffix: "~~") }
    func toggleHighlight() { wrapSelection(prefix: "==", suffix: "==") }
    func toggleInlineCode() { wrapSelection(prefix: "`", suffix: "`") }

    func applyHeading(level: Int) {
        guard let tv = textView else { return }
        let ns = tv.string as NSString
        let sel = tv.selectedRange()
        let lineRange = ns.lineRange(for: sel)
        var line = ns.substring(with: lineRange)
        let hadNewline = line.hasSuffix("\n")
        if hadNewline { line.removeLast() }

        for prefix in ["### ", "## ", "# "] {
            if line.hasPrefix(prefix) {
                line.removeFirst(prefix.count)
                break
            }
        }
        let targetPrefix: String
        switch level {
        case 1: targetPrefix = "# "
        case 2: targetPrefix = "## "
        case 3: targetPrefix = "### "
        default: targetPrefix = ""
        }
        let replacement = targetPrefix + line + (hadNewline ? "\n" : "")
        replaceRange(lineRange, with: replacement, cursorOffsetFromEnd: hadNewline ? -1 : 0)
    }

    func toggleChecklist() { toggleLinePrefix("- [ ] ", alternatives: ["- [x] ", "- [X] ", "- ", "* "]) }
    func toggleBulletList() { toggleLinePrefix("- ", alternatives: ["* ", "- [ ] ", "- [x] ", "- [X] "]) }
    func toggleBlockquote() { toggleLinePrefix("> ", alternatives: []) }

    func toggleNumberedList() {
        guard let tv = textView else { return }
        let ns = tv.string as NSString
        let lineRange = ns.lineRange(for: tv.selectedRange())
        var line = ns.substring(with: lineRange)
        let hadNewline = line.hasSuffix("\n")
        if hadNewline { line.removeLast() }

        if let regex = try? NSRegularExpression(pattern: "^\\d+\\.\\s"),
           let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
            line = (line as NSString).replacingCharacters(in: match.range, with: "")
        } else {
            line = "1. " + line
        }
        replaceRange(lineRange, with: line + (hadNewline ? "\n" : ""), cursorOffsetFromEnd: hadNewline ? -1 : 0)
    }

    func insertCodeBlock() {
        guard let tv = textView else { return }
        let sel = tv.selectedRange()
        let selected = (tv.string as NSString).substring(with: sel)
        let block = selected.isEmpty ? "```\n\n```" : "```\n\(selected)\n```"
        let cursor = sel.location + (selected.isEmpty ? 4 : block.count)
        replaceRange(sel, with: block, explicitCursor: cursor)
    }

    func insertTable(rows: Int = 3, cols: Int = 3) {
        let header = "| " + (1...cols).map { "Columna \($0)" }.joined(separator: " | ") + " |"
        let sep = "| " + Array(repeating: "---", count: cols).joined(separator: " | ") + " |"
        let row = "| " + Array(repeating: "Dato", count: cols).joined(separator: " | ") + " |"
        let body = Array(repeating: row, count: max(1, rows - 1)).joined(separator: "\n")
        insertText("\n\(header)\n\(sep)\n\(body)\n")
    }

    func insertCollapsibleSection(title: String = "Sección desplegable") {
        insertText("\n<details>\n<summary>\(title)</summary>\n\nContenido aquí...\n</details>\n")
    }

    func insertWikiLink(noteTitle: String) {
        insertText("[[\(noteTitle)]]")
    }

    func insertTag(_ tag: String) {
        let clean = tag.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        insertText("#\(clean) ")
    }

    func insertText(_ snippet: String) {
        guard let tv = textView else { return }
        let sel = tv.selectedRange()
        replaceRange(sel, with: snippet, explicitCursor: sel.location + (snippet as NSString).length)
    }

    func wrapSelection(prefix: String, suffix: String) {
        guard let tv = textView else { return }
        let ns = tv.string as NSString
        let sel = tv.selectedRange()
        let selected = ns.substring(with: sel)

        if selected.hasPrefix(prefix) && selected.hasSuffix(suffix) && selected.count >= prefix.count + suffix.count {
            let inner = String(selected.dropFirst(prefix.count).dropLast(suffix.count))
            replaceRange(sel, with: inner, explicitRange: NSRange(location: sel.location, length: (inner as NSString).length))
            return
        }

        let wrapped = prefix + selected + suffix
        if sel.length == 0 {
            replaceRange(sel, with: wrapped, explicitCursor: sel.location + (prefix as NSString).length)
        } else {
            replaceRange(sel, with: wrapped, explicitRange: NSRange(location: sel.location + (prefix as NSString).length, length: (selected as NSString).length))
        }
    }

    private func toggleLinePrefix(_ prefix: String, alternatives: [String]) {
        guard let tv = textView else { return }
        let ns = tv.string as NSString
        let sel = tv.selectedRange()
        let linesRange = ns.lineRange(for: sel)
        let block = ns.substring(with: linesRange)
        let hadTrailingNewline = block.hasSuffix("\n")
        var lineItems = (hadTrailingNewline ? String(block.dropLast()) : block).components(separatedBy: "\n")

        let allStartWithPrefix = lineItems.allSatisfy { $0.hasPrefix(prefix) }
        lineItems = lineItems.map { item in
            if allStartWithPrefix {
                return String(item.dropFirst(prefix.count))
            }
            var cleaned = item
            for alt in alternatives where cleaned.hasPrefix(alt) {
                cleaned.removeFirst(alt.count)
                break
            }
            return prefix + cleaned
        }

        let result = lineItems.joined(separator: "\n") + (hadTrailingNewline ? "\n" : "")
        replaceRange(linesRange, with: result, cursorOffsetFromEnd: hadTrailingNewline ? -1 : 0)
    }

    private func replaceRange(
        _ range: NSRange,
        with replacement: String,
        cursorOffsetFromEnd: Int? = nil,
        explicitCursor: Int? = nil,
        explicitRange: NSRange? = nil
    ) {
        guard let tv = textView else { return }
        if tv.shouldChangeText(in: range, replacementString: replacement) {
            tv.textStorage?.replaceCharacters(in: range, with: replacement)
            tv.didChangeText()
            let repLen = (replacement as NSString).length
            if let explicitRange {
                tv.setSelectedRange(explicitRange)
            } else if let explicitCursor {
                tv.setSelectedRange(NSRange(location: explicitCursor, length: 0))
            } else if let offset = cursorOffsetFromEnd {
                tv.setSelectedRange(NSRange(location: max(0, range.location + repLen + offset), length: 0))
            }
            tv.window?.makeFirstResponder(tv)
        }
    }

    // MARK: - In-Note Search

    func updateFindMatches(query: String, scrollToFirst: Bool = false) {
        guard let tv = textView else {
            findMatches = []
            activeMatchIndex = 0
            return
        }
        let trimmed = query.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else {
            findMatches = []
            activeMatchIndex = 0
            tv.activeFindQuery = ""
            tv.activeFindRange = nil
            tv.applyLiveMarkdownStyling()
            return
        }

        let text = tv.string as NSString
        var matches: [NSRange] = []
        var searchRange = NSRange(location: 0, length: text.length)
        while searchRange.location < text.length {
            let found = text.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange)
            if found.location == NSNotFound { break }
            matches.append(found)
            let nextLoc = found.location + max(1, found.length)
            searchRange = NSRange(location: nextLoc, length: text.length - nextLoc)
        }
        findMatches = matches
        if matches.isEmpty {
            activeMatchIndex = 0
            tv.activeFindQuery = trimmed
            tv.activeFindRange = nil
            tv.applyLiveMarkdownStyling()
        } else {
            if activeMatchIndex >= matches.count {
                activeMatchIndex = 0
            }
            let target = matches[activeMatchIndex]
            tv.activeFindQuery = trimmed
            tv.activeFindRange = target
            tv.applyLiveMarkdownStyling()
            if scrollToFirst {
                tv.scrollRangeToVisible(target)
                tv.showFindIndicator(for: target)
            }
        }
    }

    func nextMatch() {
        guard !findMatches.isEmpty, let tv = textView else { return }
        activeMatchIndex = (activeMatchIndex + 1) % findMatches.count
        let target = findMatches[activeMatchIndex]
        tv.activeFindRange = target
        tv.applyLiveMarkdownStyling()
        tv.scrollRangeToVisible(target)
        tv.showFindIndicator(for: target)
    }

    func previousMatch() {
        guard !findMatches.isEmpty, let tv = textView else { return }
        activeMatchIndex = (activeMatchIndex - 1 + findMatches.count) % findMatches.count
        let target = findMatches[activeMatchIndex]
        tv.activeFindRange = target
        tv.applyLiveMarkdownStyling()
        tv.scrollRangeToVisible(target)
        tv.showFindIndicator(for: target)
    }
}

// MARK: - NSViewRepresentable Wrapper

struct NotesRichEditor: NSViewRepresentable {
    let noteId: String
    @Binding var text: String
    @ObservedObject var controller: NoteEditorController
    var onRequestFindBar: () -> Void
    var onOpenWikiLink: (String) -> Void
    var onPasteImage: (NSImage) -> Void
    var onDropFiles: ([URL]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = OrganizaNoteNSTextView()
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = NSSize(width: 0, height: 320)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainerInset = NSSize(width: 24, height: 18)

        let defaultFont = NSFont.systemFont(ofSize: 14.5)
        let defaultColor = NSColor(red: 0.961, green: 0.961, blue: 0.969, alpha: 1.0)
        textView.font = defaultFont
        textView.textColor = defaultColor
        textView.typingAttributes = [
            .font: defaultFont,
            .foregroundColor: defaultColor
        ]
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.insertionPointColor = NSColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 1.0)
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 0.28)
        ]

        textView.delegate = context.coordinator
        textView.onRequestFindBar = onRequestFindBar
        textView.onOpenWikiLink = onOpenWikiLink
        textView.onPasteImage = onPasteImage
        textView.onDropFiles = onDropFiles
        textView.onControllerCommand = { [weak controller] cmd in
            guard let controller else { return }
            switch cmd {
            case .bold: controller.toggleBold()
            case .italic: controller.toggleItalic()
            case .underline: controller.toggleUnderline()
            case .strikethrough: controller.toggleStrikethrough()
            case .highlight: controller.toggleHighlight()
            case .checklist: controller.toggleChecklist()
            }
        }
        textView.registerForDraggedTypes([.fileURL, .png, .tiff])

        textView.string = text
        textView.applyLiveMarkdownStyling()

        scrollView.documentView = textView
        context.coordinator.lastNoteId = noteId
        controller.textView = textView
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let textView = nsView.documentView as? OrganizaNoteNSTextView else { return }
        context.coordinator.parent = self
        textView.onRequestFindBar = onRequestFindBar
        textView.onOpenWikiLink = onOpenWikiLink
        textView.onPasteImage = onPasteImage
        textView.onDropFiles = onDropFiles
        controller.textView = textView

        let noteChanged = context.coordinator.lastNoteId != noteId
        if noteChanged {
            context.coordinator.lastNoteId = noteId
            context.coordinator.isUpdatingFromSwiftUI = true
            textView.string = text
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.undoManager?.removeAllActions()
            textView.applyLiveMarkdownStyling()
            context.coordinator.isUpdatingFromSwiftUI = false
        } else if textView.string != text {
            let prevSel = textView.selectedRange()
            context.coordinator.isUpdatingFromSwiftUI = true
            textView.string = text
            let clampedLoc = min(prevSel.location, (text as NSString).length)
            let clampedLen = min(prevSel.length, max(0, (text as NSString).length - clampedLoc))
            textView.setSelectedRange(NSRange(location: clampedLoc, length: clampedLen))
            textView.applyLiveMarkdownStyling()
            context.coordinator.isUpdatingFromSwiftUI = false
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NotesRichEditor
        var lastNoteId: String = ""
        var isUpdatingFromSwiftUI = false

        init(_ parent: NotesRichEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdatingFromSwiftUI,
                  let textView = notification.object as? OrganizaNoteNSTextView else { return }
            let updated = textView.string
            if parent.text != updated {
                parent.text = updated
            }
            if !textView.hasMarkedText() {
                textView.applyLiveMarkdownStyling()
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? OrganizaNoteNSTextView else { return }
            let range = textView.selectedRange()
            let ns = textView.string as NSString
            let safeRange = NSIntersectionRange(range, NSRange(location: 0, length: ns.length))
            let selected = safeRange.length > 0 ? ns.substring(with: safeRange) : ""
            Task { @MainActor [weak controller = parent.controller] in
                controller?.currentSelection = safeRange
                controller?.selectedText = selected
            }
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            if let str = link as? String, str.hasPrefix("organiza-wiki://") {
                let encoded = String(str.dropFirst("organiza-wiki://".count))
                let title = encoded.removingPercentEncoding ?? encoded
                parent.onOpenWikiLink(title)
                return true
            }
            if let url = link as? URL {
                if url.scheme == "organiza-wiki" {
                    let title = url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    parent.onOpenWikiLink(title)
                    return true
                }
                NSWorkspace.shared.open(url)
                return true
            }
            return false
        }
    }
}

// MARK: - Subclassed NSTextView with Apple-Notes Behaviors

final class OrganizaNoteNSTextView: NSTextView {
    enum ShortcutCommand {
        case bold, italic, underline, strikethrough, highlight, checklist
    }

    var onRequestFindBar: (() -> Void)?
    var onOpenWikiLink: ((String) -> Void)?
    var onPasteImage: ((NSImage) -> Void)?
    var onDropFiles: (([URL]) -> Void)?
    var onControllerCommand: ((ShortcutCommand) -> Void)?

    var activeFindQuery: String = ""
    var activeFindRange: NSRange?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == [.command], let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "b":
                onControllerCommand?(.bold)
                return true
            case "i":
                onControllerCommand?(.italic)
                return true
            case "u":
                onControllerCommand?(.underline)
                return true
            case "f":
                onRequestFindBar?()
                return true
            default:
                break
            }
        } else if flags == [.command, .shift], let chars = event.charactersIgnoringModifiers?.lowercased() {
            switch chars {
            case "k":
                onControllerCommand?(.strikethrough)
                return true
            case "h":
                onControllerCommand?(.highlight)
                return true
            case "l":
                onControllerCommand?(.checklist)
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func paste(_ sender: Any?) {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            onDropFiles?(urls)
            return
        }
        // If clipboard has an image and no plain text (e.g. screenshot / copied image), attach the image
        let hasText = pb.string(forType: .string) != nil
        if !hasText, let img = NSImage(pasteboard: pb) {
            onPasteImage?(img)
            return
        }
        super.paste(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        if let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            let fileURLs = urls.filter { $0.isFileURL }
            if !fileURLs.isEmpty {
                onDropFiles?(fileURLs)
                return true
            }
        }
        if let img = NSImage(pasteboard: pb) {
            onPasteImage?(img)
            return true
        }
        return super.performDragOperation(sender)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let charIdx = characterIndexForInsertion(at: point)
        let ns = string as NSString
        if charIdx < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: charIdx, length: 0))
            let line = ns.substring(with: lineRange)
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            let indentLen = line.count - trimmed.count
            let checkboxStart = lineRange.location + indentLen
            let checkboxEnd = checkboxStart + 6 // "- [ ] "
            if (trimmed.hasPrefix("- [ ]") || trimmed.hasPrefix("- [x]") || trimmed.hasPrefix("- [X]"))
                && charIdx >= checkboxStart && charIdx <= checkboxEnd {
                let markerRange = NSRange(location: checkboxStart, length: 5)
                let nextMarker = trimmed.hasPrefix("- [ ]") ? "- [x]" : "- [ ]"
                if shouldChangeText(in: markerRange, replacementString: nextMarker) {
                    textStorage?.replaceCharacters(in: markerRange, with: nextMarker)
                    didChangeText()
                }
                return
            }
        }
        super.mouseDown(with: event)
    }

    override func insertNewline(_ sender: Any?) {
        let ns = string as NSString
        let sel = selectedRange()
        if sel.length == 0 {
            let lineRange = ns.lineRange(for: sel)
            let fullLine = ns.substring(with: lineRange)
            let lineWithoutNewline = fullLine.hasSuffix("\n") ? String(fullLine.dropLast()) : fullLine

            // Only smart-continue when cursor is at or near the end of line
            if let cont = continuationPrefix(for: lineWithoutNewline) {
                switch cont {
                case .emptyItem(let itemPrefixRangeLen):
                    let prefixRange = NSRange(location: lineRange.location, length: min(itemPrefixRangeLen, (lineWithoutNewline as NSString).length))
                    if shouldChangeText(in: prefixRange, replacementString: "") {
                        textStorage?.replaceCharacters(in: prefixRange, with: "")
                        didChangeText()
                    }
                    return
                case .nextPrefix(let nextPrefix):
                    super.insertNewline(sender)
                    insertText(nextPrefix, replacementRange: selectedRange())
                    return
                }
            }
        }
        super.insertNewline(sender)
    }

    override func insertTab(_ sender: Any?) {
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: sel)
        let line = ns.substring(with: lineRange)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("- [ ]") || trimmed.hasPrefix("- [x]") || trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            let insertRange = NSRange(location: lineRange.location, length: 0)
            if shouldChangeText(in: insertRange, replacementString: "  ") {
                textStorage?.replaceCharacters(in: insertRange, with: "  ")
                didChangeText()
                setSelectedRange(NSRange(location: sel.location + 2, length: sel.length))
                return
            }
        }
        insertText("  ", replacementRange: sel)
    }

    private enum LineContinuation {
        case emptyItem(Int)
        case nextPrefix(String)
    }

    private func continuationPrefix(for line: String) -> LineContinuation? {
        let indent = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
        let rest = String(line.dropFirst(indent.count))

        for marker in ["- [ ] ", "- [x] ", "- [X] "] {
            if rest.hasPrefix(marker) {
                let body = String(rest.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
                if body.isEmpty { return .emptyItem(indent.count + marker.count) }
                return .nextPrefix("\(indent)- [ ] ")
            }
        }
        for marker in ["- ", "* "] {
            if rest.hasPrefix(marker) {
                let body = String(rest.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
                if body.isEmpty { return .emptyItem(indent.count + marker.count) }
                return .nextPrefix("\(indent)\(marker)")
            }
        }
        if rest.hasPrefix("> ") {
            let body = String(rest.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if body.isEmpty { return .emptyItem(indent.count + 2) }
            return .nextPrefix("\(indent)> ")
        }
        if let regex = try? NSRegularExpression(pattern: "^(\\d+)\\.\\s(.*)$"),
           let match = regex.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) {
            let nsRest = rest as NSString
            let numStr = nsRest.substring(with: match.range(at: 1))
            let body = nsRest.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            if body.isEmpty {
                return .emptyItem(indent.count + numStr.count + 2)
            }
            let nextNum = (Int(numStr) ?? 1) + 1
            return .nextPrefix("\(indent)\(nextNum). ")
        }
        return nil
    }

    // MARK: - Live Markdown Syntax Highlighting

    func applyLiveMarkdownStyling() {
        guard let storage = textStorage else { return }
        let fullRange = NSRange(location: 0, length: storage.length)
        guard fullRange.length > 0 else { return }

        let baseFont = NSFont.systemFont(ofSize: 14.5)
        let boldFont = NSFont.systemFont(ofSize: 14.5, weight: .bold)
        let italicFont = NSFont(descriptor: baseFont.fontDescriptor.withSymbolicTraits(.italic), size: 14.5) ?? baseFont
        let monoFont = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular)
        let primaryText = NSColor(red: 0.961, green: 0.961, blue: 0.969, alpha: 1.0)
        let mutedSyntax = NSColor(red: 0.596, green: 0.596, blue: 0.624, alpha: 0.65)
        let secondaryText = NSColor(red: 0.72, green: 0.72, blue: 0.76, alpha: 1.0)
        let blueAccent = NSColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 1.0)
        let amberAccent = NSColor(red: 0.984, green: 0.749, blue: 0.141, alpha: 1.0)
        let greenAccent = NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)

        let savedSelection = selectedRange()
        storage.beginEditing()

        let para = NSMutableParagraphStyle()
        para.lineSpacing = 4
        storage.setAttributes([
            .font: baseFont,
            .foregroundColor: primaryText,
            .paragraphStyle: para
        ], range: fullRange)

        let text = storage.string
        let ns = text as NSString

        // 1. Line-level blocks (Headings, Blockquotes, Checklists, Code blocks)
        var inCodeBlock = false
        var pos = 0
        for line in text.components(separatedBy: "\n") {
            let lineLen = (line as NSString).length
            let lineRange = NSRange(location: pos, length: lineLen)
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                inCodeBlock.toggle()
                storage.addAttributes([
                    .font: monoFont,
                    .foregroundColor: mutedSyntax,
                    .backgroundColor: NSColor.white.withAlphaComponent(0.05)
                ], range: lineRange)
            } else if inCodeBlock {
                storage.addAttributes([
                    .font: monoFont,
                    .foregroundColor: NSColor(red: 0.78, green: 0.88, blue: 0.99, alpha: 1.0),
                    .backgroundColor: NSColor.white.withAlphaComponent(0.045)
                ], range: lineRange)
            } else if line.hasPrefix("# ") {
                storage.addAttributes([.font: NSFont.systemFont(ofSize: 22, weight: .bold)], range: lineRange)
                storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: pos, length: 2))
            } else if line.hasPrefix("## ") {
                storage.addAttributes([.font: NSFont.systemFont(ofSize: 18, weight: .semibold)], range: lineRange)
                storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: pos, length: 3))
            } else if line.hasPrefix("### ") {
                storage.addAttributes([.font: NSFont.systemFont(ofSize: 15.5, weight: .semibold)], range: lineRange)
                storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: pos, length: 4))
            } else if line.hasPrefix("> ") {
                storage.addAttributes([
                    .font: italicFont,
                    .foregroundColor: secondaryText,
                    .backgroundColor: NSColor.white.withAlphaComponent(0.03)
                ], range: lineRange)
                storage.addAttribute(.foregroundColor, value: blueAccent, range: NSRange(location: pos, length: 1))
            } else if trimmed.hasPrefix("- [x]") || trimmed.hasPrefix("- [X]") {
                let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
                if lineLen >= indent + 5 {
                    storage.addAttribute(.foregroundColor, value: greenAccent, range: NSRange(location: pos + indent, length: 5))
                }
                if lineLen > indent + 6 {
                    storage.addAttributes([
                        .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                        .foregroundColor: secondaryText.withAlphaComponent(0.65)
                    ], range: NSRange(location: pos + indent + 6, length: lineLen - indent - 6))
                }
            } else if trimmed.hasPrefix("- [ ]") {
                let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count
                if lineLen >= indent + 5 {
                    storage.addAttribute(.foregroundColor, value: blueAccent, range: NSRange(location: pos + indent, length: 5))
                }
            } else if trimmed.hasPrefix("|") && line.contains("|") {
                storage.addAttribute(.font, value: monoFont, range: lineRange)
            }

            pos += lineLen + 1
        }

        // 2. Inline patterns
        applyRegex("\\*\\*([^\\*\\n]+)\\*\\*", in: ns, storage: storage) { full, inner in
            storage.addAttribute(.font, value: boldFont, range: inner)
            let openLen = inner.location - full.location
            let closeLoc = inner.location + inner.length
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location, length: openLen))
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: closeLoc, length: full.location + full.length - closeLoc))
        }

        applyRegex("(?<!\\*)\\*([^\\*\\n]+)\\*(?!\\*)", in: ns, storage: storage) { full, inner in
            storage.addAttribute(.font, value: italicFont, range: inner)
            let openLen = inner.location - full.location
            let closeLoc = inner.location + inner.length
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location, length: openLen))
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: closeLoc, length: full.location + full.length - closeLoc))
        }

        applyRegex("<u>([^\\n<]+)</u>", in: ns, storage: storage) { full, inner in
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: inner)
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location, length: 3))
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location + full.length - 4, length: 4))
        }

        applyRegex("~~([^~\\n]+)~~", in: ns, storage: storage) { full, inner in
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: inner)
            storage.addAttribute(.foregroundColor, value: secondaryText, range: inner)
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location, length: 2))
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location + full.length - 2, length: 2))
        }

        applyRegex("==([^=\\n]+)==", in: ns, storage: storage) { full, inner in
            storage.addAttribute(.backgroundColor, value: amberAccent.withAlphaComponent(0.28), range: inner)
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location, length: 2))
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location + full.length - 2, length: 2))
        }

        applyRegex("`([^`\\n]+)`", in: ns, storage: storage) { full, inner in
            storage.addAttributes([
                .font: monoFont,
                .backgroundColor: NSColor.white.withAlphaComponent(0.08),
                .foregroundColor: NSColor(red: 0.78, green: 0.89, blue: 1.0, alpha: 1.0)
            ], range: inner)
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location, length: 1))
            storage.addAttribute(.foregroundColor, value: mutedSyntax, range: NSRange(location: full.location + full.length - 1, length: 1))
        }

        // [[Wiki Links]]
        applyRegex("\\[\\[([^\\]\\n]+)\\]\\]", in: ns, storage: storage) { full, inner in
            let title = ns.substring(with: inner)
            let encoded = title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title
            storage.addAttributes([
                .foregroundColor: blueAccent,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .link: "organiza-wiki://\(encoded)"
            ], range: full)
        }

        // #tags
        applyRegex("(?:^|\\s)(#[a-zA-Z0-9_áéíóúÁÉÍÓÚñÑ\\-]{2,32})", in: ns, storage: storage) { _, inner in
            storage.addAttributes([
                .foregroundColor: amberAccent,
                .font: NSFont.systemFont(ofSize: 14.5, weight: .medium)
            ], range: inner)
        }

        // URL links
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            for m in detector.matches(in: text, range: fullRange) {
                if let url = m.url {
                    storage.addAttributes([
                        .link: url,
                        .foregroundColor: blueAccent,
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ], range: m.range)
                }
            }
        }

        // Active Find Highlight
        if !activeFindQuery.isEmpty {
            var sr = fullRange
            while sr.location < ns.length {
                let found = ns.range(of: activeFindQuery, options: [.caseInsensitive, .diacriticInsensitive], range: sr)
                if found.location == NSNotFound { break }
                let isCurrent = activeFindRange == found
                storage.addAttribute(
                    .backgroundColor,
                    value: isCurrent ? amberAccent.withAlphaComponent(0.62) : amberAccent.withAlphaComponent(0.26),
                    range: found
                )
                if isCurrent {
                    storage.addAttribute(.foregroundColor, value: NSColor.black, range: found)
                }
                let next = found.location + max(1, found.length)
                sr = NSRange(location: next, length: ns.length - next)
            }
        }

        storage.endEditing()
        if !hasMarkedText(),
           savedSelection != selectedRange(),
           savedSelection.location + savedSelection.length <= storage.length {
            setSelectedRange(savedSelection)
        }
    }

    private func applyRegex(
        _ pattern: String,
        in text: NSString,
        storage: NSTextStorage,
        handler: (NSRange, NSRange) -> Void
    ) {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
        let matches = regex.matches(in: text as String, range: NSRange(location: 0, length: text.length))
        for m in matches where m.numberOfRanges >= 2 {
            handler(m.range(at: 0), m.range(at: 1))
        }
    }
}

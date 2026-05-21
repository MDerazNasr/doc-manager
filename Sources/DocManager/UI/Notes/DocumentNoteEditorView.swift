import AppKit
import SwiftUI

struct DocumentNoteEditorView: View {
    let note: ResearchNote
    let save: (ResearchNote, Bool) -> Void
    let navigate: (String) -> Void
    let presentation: DocumentNoteEditorPresentation

    @State private var document: NSAttributedString
    @State private var editorFocused = false
    @State private var formatCommand: DocumentNoteRichTextCommand?
    @State private var formatCommandSerial = 0
    @State private var selectedStyle: DocumentNoteTextStyle = .body
    @State private var selectedFontFamily: DocumentNoteFontFamily = .system
    @State private var selectedFontSize: CGFloat = 15

    init(
        note: ResearchNote,
        save: @escaping (ResearchNote, Bool) -> Void,
        navigate: @escaping (String) -> Void,
        presentation: DocumentNoteEditorPresentation = .pane
    ) {
        self.note = note
        self.save = save
        self.navigate = navigate
        self.presentation = presentation
        _document = State(initialValue: DocumentNoteStorage.attributedDocument(from: note))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            toolbar

            ScrollView {
                editorBody
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .onChange(of: note.richTextData) { _, _ in
            syncDocumentIfNeeded()
        }
        .onChange(of: note.markdown) { _, _ in
            syncDocumentIfNeeded()
        }
        .onChange(of: document) { _, _ in
            persistDocument()
        }
    }

    private var toolbar: some View {
        HStack(spacing: AppSpacing.small) {
            Menu {
                ForEach(DocumentNoteTextStyle.allCases) { style in
                    Button(style.title) {
                        selectedStyle = style
                        send(.textStyle(style))
                    }
                }
            } label: {
                toolbarLabel(selectedStyle.title, systemImage: "textformat.size")
            }
            .menuStyle(.borderlessButton)
            .help("Text style")

            Menu {
                ForEach(DocumentNoteFontFamily.allCases) { family in
                    Button(family.title) {
                        selectedFontFamily = family
                        send(.fontFamily(family))
                    }
                }
            } label: {
                toolbarLabel(selectedFontFamily.title, systemImage: "textformat")
            }
            .menuStyle(.borderlessButton)
            .help("Font family")

            Menu {
                ForEach(DocumentNoteTextStyle.availableSizes, id: \.self) { size in
                    Button("\(Int(size))") {
                        selectedFontSize = size
                        send(.fontSize(size))
                    }
                }
            } label: {
                toolbarLabel("\(Int(selectedFontSize))", systemImage: "ruler")
            }
            .menuStyle(.borderlessButton)
            .help("Font size")

            formatButton("B", help: "Bold", command: .bold)
            formatButton("I", help: "Italic", command: .italic)
            formatButton("U", help: "Underline", command: .underline)
            Spacer()
        }
        .font(AppText.caption.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var editorBody: some View {
        switch presentation {
        case .pane:
            DocumentNoteRichTextView(
                text: $document,
                isFocused: $editorFocused,
                command: formatCommand,
                commandSerial: formatCommandSerial,
                navigate: navigate
            )
            .frame(minHeight: 420)
            .padding(AppSpacing.small)
            .background(AppColor.readerBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))

        case .page:
            ZStack {
                AppColor.appBackground

                HStack {
                    Spacer(minLength: AppSpacing.xlarge)

                    DocumentNoteRichTextView(
                        text: $document,
                        isFocused: $editorFocused,
                        command: formatCommand,
                        commandSerial: formatCommandSerial,
                        navigate: navigate
                    )
                    .frame(maxWidth: 820, minHeight: 960, alignment: .topLeading)
                    .padding(.horizontal, 72)
                    .padding(.vertical, 80)
                    .background(AppColor.readerBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: AppRadius.large)
                            .stroke(AppColor.borderMuted, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 18, y: 8)
                    .padding(.vertical, AppSpacing.xlarge)

                    Spacer(minLength: AppSpacing.xlarge)
                }
            }
        }
    }

    private func formatButton(_ title: String, help: String, command: DocumentNoteRichTextCommand) -> some View {
        Button {
            send(command)
        } label: {
            Text(title)
                .font(AppText.caption.weight(.semibold))
                .frame(width: 28, height: 28)
                .appPill()
        }
        .buttonStyle(.plain)
        .disabled(!editorFocused)
        .help(help)
    }

    private func toolbarLabel(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(AppText.caption)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 6)
            .appPill()
    }

    private func send(_ command: DocumentNoteRichTextCommand) {
        formatCommand = command
        formatCommandSerial += 1
    }

    private func persistDocument() {
        DocumentNoteStorage.persist(document: document, to: note)
        note.updatedAt = .now
        save(note, false)
    }

    private func syncDocumentIfNeeded() {
        let expectedData = DocumentNoteStorage.serializedData(from: document)
        let expectedMarkdown = DocumentNoteStorage.previewMarkdown(from: document)
        if note.richTextData == expectedData, note.markdown == expectedMarkdown {
            return
        }

        document = DocumentNoteStorage.attributedDocument(from: note)
    }
}

enum DocumentNoteEditorPresentation {
    case pane
    case page
}

private enum DocumentNoteRichTextCommand {
    case bold
    case italic
    case underline
    case fontSize(CGFloat)
    case fontFamily(DocumentNoteFontFamily)
    case textStyle(DocumentNoteTextStyle)
}

private enum DocumentNoteTextStyle: String, CaseIterable, Identifiable {
    case title
    case heading
    case subheading
    case body

    var id: String { rawValue }

    var title: String {
        switch self {
        case .title: "Title"
        case .heading: "Heading"
        case .subheading: "Subheading"
        case .body: "Body"
        }
    }

    var size: CGFloat {
        switch self {
        case .title: 28
        case .heading: 22
        case .subheading: 18
        case .body: 15
        }
    }

    static let availableSizes: [CGFloat] = [12, 14, 15, 16, 18, 20, 22, 24, 28, 32]
}

private enum DocumentNoteFontFamily: String, CaseIterable, Identifiable {
    case system
    case serif
    case rounded
    case mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .serif: "Serif"
        case .rounded: "Rounded"
        case .mono: "Mono"
        }
    }
}

private struct DocumentNoteRichTextView: NSViewRepresentable {
    @Binding var text: NSAttributedString
    @Binding var isFocused: Bool
    let command: DocumentNoteRichTextCommand?
    let commandSerial: Int
    let navigate: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, isFocused: $isFocused, navigate: navigate)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = FocusTrackingRichTextView()
        textView.delegate = context.coordinator
        textView.onFocus = {
            context.coordinator.isFocused = true
        }
        textView.onBlur = {
            context.coordinator.isFocused = false
        }
        textView.onLinkClick = { link in
            guard let anchor = DocumentNoteStorage.anchor(fromLink: link) else {
                return false
            }
            context.coordinator.navigate(anchor)
            return true
        }
        textView.drawsBackground = false
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFindBar = true
        textView.font = NSFont.preferredFont(forTextStyle: .body)
        textView.textColor = .labelColor
        textView.typingAttributes = [
            .font: NSFont.preferredFont(forTextStyle: .body),
            .foregroundColor: NSColor.labelColor
        ]
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
        textView.textContainerInset = NSSize(width: 0, height: 0)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textStorage?.setAttributedString(text)

        context.coordinator.textView = textView
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else {
            return
        }

        context.coordinator.textView = textView
        let currentText = textView.attributedString()
        if currentText.isEqual(to: text) == false {
            let selection = textView.selectedRange()
            textView.textStorage?.setAttributedString(text)
            if selection.location != NSNotFound, NSMaxRange(selection) <= textView.string.utf16.count {
                textView.setSelectedRange(selection)
            }
        }

        if context.coordinator.handledCommandSerial != commandSerial,
           let command {
            context.coordinator.handledCommandSerial = commandSerial
            context.coordinator.apply(command: command)
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: NSAttributedString
        @Binding var isFocused: Bool
        weak var textView: NSTextView?
        var handledCommandSerial = 0
        var lastSelectedRange = NSRange(location: NSNotFound, length: 0)
        let navigate: (String) -> Void

        init(text: Binding<NSAttributedString>, isFocused: Binding<Bool>, navigate: @escaping (String) -> Void) {
            _text = text
            _isFocused = isFocused
            self.navigate = navigate
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }

            text = textView.attributedString()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }

            let selection = textView.selectedRange()
            guard selection.location != NSNotFound else {
                return
            }

            lastSelectedRange = selection
        }

        func textView(
            _ textView: NSTextView,
            shouldChangeTextIn affectedCharRange: NSRange,
            replacementString: String?
        ) -> Bool {
            guard let replacementString else {
                return true
            }

            if replacementString == " " {
                return handleListPrefixTrigger(in: textView, affectedCharRange: affectedCharRange) == false
            }

            if replacementString == "\n" {
                return handleListContinuation(in: textView, affectedCharRange: affectedCharRange) == false
            }

            return true
        }

        func apply(command: DocumentNoteRichTextCommand) {
            guard let textView,
                  let textStorage = textView.textStorage else {
                return
            }

            textView.window?.makeFirstResponder(textView)
            restoreSelectionIfNeeded(in: textView)

            let range = textView.selectedRange()
            if range.length == 0 {
                textView.typingAttributes = toggledTypingAttributes(current: textView.typingAttributes, command: command)
                return
            }

            switch command {
            case .underline:
                toggleUnderline(in: textStorage, range: range)
            case .bold, .italic:
                toggleFontTrait(command, in: textStorage, range: range)
            case .fontSize(let size):
                applyFontSize(size, in: textStorage, range: range)
            case .fontFamily(let family):
                applyFontFamily(family, in: textStorage, range: range)
            case .textStyle(let style):
                applyTextStyle(style, in: textStorage, range: range)
            }

            textView.setSelectedRange(range)
            lastSelectedRange = range
            text = textView.attributedString()
        }

        private func restoreSelectionIfNeeded(in textView: NSTextView) {
            guard lastSelectedRange.location != NSNotFound,
                  NSMaxRange(lastSelectedRange) <= textView.string.utf16.count else {
                return
            }

            let currentSelection = textView.selectedRange()
            if currentSelection.length == 0 && lastSelectedRange.length > 0 {
                textView.setSelectedRange(lastSelectedRange)
            }
        }

        private func toggledTypingAttributes(
            current: [NSAttributedString.Key: Any],
            command: DocumentNoteRichTextCommand
        ) -> [NSAttributedString.Key: Any] {
            var updated = current

            switch command {
            case .underline:
                let currentStyle = updated[.underlineStyle] as? Int ?? 0
                updated[.underlineStyle] = currentStyle == 0 ? NSUnderlineStyle.single.rawValue : 0
            case .bold, .italic:
                let existingFont = (updated[.font] as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                updated[.font] = toggledFont(for: existingFont, command: command)
            case .fontSize(let size):
                let existingFont = (updated[.font] as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                updated[.font] = font(byReplacing: existingFont, size: size)
            case .fontFamily(let family):
                let existingFont = (updated[.font] as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                updated[.font] = font(byReplacing: existingFont, family: family)
            case .textStyle(let style):
                let existingFont = (updated[.font] as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                updated[.font] = font(byReplacing: existingFont, size: style.size)
            }

            if updated[.foregroundColor] == nil {
                updated[.foregroundColor] = NSColor.labelColor
            }

            return updated
        }

        private func toggleUnderline(in textStorage: NSTextStorage, range: NSRange) {
            let hasUnderline = textStorage.attribute(.underlineStyle, at: max(range.location, 0), effectiveRange: nil) as? Int ?? 0
            let nextValue = hasUnderline == 0 ? NSUnderlineStyle.single.rawValue : 0
            textStorage.addAttribute(.underlineStyle, value: nextValue, range: range)
        }

        private func toggleFontTrait(_ command: DocumentNoteRichTextCommand, in textStorage: NSTextStorage, range: NSRange) {
            let fontManager = NSFontManager.shared
            textStorage.beginEditing()
            textStorage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                let currentFont = (value as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                let updatedFont = toggledFont(for: currentFont, command: command, fontManager: fontManager)
                textStorage.addAttribute(.font, value: updatedFont, range: subrange)
            }
            textStorage.endEditing()
        }

        private func toggledFont(
            for font: NSFont,
            command: DocumentNoteRichTextCommand,
            fontManager: NSFontManager = .shared
        ) -> NSFont {
            let trait: NSFontTraitMask
            switch command {
            case .bold:
                trait = .boldFontMask
            case .italic:
                trait = .italicFontMask
            case .underline, .fontSize, .fontFamily, .textStyle:
                return font
            }

            if fontManager.traits(of: font).contains(trait) {
                return fontManager.convert(font, toNotHaveTrait: trait)
            }

            return fontManager.convert(font, toHaveTrait: trait)
        }

        private func applyFontSize(_ size: CGFloat, in textStorage: NSTextStorage, range: NSRange) {
            textStorage.beginEditing()
            textStorage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                let currentFont = (value as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                textStorage.addAttribute(.font, value: font(byReplacing: currentFont, size: size), range: subrange)
            }
            textStorage.endEditing()
        }

        private func applyFontFamily(_ family: DocumentNoteFontFamily, in textStorage: NSTextStorage, range: NSRange) {
            textStorage.beginEditing()
            textStorage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                let currentFont = (value as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                textStorage.addAttribute(.font, value: font(byReplacing: currentFont, family: family), range: subrange)
            }
            textStorage.endEditing()
        }

        private func applyTextStyle(_ style: DocumentNoteTextStyle, in textStorage: NSTextStorage, range: NSRange) {
            textStorage.beginEditing()
            textStorage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
                let currentFont = (value as? NSFont) ?? NSFont.preferredFont(forTextStyle: .body)
                let family = inferredFamily(for: currentFont)
                let updatedFont = font(byReplacing: currentFont, size: style.size, family: family)
                textStorage.addAttribute(.font, value: updatedFont, range: subrange)
            }
            textStorage.endEditing()
        }

        private func font(byReplacing font: NSFont, size: CGFloat? = nil, family: DocumentNoteFontFamily? = nil) -> NSFont {
            let fontManager = NSFontManager.shared
            let traits = fontManager.traits(of: font)
            let targetSize = size ?? font.pointSize
            let targetFamily = family ?? inferredFamily(for: font)
            var rebuilt = baseFont(size: targetSize, family: targetFamily)

            if traits.contains(.boldFontMask) {
                rebuilt = fontManager.convert(rebuilt, toHaveTrait: .boldFontMask)
            }
            if traits.contains(.italicFontMask) {
                rebuilt = fontManager.convert(rebuilt, toHaveTrait: .italicFontMask)
            }

            return rebuilt
        }

        private func baseFont(size: CGFloat, family: DocumentNoteFontFamily) -> NSFont {
            switch family {
            case .system:
                return NSFont.systemFont(ofSize: size)
            case .serif:
                return NSFont(descriptor: .preferredFontDescriptor(forTextStyle: .body).withDesign(.serif) ?? .preferredFontDescriptor(forTextStyle: .body), size: size) ?? NSFont.systemFont(ofSize: size)
            case .rounded:
                return NSFont(descriptor: .preferredFontDescriptor(forTextStyle: .body).withDesign(.rounded) ?? .preferredFontDescriptor(forTextStyle: .body), size: size) ?? NSFont.systemFont(ofSize: size)
            case .mono:
                return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
            }
        }

        private func inferredFamily(for font: NSFont) -> DocumentNoteFontFamily {
            if font.fontDescriptor.symbolicTraits.contains(.monoSpace) {
                return .mono
            }
            return .system
        }

        private func handleListPrefixTrigger(in textView: NSTextView, affectedCharRange: NSRange) -> Bool {
            let nsString = textView.string as NSString
            let paragraphRange = nsString.paragraphRange(for: NSRange(location: affectedCharRange.location, length: 0))
            let lineRange = lineContentRange(in: nsString, paragraphRange: paragraphRange)
            let currentLine = nsString.substring(with: lineRange)

            if currentLine == "-" || currentLine == "+" {
                replaceCharacters(in: textView, range: lineRange, with: "• ")
                return true
            }

            if matchesOrderedListPrefix(currentLine) || matchesAlphabeticListPrefix(currentLine) {
                replaceCharacters(in: textView, range: lineRange, with: "\(currentLine) ")
                return true
            }

            return false
        }

        private func handleListContinuation(in textView: NSTextView, affectedCharRange: NSRange) -> Bool {
            let nsString = textView.string as NSString
            let paragraphRange = nsString.paragraphRange(for: NSRange(location: affectedCharRange.location, length: 0))
            let lineRange = lineContentRange(in: nsString, paragraphRange: paragraphRange)
            let currentLine = nsString.substring(with: lineRange)

            if currentLine == "•" || currentLine == "• " {
                replaceCharacters(in: textView, range: lineRange, with: "")
                return true
            }

            if currentLine.hasPrefix("• ") {
                insertText(in: textView, range: affectedCharRange, text: "\n• ")
                return true
            }

            if let nextNumber = nextOrderedListPrefix(for: currentLine) {
                if orderedListHasContent(currentLine, prefix: nextNumber.currentPrefix) {
                    insertText(in: textView, range: affectedCharRange, text: "\n\(nextNumber.nextPrefix) ")
                } else {
                    replaceCharacters(in: textView, range: lineRange, with: "")
                }
                return true
            }

            if let nextLetter = nextAlphabeticListPrefix(for: currentLine) {
                if orderedListHasContent(currentLine, prefix: nextLetter.currentPrefix) {
                    insertText(in: textView, range: affectedCharRange, text: "\n\(nextLetter.nextPrefix) ")
                } else {
                    replaceCharacters(in: textView, range: lineRange, with: "")
                }
                return true
            }

            return false
        }

        private func replaceCharacters(in textView: NSTextView, range: NSRange, with replacement: String) {
            textView.textStorage?.replaceCharacters(in: range, with: replacement)
            let cursorLocation = range.location + (replacement as NSString).length
            textView.setSelectedRange(NSRange(location: cursorLocation, length: 0))
            lastSelectedRange = textView.selectedRange()
            text = textView.attributedString()
        }

        private func insertText(in textView: NSTextView, range: NSRange, text insertedText: String) {
            textView.textStorage?.replaceCharacters(in: range, with: insertedText)
            let cursorLocation = range.location + (insertedText as NSString).length
            textView.setSelectedRange(NSRange(location: cursorLocation, length: 0))
            lastSelectedRange = textView.selectedRange()
            text = textView.attributedString()
        }

        private func matchesOrderedListPrefix(_ line: String) -> Bool {
            line.range(of: #"^\d+\.$"#, options: .regularExpression) != nil
        }

        private func matchesAlphabeticListPrefix(_ line: String) -> Bool {
            line.range(of: #"^[A-Za-z]\.$"#, options: .regularExpression) != nil
        }

        private func nextOrderedListPrefix(for line: String) -> (currentPrefix: String, nextPrefix: String)? {
            guard let match = line.range(of: #"^(\d+)\.\s*"#, options: .regularExpression) else {
                return nil
            }

            let prefix = String(line[match]).trimmingCharacters(in: .whitespacesAndNewlines)
            let numberText = prefix.replacingOccurrences(of: ".", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            guard let currentNumber = Int(numberText) else {
                return nil
            }

            return ("\(currentNumber).", "\(currentNumber + 1).")
        }

        private func nextAlphabeticListPrefix(for line: String) -> (currentPrefix: String, nextPrefix: String)? {
            guard let match = line.range(of: #"^([A-Za-z])\.\s*"#, options: .regularExpression) else {
                return nil
            }

            let prefix = String(line[match]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let letter = prefix.first,
                  let scalar = letter.unicodeScalars.first else {
                return nil
            }

            let nextScalarValue: UInt32
            switch scalar.value {
            case 65...89, 97...121:
                nextScalarValue = scalar.value + 1
            default:
                nextScalarValue = scalar.value
            }

            guard let nextScalar = UnicodeScalar(nextScalarValue) else {
                return nil
            }

            return ("\(letter).", "\(Character(nextScalar)).")
        }

        private func orderedListHasContent(_ line: String, prefix: String) -> Bool {
            line
                .replacingOccurrences(of: prefix, with: "", options: .anchored)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty == false
        }

        private func lineContentRange(in string: NSString, paragraphRange: NSRange) -> NSRange {
            var length = paragraphRange.length
            while length > 0 {
                let trailingCharacter = string.substring(with: NSRange(location: paragraphRange.location + length - 1, length: 1))
                if trailingCharacter == "\n" || trailingCharacter == "\r" {
                    length -= 1
                } else {
                    break
                }
            }
            return NSRange(location: paragraphRange.location, length: length)
        }
    }
}

private final class FocusTrackingRichTextView: NSTextView {
    var onFocus: (() -> Void)?
    var onBlur: (() -> Void)?
    var onLinkClick: ((Any) -> Bool)?

    override func becomeFirstResponder() -> Bool {
        let becameFirstResponder = super.becomeFirstResponder()
        if becameFirstResponder {
            onFocus?()
        }
        return becameFirstResponder
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onBlur?()
        }
        return resigned
    }

    override func clicked(onLink link: Any, at charIndex: Int) {
        if let onLinkClick, onLinkClick(link) {
            return
        }
        super.clicked(onLink: link, at: charIndex)
    }
}

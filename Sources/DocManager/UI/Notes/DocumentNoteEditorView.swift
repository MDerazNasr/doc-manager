import AppKit
import SwiftUI

struct DocumentNoteEditorView: View {
    let note: ResearchNote
    let save: (ResearchNote, Bool) -> Void
    let navigate: (String) -> Void

    @State private var activeSectionID: UUID?
    @State private var formatCommand: DocumentNoteRichTextCommand?
    @State private var formatCommandSerial = 0
    @State private var sections: [DocumentNoteSectionModel]

    init(
        note: ResearchNote,
        save: @escaping (ResearchNote, Bool) -> Void,
        navigate: @escaping (String) -> Void
    ) {
        self.note = note
        self.save = save
        self.navigate = navigate
        _sections = State(initialValue: DocumentNoteStorage.sections(from: note))
    }

    var body: some View {
        if sections.isEmpty {
            Text("Add a selection to start the document note.")
                .font(AppText.caption)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: AppSpacing.medium) {
                HStack(spacing: AppSpacing.xsmall) {
                    formatButton("B", help: "Bold", command: .bold)
                    formatButton("I", help: "Italic", command: .italic)
                    formatButton("U", help: "Underline", command: .underline)
                    Spacer()
                }
                .font(AppText.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: AppSpacing.medium) {
                        ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                            DocumentNoteEditorSectionView(
                                number: index + 1,
                                section: section,
                                canMoveUp: index > 0,
                                canMoveDown: index < sections.count - 1,
                                noteText: Binding(
                                    get: { section.body },
                                    set: { newBody in
                                        updateSectionBody(at: index, body: newBody)
                                    }
                                ),
                                activeSectionID: $activeSectionID,
                                command: activeSectionID == section.id ? formatCommand : nil,
                                commandSerial: activeSectionID == section.id ? formatCommandSerial : 0,
                                navigate: navigate,
                                moveUp: {
                                    moveSection(from: index, to: index - 1)
                                },
                                moveDown: {
                                    moveSection(from: index, to: index + 1)
                                }
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .onChange(of: note.richTextData) { _, _ in
                syncSectionsIfNeeded()
            }
            .onChange(of: note.markdown) { _, _ in
                syncSectionsIfNeeded()
            }
        }
    }

    private func updateSectionBody(at index: Int, body: NSAttributedString) {
        guard sections.indices.contains(index) else {
            return
        }

        sections[index].body = body
        persistSections()
    }

    private func moveSection(from sourceIndex: Int, to destinationIndex: Int) {
        guard sections.indices.contains(sourceIndex),
              sections.indices.contains(destinationIndex) else {
            return
        }

        sections.swapAt(sourceIndex, destinationIndex)
        persistSections()
    }

    private func formatButton(_ title: String, help: String, command: DocumentNoteRichTextCommand) -> some View {
        Button {
            formatCommand = command
            formatCommandSerial += 1
        } label: {
            Text(title)
                .frame(width: 24, height: 24)
                .background(AppColor.rowHover)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(activeSectionID == nil)
        .help(help)
    }

    private func persistSections() {
        DocumentNoteStorage.persist(sections: sections, to: note)
        note.updatedAt = .now
        save(note, false)
    }

    private func syncSectionsIfNeeded() {
        let expectedData = DocumentNoteStorage.serializedData(from: sections)
        if note.richTextData == expectedData,
           note.markdown == DocumentNoteStorage.previewMarkdown(from: sections) {
            return
        }

        let loadedSections = DocumentNoteStorage.sections(from: note)
        sections = loadedSections

        if let activeSectionID,
           sections.contains(where: { $0.id == activeSectionID }) == false {
            self.activeSectionID = nil
        }
    }
}

private struct DocumentNoteEditorSectionView: View {
    let number: Int
    let section: DocumentNoteSectionModel
    let canMoveUp: Bool
    let canMoveDown: Bool
    @Binding var noteText: NSAttributedString
    @Binding var activeSectionID: UUID?
    let command: DocumentNoteRichTextCommand?
    let commandSerial: Int
    let navigate: (String) -> Void
    let moveUp: () -> Void
    let moveDown: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack(spacing: AppSpacing.small) {
                Text("\(number).")
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
                    .frame(width: 22, alignment: .trailing)

                Button {
                    navigate(section.anchor)
                } label: {
                    Text(section.anchor)
                        .font(AppText.monoCaption)
                        .foregroundStyle(Color.accentColor)
                        .underline()
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help("Jump to PDF reference")

                Spacer()

                Button(action: moveUp) {
                    Image(systemName: "arrow.up")
                }
                .disabled(!canMoveUp)
                .help("Move reference up")

                Button(action: moveDown) {
                    Image(systemName: "arrow.down")
                }
                .disabled(!canMoveDown)
                .help("Move reference down")
            }

            DocumentNoteRichTextView(
                text: $noteText,
                sectionID: section.id,
                activeSectionID: $activeSectionID,
                command: command,
                commandSerial: commandSerial
            )
            .frame(minHeight: 96, maxHeight: 180)
            .padding(AppSpacing.xsmall)
            .background(AppColor.readerBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
        }
        .padding(AppSpacing.small)
        .background(AppColor.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }
}

private enum DocumentNoteRichTextCommand {
    case bold
    case italic
    case underline
}

private struct DocumentNoteRichTextView: NSViewRepresentable {
    @Binding var text: NSAttributedString
    let sectionID: UUID
    @Binding var activeSectionID: UUID?
    let command: DocumentNoteRichTextCommand?
    let commandSerial: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, activeSectionID: $activeSectionID, sectionID: sectionID)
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
            context.coordinator.activeSectionID = context.coordinator.sectionID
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
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false

        let currentText = textView.attributedString()
        if currentText.isEqual(to: text) == false {
            textView.textStorage?.setAttributedString(text)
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
        @Binding var activeSectionID: UUID?
        weak var textView: NSTextView?
        var handledCommandSerial = 0
        let sectionID: UUID

        init(text: Binding<NSAttributedString>, activeSectionID: Binding<UUID?>, sectionID: UUID) {
            _text = text
            _activeSectionID = activeSectionID
            self.sectionID = sectionID
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }

            activeSectionID = sectionID
            text = textView.attributedString()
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
            activeSectionID = sectionID

            let range = textView.selectedRange()
            if range.length == 0 {
                let updatedTypingAttributes = toggledTypingAttributes(
                    current: textView.typingAttributes,
                    command: command
                )
                textView.typingAttributes = updatedTypingAttributes
                return
            }

            switch command {
            case .underline:
                toggleUnderline(in: textStorage, range: range)
            case .bold, .italic:
                toggleFontTrait(command, in: textStorage, range: range)
            }

            text = textView.attributedString()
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
            }

            return updated
        }

        private func toggleUnderline(in textStorage: NSTextStorage, range: NSRange) {
            let hasUnderline = textStorage.attribute(.underlineStyle, at: max(range.location, 0), effectiveRange: nil) as? Int ?? 0
            let nextValue = hasUnderline == 0 ? NSUnderlineStyle.single.rawValue : 0
            textStorage.addAttribute(.underlineStyle, value: nextValue, range: range)
        }

        private func toggleFontTrait(
            _ command: DocumentNoteRichTextCommand,
            in textStorage: NSTextStorage,
            range: NSRange
        ) {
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
            case .underline:
                return font
            }

            if fontManager.traits(of: font).contains(trait) {
                return fontManager.convert(font, toNotHaveTrait: trait)
            }

            return fontManager.convert(font, toHaveTrait: trait)
        }

        private func handleListPrefixTrigger(
            in textView: NSTextView,
            affectedCharRange: NSRange
        ) -> Bool {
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

        private func handleListContinuation(
            in textView: NSTextView,
            affectedCharRange: NSRange
        ) -> Bool {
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

        private func replaceCharacters(
            in textView: NSTextView,
            range: NSRange,
            with replacement: String
        ) {
            textView.textStorage?.replaceCharacters(in: range, with: replacement)
            let cursorLocation = range.location + (replacement as NSString).length
            textView.setSelectedRange(NSRange(location: cursorLocation, length: 0))
            text = textView.attributedString()
        }

        private func insertText(
            in textView: NSTextView,
            range: NSRange,
            text insertedText: String
        ) {
            textView.textStorage?.replaceCharacters(in: range, with: insertedText)
            let cursorLocation = range.location + (insertedText as NSString).length
            textView.setSelectedRange(NSRange(location: cursorLocation, length: 0))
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

    override func becomeFirstResponder() -> Bool {
        let becameFirstResponder = super.becomeFirstResponder()
        if becameFirstResponder {
            onFocus?()
        }
        return becameFirstResponder
    }
}

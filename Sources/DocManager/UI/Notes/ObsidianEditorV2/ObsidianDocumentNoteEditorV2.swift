import SwiftUI

struct ObsidianDocumentNoteEditorV2: View {
    @EnvironmentObject private var appState: AppState
    let note: ResearchNote
    let save: (ResearchNote, Bool) -> Void
    let presentation: ObsidianDocumentNotePresentationV2
    let focusRequestID: Int

    @State private var markdown: String
    @State private var cursorLine = 1
    @State private var cursorColumn = 1
    @State private var editorFocused = false
    @State private var zoomScale: CGFloat = 1.0
    @State private var fontFamily: ObsidianEditorFontFamilyV2 = .system
    @State private var fontSize: CGFloat = 15
    @State private var currentMode: DocumentEditorMode = .normal
    @State private var command: ObsidianEditorCommandV2?
    @State private var commandSerial = 0

    init(
        note: ResearchNote,
        save: @escaping (ResearchNote, Bool) -> Void,
        presentation: ObsidianDocumentNotePresentationV2 = .pane,
        focusRequestID: Int = 0
    ) {
        self.note = note
        self.save = save
        self.presentation = presentation
        self.focusRequestID = focusRequestID
        _markdown = State(initialValue: Self.initialMarkdown(for: note))
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            AppDivider()
            editorSurface
            statusBar
        }
        .background(AppColor.readerBackground)
        .clipShape(RoundedRectangle(cornerRadius: presentation == .page ? AppRadius.large : AppRadius.small))
        .overlay(
            RoundedRectangle(cornerRadius: presentation == .page ? AppRadius.large : AppRadius.small)
                .stroke(AppColor.borderMuted, lineWidth: 1)
        )
        .onChange(of: markdown) { _, value in
            note.markdown = value
            note.richTextData = nil
            note.updatedAt = .now
            save(note, false)
        }
        .onChange(of: note.markdown) { _, _ in
            let incoming = Self.initialMarkdown(for: note)
            if incoming != markdown {
                markdown = incoming
            }
        }
        .onChange(of: appState.documentToolbarActivationSerial) { _, _ in
            executeToolbarActivation()
        }
    }

    private var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.small) {
                toolButton("magnifyingglass", help: "Find", selection: .find) { send(.find) }
                toolButton("arrow.uturn.backward", help: "Undo", selection: .undo) { send(.undo) }
                toolButton("arrow.uturn.forward", help: "Redo", selection: .redo) { send(.redo) }
                divider
                popupButton("\(Int(zoomScale * 100))%", selection: .zoom) { openPopup(.zoom) }
                popupButton(currentStyle.title, selection: .style) { openPopup(.style) }
                popupButton(fontFamily.title, selection: .fontFamily) { openPopup(.fontFamily) }
                popupButton("\(Int(fontSize))", selection: .fontSize) { openPopup(.fontSize) }
                divider
                textButton("B", help: "Bold", selection: .bold) { send(.bold) }
                textButton("I", help: "Italic", selection: .italic) { send(.italic) }
                textButton("U", help: "Underline", selection: .underline) { send(.underline) }
                toolButton("link", help: "Insert Link", selection: .link) { send(.insertLink) }
                toolButton("ellipsis", help: "More", selection: .more) { openPopup(.more) }
            }
            .padding(.horizontal, AppSpacing.medium)
            .padding(.vertical, AppSpacing.small)
        }
        .overlay(alignment: .bottomLeading) {
            if let popup = appState.documentToolbarPopup, isToolbarFocused {
                toolbarPopup(popup)
                    .offset(x: popupXOffset(for: popup), y: 42)
            }
        }
    }

    @ViewBuilder
    private var editorSurface: some View {
        switch presentation {
        case .pane:
            editor.frame(minHeight: 460)
        case .page:
            ZStack {
                AppColor.appBackground
                HStack {
                    Spacer(minLength: AppSpacing.xlarge)
                    editor
                        .frame(maxWidth: 860, minHeight: 980)
                        .background(AppColor.readerBackground)
                        .overlay(RoundedRectangle(cornerRadius: AppRadius.large).stroke(AppColor.borderMuted, lineWidth: 1))
                        .shadow(color: .black.opacity(0.08), radius: 18, y: 8)
                        .padding(.vertical, AppSpacing.xlarge)
                    Spacer(minLength: AppSpacing.xlarge)
                }
            }
        }
    }

    private var editor: some View {
        ObsidianDocumentNoteWebViewV2(
            text: $markdown,
            zoomScale: $zoomScale,
            fontFamily: $fontFamily,
            fontSize: $fontSize,
            focusRequestID: focusRequestID,
            focusMode: appState.documentNoteFocusMode,
            command: command,
            commandSerial: commandSerial,
            onCursorChange: { line, column in
                cursorLine = line
                cursorColumn = column
            },
            onModeChange: { mode in
                currentMode = mode
                appState.setDocumentEditorMode(mode)
            },
            onFocusChanged: { focused in
                editorFocused = focused
                if focused {
                    appState.focusedZone = .right
                    appState.rightZoneLayer = .content
                    appState.rightDocumentLayer = .editor
                    appState.documentToolbarPopup = nil
                    if currentMode == .insert {
                        appState.zoneTypingContext = .documentNoteEditor
                    }
                } else if appState.zoneTypingContext == .documentNoteEditor {
                    appState.zoneTypingContext = nil
                }
            }
        )
    }

    private var statusBar: some View {
        HStack(spacing: AppSpacing.small) {
            Text("Markdown").font(AppText.monoCaption).foregroundStyle(.secondary)
            Circle().fill(editorFocused ? Color.green : AppColor.borderMuted).frame(width: 6, height: 6)
            Text(editorFocused ? "Focused" : "Idle").font(AppText.monoCaption).foregroundStyle(.secondary)
            Text(currentModeTitle).font(AppText.monoCaption).foregroundStyle(.secondary)
            Spacer()
            Text("Ln \(cursorLine), Col \(cursorColumn)").font(AppText.monoCaption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, AppSpacing.medium)
        .padding(.vertical, AppSpacing.small)
        .background(AppColor.panelBackground)
    }

    private var isToolbarFocused: Bool {
        appState.focusedZone == .right &&
        appState.rightZoneLayer == .content &&
        appState.rightDocumentLayer == .toolbar
    }

    private var currentModeTitle: String {
        switch currentMode {
        case .insert: return "Insert"
        case .visual: return "Visual"
        case .normal: return "Normal"
        }
    }

    private var currentStyle: ObsidianEditorTextStyleV2 {
        let firstLine = markdown.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        if firstLine.hasPrefix("# ") { return .heading }
        if firstLine.hasPrefix("## ") { return .subheading }
        return .body
    }

    private var moreEntries: [(String, ObsidianEditorCommandV2)] {
        [
            ("Heading 1", .style(.heading)),
            ("Heading 2", .style(.subheading)),
            ("Bulleted list", .bulletedList),
            ("Numbered list", .numberedList),
            ("Checklist", .checklist),
            ("Increase indent", .indent),
            ("Decrease indent", .outdent),
            ("Align center", .align(.center)),
            ("Clear formatting", .clearFormatting)
        ]
    }

    private func toolButton(_ icon: String, help: String, selection: DocumentToolbarSelection, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
                .appPill(selected: isToolbarFocused && appState.documentToolbarSelection == selection)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func textButton(_ title: String, help: String, selection: DocumentToolbarSelection, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppText.caption.weight(.semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
                .appPill(selected: isToolbarFocused && appState.documentToolbarSelection == selection)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func popupButton(_ title: String, selection: DocumentToolbarSelection, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .font(AppText.caption)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 6)
            .appPill(selected: isToolbarFocused && appState.documentToolbarSelection == selection)
        }
        .buttonStyle(.plain)
    }

    private var divider: some View {
        Rectangle().fill(AppColor.borderMuted).frame(width: 1, height: 24).padding(.horizontal, 2)
    }

    private func openPopup(_ popup: DocumentToolbarPopupKind) {
        appState.focusedZone = .right
        appState.rightZoneLayer = .content
        appState.rightDocumentLayer = .toolbar
        appState.documentToolbarPopup = popup
        switch popup {
        case .zoom:
            let values: [CGFloat] = [0.5, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]
            appState.documentToolbarPopupSelectionIndex = values.firstIndex(where: { abs($0 - zoomScale) < 0.001 }) ?? 3
        case .style:
            appState.documentToolbarPopupSelectionIndex = ObsidianEditorTextStyleV2.allCases.firstIndex(of: currentStyle) ?? 0
        case .fontFamily:
            appState.documentToolbarPopupSelectionIndex = ObsidianEditorFontFamilyV2.allCases.firstIndex(of: fontFamily) ?? 0
        case .fontSize:
            appState.documentToolbarPopupSelectionIndex = ObsidianEditorTextStyleV2.availableSizes.firstIndex(of: fontSize) ?? 2
        case .more:
            appState.documentToolbarPopupSelectionIndex = 0
        }
    }

    private func executeToolbarActivation() {
        guard isToolbarFocused, appState.selectedRightNoteTab?.kind == .documentNote else { return }
        if let popup = appState.documentToolbarPopup {
            applyPopupSelection(popup)
            return
        }
        switch appState.documentToolbarSelection {
        case .find: send(.find)
        case .undo: send(.undo)
        case .redo: send(.redo)
        case .zoom: openPopup(.zoom)
        case .style: openPopup(.style)
        case .fontFamily: openPopup(.fontFamily)
        case .fontSize: openPopup(.fontSize)
        case .bold: send(.bold)
        case .italic: send(.italic)
        case .underline: send(.underline)
        case .link: send(.insertLink)
        case .more: openPopup(.more)
        default: break
        }
    }

    private func applyPopupSelection(_ popup: DocumentToolbarPopupKind) {
        switch popup {
        case .zoom:
            let values: [CGFloat] = [0.5, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0]
            if values.indices.contains(appState.documentToolbarPopupSelectionIndex) {
                zoomScale = values[appState.documentToolbarPopupSelectionIndex]
            }
        case .style:
            let values = ObsidianEditorTextStyleV2.allCases
            if values.indices.contains(appState.documentToolbarPopupSelectionIndex) {
                send(.style(values[appState.documentToolbarPopupSelectionIndex]))
            }
        case .fontFamily:
            let values = ObsidianEditorFontFamilyV2.allCases
            if values.indices.contains(appState.documentToolbarPopupSelectionIndex) {
                fontFamily = values[appState.documentToolbarPopupSelectionIndex]
                send(.setFontFamily(fontFamily))
            }
        case .fontSize:
            let values = ObsidianEditorTextStyleV2.availableSizes
            if values.indices.contains(appState.documentToolbarPopupSelectionIndex) {
                fontSize = values[appState.documentToolbarPopupSelectionIndex]
                send(.setFontSize(fontSize))
            }
        case .more:
            if moreEntries.indices.contains(appState.documentToolbarPopupSelectionIndex) {
                send(moreEntries[appState.documentToolbarPopupSelectionIndex].1)
            }
        }
        appState.documentToolbarPopup = nil
    }

    @ViewBuilder
    private func toolbarPopup(_ popup: DocumentToolbarPopupKind) -> some View {
        let entries = popupEntries(for: popup)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(entries.enumerated()), id: \.offset) { index, label in
                Text(label)
                    .font(AppText.caption)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 6)
                    .background(index == appState.documentToolbarPopupSelectionIndex ? Color.green.opacity(0.18) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
            }
        }
        .padding(6)
        .frame(width: popup == .fontFamily ? 220 : 180, alignment: .leading)
        .background(AppColor.panelBackground)
        .overlay(RoundedRectangle(cornerRadius: AppRadius.medium).stroke(AppColor.borderMuted, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
    }

    private func popupEntries(for popup: DocumentToolbarPopupKind) -> [String] {
        switch popup {
        case .zoom:
            return [50, 75, 90, 100, 110, 125, 150, 175, 200].map { "\($0)%" }
        case .style:
            return ObsidianEditorTextStyleV2.allCases.map(\.title)
        case .fontFamily:
            return ObsidianEditorFontFamilyV2.allCases.map(\.title)
        case .fontSize:
            return ObsidianEditorTextStyleV2.availableSizes.map { "\(Int($0))" }
        case .more:
            return moreEntries.map(\.0)
        }
    }

    private func popupXOffset(for popup: DocumentToolbarPopupKind) -> CGFloat {
        switch popup {
        case .zoom: return 116
        case .style: return 176
        case .fontFamily: return 294
        case .fontSize: return 452
        case .more: return 690
        }
    }

    private func send(_ command: ObsidianEditorCommandV2) {
        appState.focusedZone = .right
        appState.rightZoneLayer = .content
        if appState.rightDocumentLayer != .editor {
            appState.rightDocumentLayer = .toolbar
        }
        commandSerial += 1
        self.command = command
    }

    private static func initialMarkdown(for note: ResearchNote) -> String {
        let source = note.markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if !source.isEmpty {
            return stripLegacyHeader(from: source)
        }
        return DocumentNoteStorage.plainText(from: note)
    }

    private static func stripLegacyHeader(from markdown: String) -> String {
        let header = "# Document Note"
        if markdown == header { return "" }
        if markdown.hasPrefix(header + "\n\n") {
            return String(markdown.dropFirst((header + "\n\n").count))
        }
        if markdown.hasPrefix(header + "\n") {
            return String(markdown.dropFirst((header + "\n").count))
        }
        return markdown
    }
}

import AppKit
import SwiftUI
import SwiftData

struct ReaderWorkspaceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]
    let showsWorkspaceHeader: Bool

    private var selectedKnowledgeObject: KnowledgeObject? {
        guard let selectedID = appState.selectedKnowledgeObjectID else {
            return nil
        }

        return knowledgeObjects.first { $0.id == selectedID }
    }

    private var noteTabs: [SelectionWorkItem] {
        appState.selectionWorkItems.filter { item in
            item.kind == .documentNote || item.kind == .explanation || item.kind == .documentChat
        }
    }

    private var selectedNoteTab: SelectionWorkItem? {
        if let selectedID = appState.selectedSelectionWorkItemID,
           let item = noteTabs.first(where: { $0.id == selectedID }) {
            return item
        }

        return noteTabs.first
    }

    private var expandedNoteTab: SelectionWorkItem? {
        guard let expandedID = appState.expandedSelectionWorkItemID else {
            return nil
        }

        return noteTabs.first(where: { $0.id == expandedID })
    }

    init(showsWorkspaceHeader: Bool = true) {
        self.showsWorkspaceHeader = showsWorkspaceHeader
    }

    var body: some View {
        if showsWorkspaceHeader {
            VStack(spacing: 0) {
                workspaceHeader
                    .padding(AppSpacing.large)

                AppDivider()

                readerContent
            }
        } else {
            readerContent
        }
    }

    private var workspaceHeader: some View {
        HStack(alignment: .center, spacing: AppSpacing.medium) {
            PanelHeader(
                title: selectedKnowledgeObject?.title ?? appState.selectedSection.title,
                subtitle: headerSubtitle
            )

            Spacer()

            if appState.selectedSection == .reader {
                HStack(spacing: AppSpacing.small) {
                    ForEach([WorkspaceMode.navigation, .selection, .annotation, .insert], id: \.self) { mode in
                        Button {
                            appState.setMode(mode)
                        } label: {
                            Image(systemName: mode.symbolName)
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                                .appPill(selected: appState.activeMode == mode)
                        }
                        .buttonStyle(.plain)
                        .help(mode.title)
                    }
                }
            }
        }
    }

    private var headerSubtitle: String {
        if let selectedKnowledgeObject {
            return selectedKnowledgeObject.detail
        }

        return appState.selectedSection.title
    }

    private var readerContent: some View {
        VStack(spacing: 0) {
            PDFReaderToolbarView()

            AppDivider()

            if appState.activeMode == .annotation {
                AnnotationToolbarView()

                AppDivider()
            }

            if appState.pdfSelectionContext != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    PDFSelectionPanelView(knowledgeObject: selectedKnowledgeObject)
                        .padding(AppSpacing.large)
                }

                AppDivider()
            }

            if appState.activeMode == .annotation {
                ScrollView {
                    AnnotationPanelView(knowledgeObject: selectedKnowledgeObject)
                        .padding(AppSpacing.large)
                }
                .frame(maxHeight: 320)

                AppDivider()
            }

            readerBody
        }
    }

    @ViewBuilder
    private var readerBody: some View {
        if let expandedNoteTab {
            ReaderExpandedWorkItemView(
                item: expandedNoteTab,
                selectedKnowledgeObject: selectedKnowledgeObject
            )
        } else {
            readerDocumentSurface
        }
    }

    @ViewBuilder
    private var readerDocumentSurface: some View {
        ZStack {
            AppColor.readerBackground

            if let pdfURL = selectedPDFURL, let selectedKnowledgeObject {
                PDFDocumentView(
                    url: pdfURL,
                    knowledgeObject: selectedKnowledgeObject,
                    appState: appState,
                    modelContext: modelContext
                )
            } else if let selectedKnowledgeObject, !selectedKnowledgeObject.extractedText.isEmpty {
                TextDocumentView(knowledgeObject: selectedKnowledgeObject)
            } else {
                ReaderEmptyState(
                    title: selectedKnowledgeObject?.title ?? "Reader",
                    message: readerFallbackMessage,
                    symbolName: "doc.richtext"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var importsView: some View {
        VStack(spacing: AppSpacing.large) {
            ReaderEmptyState(
                title: "Import Documents",
                message: "Choose local PDFs or import links to add research material to the library.",
                symbolName: "doc.badge.plus"
            )

            HStack(spacing: AppSpacing.small) {
                AdaptiveToolbarButton(title: "Import PDF", symbolName: "doc.badge.plus", helpText: "Import PDF") {
                    PDFImportService.importPDFs(modelContext: modelContext, appState: appState)
                }

                AdaptiveToolbarButton(title: "Import Link", symbolName: "link.badge.plus", helpText: "Import link") {
                    LinkImportService.importLink(modelContext: modelContext, appState: appState)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var selectedPDFURL: URL? {
        guard let localFilePath = selectedKnowledgeObject?.localFilePath else {
            return nil
        }

        let url = URL(fileURLWithPath: localFilePath)
        guard url.pathExtension.lowercased() == "pdf" else {
            return nil
        }

        return url
    }

    private var readerFallbackMessage: String {
        guard let selectedKnowledgeObject else {
            return "Select a document from the Library to open it in the reader."
        }

        if let localFilePath = selectedKnowledgeObject.localFilePath {
            return "The selected document has a local path, but it is not a readable PDF: \(localFilePath)"
        }

        if !selectedKnowledgeObject.extractedText.isEmpty {
            return "The selected document has extracted text and should open in the text reader."
        }

        return "The selected document does not have a local file or extracted text yet."
    }
}

private struct ReaderExpandedWorkItemView: View {
    @EnvironmentObject private var appState: AppState
    let item: SelectionWorkItem
    let selectedKnowledgeObject: KnowledgeObject?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: AppSpacing.small) {
                Label(item.title, systemImage: item.kind.symbolName)
                    .font(AppText.caption.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                Button {
                    appState.collapseExpandedSelectionWorkItem()
                } label: {
                    Label("Exit Full Screen", systemImage: "arrow.down.right.and.arrow.up.left")
                        .font(AppText.caption)
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 7)
                        .appPill()
                }
                .buttonStyle(.plain)
                .help("Return to split view")
            }
            .padding(AppSpacing.medium)

            AppDivider()

            if item.kind == .documentNote {
                ZStack {
                    AppColor.appBackground
                    SelectionWorkItemContentView(item: item, knowledgeObject: selectedKnowledgeObject)
                }
            } else {
                SelectionWorkItemContentView(item: item, knowledgeObject: selectedKnowledgeObject)
            }
        }
        .background(AppColor.panelBackground)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ReaderDetailPaneView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    let item: SelectionWorkItem
    let noteTabs: [SelectionWorkItem]
    let selectedKnowledgeObject: KnowledgeObject?

    private var documentChatNote: ResearchNote? {
        guard item.kind == .documentChat,
              let relatedID = item.relatedID else {
            return nil
        }

        return selectedKnowledgeObject?.notes.first(where: { $0.id == relatedID })
    }

    private var documentNote: ResearchNote? {
        guard item.kind == .documentNote,
              let relatedID = item.relatedID else {
            return nil
        }

        return selectedKnowledgeObject?.notes.first(where: { $0.id == relatedID })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.small) {
                    ForEach(noteTabs) { tab in
                        HStack(spacing: AppSpacing.xsmall) {
                            Button {
                                appState.selectedSelectionWorkItemID = tab.id
                                appState.readerDetailVisible = true
                                appState.statusMessage = "Opened \(tab.title)"
                            } label: {
                                HStack(spacing: AppSpacing.xsmall) {
                                    Image(systemName: tab.kind.symbolName)
                                        .frame(width: 14)
                                    Text(tab.title)
                                        .font(AppText.caption)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.closeSelectionWorkItem(tab)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Close tab")
                        }
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 7)
                        .appPill(selected: tab.id == item.id)
                    }

                    Spacer(minLength: AppSpacing.small)

                    Button {
                        appState.hideReaderDetailPane()
                    } label: {
                        Image(systemName: "arrow.right.to.line.compact")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 30, height: 30)
                            .appPill()
                    }
                    .buttonStyle(.plain)
                    .help("Focus document")
                }
                .padding(AppSpacing.medium)
            }

            AppDivider()

            if let chatNote = documentChatNote,
               let selectedKnowledgeObject {
                HStack(spacing: AppSpacing.small) {
                    detailActionButton("clock.arrow.circlepath", "History") {
                        appState.requestDocumentChatUICommand(.toggleHistory(noteID: chatNote.id))
                    }

                    detailActionButton("plus.bubble", "New Chat") {
                        DocumentChatCoordinator.startNewChat(
                            for: selectedKnowledgeObject,
                            modelContext: modelContext,
                            appState: appState
                        )
                    }

                    detailActionButton("arrow.clockwise", "Regenerate") {
                        DocumentChatCoordinator.regenerateLastAnswer(
                            note: chatNote,
                            knowledgeObject: selectedKnowledgeObject,
                            modelContext: modelContext,
                            appState: appState
                        )
                    }

                    detailActionButton("arrow.up.left.and.arrow.down.right", "Full Screen") {
                        appState.expandSelectionWorkItem(item)
                    }

                    Spacer()

                    detailActionButton("trash", "Delete", destructive: true) {
                        DocumentChatCoordinator.deleteChat(
                            chatNote,
                            knowledgeObject: selectedKnowledgeObject,
                            modelContext: modelContext,
                            appState: appState
                        )
                    }
                }
                .padding(.horizontal, AppSpacing.medium)
                .padding(.vertical, AppSpacing.small)

                AppDivider()
            }

            if let documentNote {
                HStack(spacing: AppSpacing.small) {
                    detailActionButton("doc.on.doc", "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(documentNote.markdown, forType: .string)
                        appState.statusMessage = "Copied document note"
                    }

                    Menu {
                        Button("Markdown") {
                            DocumentNoteExportService.export(documentNote, format: .markdown, appState: appState)
                        }
                        Button("Plain Text") {
                            DocumentNoteExportService.export(documentNote, format: .plainText, appState: appState)
                        }
                        Button("RTF") {
                            DocumentNoteExportService.export(documentNote, format: .rtf, appState: appState)
                        }
                        Button("PDF") {
                            DocumentNoteExportService.export(documentNote, format: .pdf, appState: appState)
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 28, height: 28)
                            .appPill()
                    }
                    .menuStyle(.borderlessButton)
                    .help("Export document note")

                    detailActionButton("arrow.up.left.and.arrow.down.right", "Full Screen") {
                        appState.expandSelectionWorkItem(item)
                    }

                    Spacer()
                }
                .padding(.horizontal, AppSpacing.medium)
                .padding(.vertical, AppSpacing.small)

                AppDivider()
            }

            SelectionWorkItemContentView(item: item, knowledgeObject: selectedKnowledgeObject)
        }
        .background(AppColor.panelBackground)
    }

    private func detailActionButton(
        _ symbolName: String,
        _ title: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 28, height: 28)
                .appPill()
        }
        .buttonStyle(.plain)
        .foregroundStyle(destructive ? Color.red : .primary)
        .help(title)
    }
}

@MainActor
private enum DocumentNoteExportService {
    enum ExportFormat {
        case markdown
        case plainText
        case rtf
        case pdf

        var title: String {
            switch self {
            case .markdown: "Markdown"
            case .plainText: "Plain Text"
            case .rtf: "RTF"
            case .pdf: "PDF"
            }
        }

        var fileExtension: String {
            switch self {
            case .markdown: "md"
            case .plainText: "txt"
            case .rtf: "rtf"
            case .pdf: "pdf"
            }
        }
    }

    static func export(_ note: ResearchNote, format: ExportFormat, appState: AppState) {
        do {
            let panel = NSSavePanel()
            panel.title = "Export \(format.title)"
            panel.prompt = "Export"
            panel.nameFieldStringValue = "\(safeFilename(note.title)).\(format.fileExtension)"

            guard panel.runModal() == .OK, let destinationURL = panel.url else {
                appState.statusMessage = "Export cancelled"
                return
            }

            switch format {
            case .markdown:
                try note.markdown.write(to: destinationURL, atomically: true, encoding: .utf8)
            case .plainText:
                try DocumentNoteStorage.plainText(from: note).write(to: destinationURL, atomically: true, encoding: .utf8)
            case .rtf:
                try rtfData(for: note).write(to: destinationURL)
            case .pdf:
                try pdfData(for: note).write(to: destinationURL)
            }

            appState.statusMessage = "Exported \(note.title) as \(format.title)"
        } catch {
            appState.statusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private static func safeFilename(_ value: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        return value
            .components(separatedBy: invalidCharacters)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func rtfData(for note: ResearchNote) throws -> Data {
        let attributed = DocumentNoteStorage.attributedDocument(from: note)
        guard let data = try? attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        ) else {
            throw NSError(
                domain: "Marginalia.DocumentNoteExport",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not build RTF export"]
            )
        }
        return data
    }

    private static func pdfData(for note: ResearchNote) throws -> Data {
        let attributed = DocumentNoteStorage.attributedDocument(from: note)
        let pageWidth: CGFloat = 612
        let minimumPageHeight: CGFloat = 792
        let horizontalInset: CGFloat = 72
        let verticalInset: CGFloat = 72
        let contentWidth = pageWidth - (horizontalInset * 2)

        let measuringStorage = NSTextStorage(attributedString: attributed)
        let measuringLayoutManager = NSLayoutManager()
        let measuringContainer = NSTextContainer(containerSize: NSSize(width: contentWidth, height: .greatestFiniteMagnitude))
        measuringContainer.widthTracksTextView = false
        measuringContainer.heightTracksTextView = false
        measuringLayoutManager.addTextContainer(measuringContainer)
        measuringStorage.addLayoutManager(measuringLayoutManager)
        _ = measuringLayoutManager.glyphRange(for: measuringContainer)

        let contentHeight = ceil(measuringLayoutManager.usedRect(for: measuringContainer).height) + 8
        let pageHeight = max(minimumPageHeight, contentHeight + (verticalInset * 2))
        let pageView = NSView(frame: NSRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        pageView.wantsLayer = true
        pageView.layer?.backgroundColor = NSColor.white.cgColor

        let textStorage = NSTextStorage(attributedString: attributed)
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(containerSize: NSSize(width: contentWidth, height: contentHeight + 16))
        textContainer.widthTracksTextView = false
        textContainer.heightTracksTextView = false
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)

        let textView = NSTextView(frame: NSRect(x: horizontalInset, y: verticalInset, width: contentWidth, height: contentHeight), textContainer: textContainer)
        textView.drawsBackground = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.textContainerInset = NSSize(width: 0, height: 0)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textStorage?.setAttributedString(attributed)
        pageView.addSubview(textView)

        return pageView.dataWithPDF(inside: pageView.bounds)
    }
}

private extension WorkspaceMode {
    var symbolName: String {
        switch self {
        case .navigation:
            "cursorarrow"
        case .selection:
            "text.cursor"
        case .annotation:
            "highlighter"
        case .insert:
            "square.and.pencil"
        case .command:
            "command"
        }
    }
}

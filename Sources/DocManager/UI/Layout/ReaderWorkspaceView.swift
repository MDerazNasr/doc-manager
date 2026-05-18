import SwiftUI
import SwiftData

struct ReaderWorkspaceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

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

    var body: some View {
        VStack(spacing: 0) {
            workspaceHeader
                .padding(AppSpacing.large)

            AppDivider()

            switch appState.selectedSection {
            case .reader:
                readerContent
            case .library:
                LibraryWorkspaceView()
            case .notes:
                NotesWorkspaceView()
            case .search:
                LibrarySearchView()
            case .imports:
                importsView
            }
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
        } else
        if appState.readerDetailVisible, let selectedNoteTab {
            HSplitView {
                readerDocumentSurface
                    .frame(minWidth: AppLayout.readerMinWidth)

                ReaderDetailPaneView(
                    item: selectedNoteTab,
                    noteTabs: noteTabs,
                    selectedKnowledgeObject: selectedKnowledgeObject
                )
                .frame(
                    minWidth: AppLayout.contextPanelMinWidth,
                    idealWidth: AppLayout.contextPanelIdealWidth,
                    maxWidth: AppLayout.contextPanelMaxWidth
                )
            }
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

            SelectionWorkItemContentView(item: item, knowledgeObject: selectedKnowledgeObject)
        }
        .background(AppColor.panelBackground)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ReaderDetailPaneView: View {
    @EnvironmentObject private var appState: AppState
    let item: SelectionWorkItem
    let noteTabs: [SelectionWorkItem]
    let selectedKnowledgeObject: KnowledgeObject?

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
                                .padding(.horizontal, AppSpacing.small)
                                .padding(.vertical, 7)
                                .appPill(selected: tab.id == item.id)
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.closeSelectionWorkItem(tab)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Close tab")
                        }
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

            SelectionWorkItemContentView(item: item, knowledgeObject: selectedKnowledgeObject)
        }
        .background(AppColor.panelBackground)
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

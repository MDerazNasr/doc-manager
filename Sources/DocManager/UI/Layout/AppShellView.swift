import SwiftData
import SwiftUI

struct AppShellView: View {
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

    var body: some View {
        ZStack {
            VStack(spacing: AppSpacing.small) {
                zoneContainer(.top, expandVertically: false) {
                    VStack(spacing: 0) {
                        TopCommandBar()
                        AppDivider()
                        StatusBarView()
                    }
                }
                .frame(maxWidth: .infinity)

                sideZones
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(AppSpacing.small)

            if appState.commandPaletteVisible {
                CommandPaletteView()
            }
        }
        .background(AppColor.appBackground)
        .background {
            KeyboardEventMonitor { event in
                KeyboardShortcutRouter.handle(event, appState: appState, knowledgeObjects: knowledgeObjects)
            }
            .frame(width: 0, height: 0)
        }
        .focusedObject(appState)
        .sheet(isPresented: $appState.settingsPresented) {
            SettingsSheetView()
                .environmentObject(appState)
        }
        .onAppear {
            if knowledgeObjects.isEmpty {
                let seededObjects = LibrarySeeder.seed(in: modelContext)
                appState.selectFirstKnowledgeObjectIfNeeded(from: seededObjects)
            } else {
                appState.selectFirstKnowledgeObjectIfNeeded(from: knowledgeObjects)
            }

            let recoveredCount = LocalDocumentRecoveryService.recoverMissingPDFRecords(
                existingObjects: knowledgeObjects,
                modelContext: modelContext
            )

            let extractionCount = PDFTextExtractionService.extractMissingText(
                in: knowledgeObjects,
                modelContext: modelContext
            )

            appState.statusMessage = "Workspace initialized"
            if recoveredCount > 0 {
                appState.statusMessage = "Recovered \(recoveredCount) local PDFs"
            }
            if extractionCount > 0 {
                appState.statusMessage = "Extracted text for \(extractionCount) existing PDFs"
            }

            appState.syncSelectionWorkItems(for: selectedKnowledgeObject)
        }
        .onChange(of: appState.selectedKnowledgeObjectID) { _, _ in
            appState.syncSelectionWorkItems(for: selectedKnowledgeObject)
        }
    }

    @ViewBuilder
    private var sideZones: some View {
        GeometryReader { geometry in
            HStack(spacing: AppSpacing.small) {
                switch appState.zoneExpansion {
                case .balanced:
                    let spacing = AppSpacing.small
                    let totalWidth = max(geometry.size.width - spacing, 680)
                    let leftWidth = min(max(totalWidth * appState.sideZoneSplit, 360), totalWidth - 320)
                    let rightWidth = max(totalWidth - leftWidth, 320)

                    leftZone
                        .frame(width: leftWidth)
                        .frame(maxHeight: .infinity)

                    rightZone
                        .frame(width: rightWidth)
                        .frame(maxHeight: .infinity)

                case .leftExpanded:
                    leftZone
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    collapsedZoneHandle(.right)

                case .rightExpanded:
                    collapsedZoneHandle(.left)

                    rightZone
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var leftZone: some View {
        zoneContainer(.left) {
            ZStack(alignment: .topTrailing) {
                ReaderWorkspaceView(showsWorkspaceHeader: false)

                if appState.expandedSelectionWorkItemID == nil {
                    Button {
                        appState.focusZone(.left)
                        appState.toggleFocusedSideZoneExpansion()
                    } label: {
                        Image(systemName: appState.zoneExpansion == .leftExpanded ? "arrow.left.and.right.righttriangle.left.righttriangle.right" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 28, height: 28)
                            .appPill()
                    }
                    .buttonStyle(.plain)
                    .help(appState.zoneExpansion == .leftExpanded ? "Balance side zones" : "Expand left zone")
                    .padding(AppSpacing.medium)
                }
            }
        }
    }

    private var rightZone: some View {
        zoneContainer(.right) {
            rightZoneContent
        }
    }

    @ViewBuilder
    private var rightZoneContent: some View {
        if let rightZoneSection = appState.rightZoneSection {
            VStack(spacing: 0) {
                HStack(spacing: AppSpacing.small) {
                    Label(rightZoneSection.title, systemImage: rightZoneSection.symbolName)
                        .font(AppText.caption.weight(.semibold))
                        .padding(.horizontal, AppSpacing.medium)
                        .padding(.vertical, AppSpacing.small)

                    Spacer()

                    Button {
                        appState.focusZone(.left)
                        appState.toggleFocusedSideZoneExpansion()
                    } label: {
                        Image(systemName: appState.zoneExpansion == .leftExpanded ? "arrow.left.and.right.righttriangle.left.righttriangle.right" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 28, height: 28)
                            .appPill()
                    }
                    .buttonStyle(.plain)
                    .help(appState.zoneExpansion == .leftExpanded ? "Balance side zones" : "Expand left zone")
                    .padding(.trailing, AppSpacing.medium)
                }

                AppDivider()

                switch rightZoneSection {
                case .library:
                    LibraryWorkspaceView()
                case .notes:
                    RightZoneNotesWorkspaceView()
                case .search:
                    LibrarySearchView()
                case .imports:
                    ImportsZoneWorkspaceView()
                case .reader:
                    EmptyRightZoneView()
                }
            }
        } else if appState.readerDetailVisible, let selectedNoteTab {
            ReaderDetailPaneView(
                item: selectedNoteTab,
                noteTabs: noteTabs,
                selectedKnowledgeObject: selectedKnowledgeObject
            )
        } else {
            EmptyRightZoneView()
        }
    }

    private func collapsedZoneHandle(_ zone: AppZone) -> some View {
        Button {
            appState.focusZone(zone)
            appState.zoneExpansion = .balanced
        } label: {
            VStack {
                Spacer()
                Text("</>")
                    .font(AppText.monoCaption)
                    .rotationEffect(.degrees(-90))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: 28, maxHeight: .infinity)
            .background(AppColor.panelBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .stroke(appState.focusedZone == zone ? Color.green.opacity(0.8) : AppColor.borderMuted, lineWidth: appState.focusedZone == zone ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
        }
        .buttonStyle(.plain)
        .help("Expand \(zone.title.lowercased()) zone")
    }

    private func zoneContainer<Content: View>(_ zone: AppZone, expandVertically: Bool = true, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity)
            .frame(maxHeight: expandVertically ? .infinity : nil)
            .background(AppColor.panelBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .stroke(appState.focusedZone == zone ? Color.green.opacity(0.85) : AppColor.borderMuted, lineWidth: appState.focusedZone == zone ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))
    }
}

private struct EmptyRightZoneView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(spacing: AppSpacing.large) {
            HStack {
                Text("Right Zone")
                    .font(AppText.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, AppSpacing.medium)
                    .padding(.vertical, AppSpacing.small)

                Spacer()

                Button {
                    appState.focusZone(.left)
                    appState.toggleFocusedSideZoneExpansion()
                } label: {
                    Image(systemName: appState.zoneExpansion == .leftExpanded ? "arrow.left.and.right.righttriangle.left.righttriangle.right" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 28)
                        .appPill()
                }
                .buttonStyle(.plain)
                .help(appState.zoneExpansion == .leftExpanded ? "Balance side zones" : "Expand left zone")
                .padding(.trailing, AppSpacing.medium)
            }

            AppDivider()

            ReaderEmptyState(
                title: "Tools Zone",
                message: "Ask Doc, document notes, and other reader tools will open here. Top-zone workspaces also open here.",
                symbolName: "square.split.2x1"
            )
            .padding(AppSpacing.xlarge)

            Spacer()
        }
    }
}

private struct ImportsZoneWorkspaceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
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
        .padding(AppSpacing.xlarge)
    }
}

private struct RightZoneNotesWorkspaceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]
    @Query(sort: \ResearchNote.updatedAt, order: .reverse) private var notes: [ResearchNote]

    @State private var selectedNoteID: UUID?

    private var selectedKnowledgeObject: KnowledgeObject? {
        guard let selectedID = appState.selectedKnowledgeObjectID else {
            return nil
        }

        return knowledgeObjects.first { $0.id == selectedID }
    }

    private var visibleNotes: [ResearchNote] {
        guard let selectedKnowledgeObject else {
            return notes
        }

        return notes.filter { $0.knowledgeObject?.id == selectedKnowledgeObject.id }
    }

    private var selectedNote: ResearchNote? {
        if let selectedNoteID,
           let note = visibleNotes.first(where: { $0.id == selectedNoteID }) {
            return note
        }

        return visibleNotes.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            HStack {
                PanelHeader(
                    title: "Notes",
                    subtitle: selectedKnowledgeObject?.title ?? "All notes"
                )

                Spacer()
            }

            HStack(spacing: AppSpacing.small) {
                AdaptiveToolbarButton(title: "New Note", symbolName: "square.and.pencil", helpText: "Create a note") {
                    createGeneralNote()
                }

                if selectedKnowledgeObject != nil {
                    AdaptiveToolbarButton(title: "All Notes", symbolName: "tray.full", helpText: "Show all notes") {
                        appState.selectedKnowledgeObjectID = nil
                    }
                }
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.small) {
                    if visibleNotes.isEmpty {
                        ReaderEmptyState(
                            title: "No Notes",
                            message: "Notes created from reading and selection flows show up here.",
                            symbolName: "note.text"
                        )
                    } else {
                        ForEach(visibleNotes) { note in
                            Button {
                                selectedNoteID = note.id
                            } label: {
                                LeftZoneNoteRow(
                                    note: note,
                                    isSelected: note.id == selectedNote?.id,
                                    documentTitle: note.knowledgeObject?.title ?? "Unlinked"
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if let selectedNote {
                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    HStack {
                        Text(selectedNote.title)
                            .font(AppText.row.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                    }

                    Text(previewText(for: selectedNote))
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(6)

                    HStack(spacing: AppSpacing.small) {
                        if selectedNote.sourceAnchor == NoteAnchorCodec.documentNoteAnchor {
                            compactAction("Open", "rectangle.split.2x1") {
                                appState.openDocumentNoteTab(for: selectedNote)
                            }
                        } else if NoteAnchorCodec.isDocumentChatAnchor(selectedNote.sourceAnchor) {
                            compactAction("Chat", "message") {
                                appState.openDocumentChatTab(for: selectedNote)
                            }
                        }
                    }
                }
                .padding(AppSpacing.medium)
                .appCard()
            }
        }
        .padding(AppSpacing.xlarge)
        .onAppear {
            if selectedNoteID == nil {
                selectedNoteID = visibleNotes.first?.id
            }
        }
        .onChange(of: appState.selectedKnowledgeObjectID) { _, _ in
            selectedNoteID = visibleNotes.first?.id
        }
    }

    private func previewText(for note: ResearchNote) -> String {
        if note.sourceAnchor == NoteAnchorCodec.documentNoteAnchor {
            return note.markdown
                .replacingOccurrences(of: "# Document Note", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return note.markdown.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func createGeneralNote() {
        let note = ResearchNote(title: "Untitled Note", markdown: "")
        modelContext.insert(note)
        try? modelContext.save()
        appState.selectedKnowledgeObjectID = nil
        selectedNoteID = note.id
        appState.rightZoneSection = .notes
        appState.statusMessage = "Created note"
    }

    private func compactAction(_ title: String, _ symbolName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbolName)
                .font(AppText.caption)
                .padding(.horizontal, AppSpacing.small)
                .padding(.vertical, 6)
                .appPill()
        }
        .buttonStyle(.plain)
    }
}

private struct LeftZoneNoteRow: View {
    let note: ResearchNote
    let isSelected: Bool
    let documentTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
            HStack {
                Text(note.title)
                    .font(AppText.row.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                Text(kindLabel)
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
            }

            Text(documentTitle)
                .font(AppText.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(note.markdown)
                .font(AppText.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.medium)
        .background(isSelected ? AppColor.objectSelected : AppColor.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
    }

    private var kindLabel: String {
        if note.sourceAnchor == NoteAnchorCodec.documentNoteAnchor {
            return "DOC"
        }
        if NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) {
            return "CHAT"
        }
        if NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) != nil {
            return "EXPLAIN"
        }
        if NoteAnchorCodec.stickyMarkerNumber(from: note.sourceAnchor) != nil {
            return "STICKY"
        }
        return "NOTE"
    }
}

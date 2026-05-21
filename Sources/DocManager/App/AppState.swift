import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var selectedSection: WorkspaceSection = .reader
    @Published var rightZoneSection: WorkspaceSection?
    @Published var selectedKnowledgeObjectID: UUID?
    @Published var activeMode: WorkspaceMode = .navigation
    @Published var preferredAppearance: AppAppearance = .system
    @Published var settingsPresented = false
    @Published var libraryPresentation: LibraryPresentation = .grid
    @Published var commandPaletteVisible = false
    @Published var commandPaletteQuery = ""
    @Published var commandPaletteFocused = false
    @Published var commandPaletteFocusRequestID = 0
    @Published var librarySearchText = ""
    @Published var lastImportDiagnostic = "No imports yet"
    @Published var selectedAnnotationKind: AnnotationKind = .highlight
    @Published var selectedAnnotationColor: AnnotationColor = .yellow
    @Published var pdfSearchText = ""
    @Published var pdfPageLabel = "No document"
    @Published var pdfCurrentPageNumber: Int?
    @Published var pdfZoomLabel = "Fit"
    @Published var pdfReaderCommandSerial = 0
    @Published var pdfReaderCommand: PDFReaderCommand = .fitWidth
    @Published var pdfAnnotationRequestSerial = 0
    @Published var pdfAnnotationRequestKind: AnnotationKind?
    @Published var pdfAnnotationRequestComment = ""
    @Published var pdfNoteMarkerRequestSerial = 0
    @Published var pdfNoteMarkerNumber: Int?
    @Published var pdfAnchorNavigationRequestSerial = 0
    @Published var pdfAnchorNavigationTarget: String?
    @Published var pdfSelectionContext: PDFSelectionContext?
    @Published var selectionActionRequestSerial = 0
    @Published var selectionActionRequest: SelectionActionRequest?
    @Published var selectionCommentComposerVisible = false
    @Published var aiGenerationState: AIGenerationState?
    @Published var documentChatComposerRequest: DocumentChatComposerRequest?
    @Published var documentChatUICommand: DocumentChatUICommand?
    @Published var documentChatUICommandSerial = 0
    @Published var selectionWorkItems: [SelectionWorkItem] = []
    @Published var selectedSelectionWorkItemID: UUID?
    @Published var expandedSelectionWorkItemID: UUID?
    @Published var readerDetailVisible = true
    @Published var focusedZone: AppZone = .left
    @Published var zoneExpansion: AppZoneExpansion = .balanced
    @Published var zoneNavigationArmed = false
    @Published var sideZoneSplit: CGFloat = 0.58
    @Published var sidebarVisible = true
    @Published var contextPanelVisible = true
    @Published var statusMessage = "Ready"
    private var selectionMarkerCounter = 0
    private var aiGenerationTask: Task<Void, Never>?
    private var readerDetailVisibleBeforeExpansion = true
    private var lastLowerFocusedZone: AppZone = .left

    func select(_ section: WorkspaceSection) {
        selectedSection = section
        if section == .reader {
            focusedZone = .left
        } else {
            rightZoneSection = section
            focusedZone = .right
        }
        statusMessage = "Opened \(section.title)"
    }

    func select(_ object: KnowledgeObject) {
        selectedKnowledgeObjectID = object.id
        selectedSection = .library
        statusMessage = "Selected \(object.title)"
    }

    func openInReader(_ object: KnowledgeObject) {
        selectedKnowledgeObjectID = object.id
        selectedSection = .reader
        rightZoneSection = nil
        focusedZone = .left
        statusMessage = "Opened \(object.title)"
    }

    func openSettings() {
        settingsPresented = true
        statusMessage = "Opened settings"
    }

    func closeSettings() {
        settingsPresented = false
        statusMessage = "Closed settings"
    }

    func selectFirstKnowledgeObjectIfNeeded(from objects: [KnowledgeObject]) {
        guard selectedKnowledgeObjectID == nil else {
            return
        }

        selectedKnowledgeObjectID = objects.first?.id
    }

    func toggleSidebar() {
        sidebarVisible.toggle()
        statusMessage = sidebarVisible ? "Sidebar shown" : "Sidebar hidden"
    }

    func toggleContextPanel() {
        toggleReaderDetailPane()
    }

    func openCommandPalette(query: String = "") {
        commandPaletteVisible = true
        commandPaletteQuery = query
        activeMode = .command
        commandPaletteFocusRequestID += 1
        statusMessage = "Command palette opened"
    }

    func closeCommandPalette() {
        commandPaletteVisible = false
        commandPaletteFocused = false
        commandPaletteQuery = ""
        activeMode = .navigation
        statusMessage = "Command palette closed"
    }

    func setMode(_ mode: WorkspaceMode) {
        activeMode = mode
        if mode == .annotation { readerDetailVisible = true }
        statusMessage = "Mode: \(mode.title)"
    }

    func selectAnnotationTool(_ kind: AnnotationKind) {
        selectedAnnotationKind = kind
        activeMode = .annotation
        readerDetailVisible = true
        statusMessage = "\(kind.rawValue) tool selected"
    }

    func selectAnnotationColor(_ color: AnnotationColor) {
        selectedAnnotationColor = color
        activeMode = .annotation
        statusMessage = "\(color.rawValue) annotation color selected"
    }

    func sendPDFReaderCommand(_ command: PDFReaderCommand) {
        pdfReaderCommand = command
        pdfReaderCommandSerial += 1
    }

    func applyAnnotationToCurrentPDFSelection(kind: AnnotationKind? = nil, comment: String = "") {
        if let kind {
            selectedAnnotationKind = kind
            pdfAnnotationRequestKind = kind
        } else {
            pdfAnnotationRequestKind = selectedAnnotationKind
        }
        pdfAnnotationRequestComment = comment
        pdfAnnotationRequestSerial += 1
        statusMessage = "Applying \(pdfAnnotationRequestKind?.rawValue.lowercased() ?? "annotation")"
    }

    func applyNoteMarkerToCurrentPDFSelection(number: Int) {
        pdfNoteMarkerNumber = number
        pdfNoteMarkerRequestSerial += 1
        statusMessage = "Adding note marker \(number)"
    }

    func nextStickyMarkerNumber(for knowledgeObject: KnowledgeObject) -> Int {
        let persistedMax = knowledgeObject.notes.compactMap { note in
            NoteAnchorCodec.stickyMarkerNumber(from: note.sourceAnchor)
        }.max() ?? 0

        selectionMarkerCounter = max(selectionMarkerCounter, persistedMax)
        selectionMarkerCounter += 1
        return selectionMarkerCounter
    }

    func navigateToPDFAnchor(_ anchor: String) {
        pdfAnchorNavigationTarget = anchor
        pdfAnchorNavigationRequestSerial += 1
        statusMessage = "Opening \(anchor)"
    }

    func requestSelectionAction(_ action: SelectionActionRequest) {
        selectionActionRequest = action
        selectionActionRequestSerial += 1
        readerDetailVisible = true
        focusedZone = .left
    }

    func showSelectionCommentComposer() {
        selectionCommentComposerVisible = true
        readerDetailVisible = true
        statusMessage = "Enter comment for selection"
    }

    func openSelectionWorkItem(markerNumber: Int) {
        guard let item = selectionWorkItems.first(where: { $0.markerNumber == markerNumber }) else {
            statusMessage = "No item for marker \(markerNumber)"
            return
        }

        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        rightZoneSection = nil
        focusedZone = .right
        statusMessage = "Opened \(item.title)"
    }

    func selectContextPanelTab() {
        selectedSelectionWorkItemID = nil
        readerDetailVisible = false
        statusMessage = "Opened context"
    }

    @discardableResult
    func addSelectionWorkItem(
        kind: SelectionWorkItemKind,
        title: String,
        body: String,
        sourceAnchor: String,
        relatedID: UUID? = nil
    ) -> SelectionWorkItem {
        selectionMarkerCounter += 1
        let item = SelectionWorkItem(
            kind: kind,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            markerNumber: selectionMarkerCounter,
            relatedID: relatedID
        )
        selectionWorkItems.insert(item, at: 0)
        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        return item
    }

    @discardableResult
    func addStickyNoteWorkItem(
        title: String,
        body: String,
        sourceAnchor: String,
        markerNumber: Int,
        relatedID: UUID
    ) -> SelectionWorkItem {
        selectionMarkerCounter = max(selectionMarkerCounter, markerNumber)
        let item = SelectionWorkItem(
            kind: .stickyNote,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            markerNumber: markerNumber,
            relatedID: relatedID
        )
        selectionWorkItems.insert(item, at: 0)
        return item
    }

    func updateSelectionWorkItem(
        kind: SelectionWorkItemKind,
        relatedID: UUID,
        title: String,
        body: String,
        sourceAnchor: String
    ) {
        guard let existingIndex = selectionWorkItems.firstIndex(where: {
            $0.kind == kind && $0.relatedID == relatedID
        }) else {
            return
        }

        selectionWorkItems[existingIndex].title = title
        selectionWorkItems[existingIndex].body = body
        selectionWorkItems[existingIndex].sourceAnchor = sourceAnchor
    }

    @discardableResult
    func upsertDocumentNoteWorkItem(
        title: String,
        body: String,
        sourceAnchor: String,
        relatedID: UUID
    ) -> SelectionWorkItem {
        if let existingIndex = selectionWorkItems.firstIndex(where: { $0.kind == .documentNote && $0.relatedID == relatedID }) {
            selectionWorkItems[existingIndex].title = title
            selectionWorkItems[existingIndex].body = body
            selectionWorkItems[existingIndex].sourceAnchor = sourceAnchor
            selectedSelectionWorkItemID = selectionWorkItems[existingIndex].id
            readerDetailVisible = true
            return selectionWorkItems[existingIndex]
        }

        return addSelectionWorkItem(
            kind: .documentNote,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            relatedID: relatedID
        )
    }

    @discardableResult
    func addOrUpdateTabWorkItem(
        kind: SelectionWorkItemKind,
        title: String,
        body: String,
        sourceAnchor: String,
        relatedID: UUID
    ) -> SelectionWorkItem {
        if let existingIndex = selectionWorkItems.firstIndex(where: {
            $0.kind == kind && $0.relatedID == relatedID
        }) {
            selectionWorkItems[existingIndex].title = title
            selectionWorkItems[existingIndex].body = body
            selectionWorkItems[existingIndex].sourceAnchor = sourceAnchor
            selectedSelectionWorkItemID = selectionWorkItems[existingIndex].id
            readerDetailVisible = true
            return selectionWorkItems[existingIndex]
        }

        return addSelectionWorkItem(
            kind: kind,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            relatedID: relatedID
        )
    }

    func closeSelectionWorkItem(_ item: SelectionWorkItem) {
        selectionWorkItems.removeAll { $0.id == item.id }
        if selectedSelectionWorkItemID == item.id {
            selectedSelectionWorkItemID = nil
        }
        if expandedSelectionWorkItemID == item.id {
            expandedSelectionWorkItemID = nil
        }
        statusMessage = "Closed \(item.title)"
    }

    func openDocumentNoteTab(for note: ResearchNote) {
        let item = upsertDocumentNoteWorkItem(
            title: note.title,
            body: note.markdown,
            sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentNoteAnchor,
            relatedID: note.id
        )
        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        selectedSection = .reader
        rightZoneSection = nil
        focusedZone = .right
        statusMessage = "Opened \(note.title)"
    }

    func openDocumentChatTab(for note: ResearchNote) {
        let item = addOrUpdateTabWorkItem(
            kind: .documentChat,
            title: note.title,
            body: note.markdown,
            sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentChat(sessionID: note.id),
            relatedID: note.id
        )
        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        selectedSection = .reader
        rightZoneSection = nil
        focusedZone = .right
        statusMessage = "Opened \(note.title)"
    }

    func expandSelectionWorkItem(_ item: SelectionWorkItem) {
        readerDetailVisibleBeforeExpansion = readerDetailVisible
        selectedSelectionWorkItemID = item.id
        expandedSelectionWorkItemID = item.id
        readerDetailVisible = false
        rightZoneSection = nil
        selectedSection = .reader
        zoneExpansion = .leftExpanded
        focusedZone = .left
        statusMessage = "Expanded \(item.title)"
    }

    func collapseExpandedSelectionWorkItem() {
        guard expandedSelectionWorkItemID != nil else {
            return
        }

        expandedSelectionWorkItemID = nil
        readerDetailVisible = readerDetailVisibleBeforeExpansion
        zoneExpansion = .balanced
        statusMessage = "Exited full-screen tab"
    }

    func openDocumentChatComposer(noteID: UUID, selectionContext: PDFSelectionContext) {
        documentChatComposerRequest = DocumentChatComposerRequest(
            noteID: noteID,
            selectionContext: selectionContext
        )
        readerDetailVisible = true
        rightZoneSection = nil
        focusedZone = .right
        statusMessage = "Selection queued for chat"
    }

    func clearDocumentChatComposerRequest(for noteID: UUID) {
        guard documentChatComposerRequest?.noteID == noteID else {
            return
        }

        documentChatComposerRequest = nil
    }

    func requestDocumentChatUICommand(_ command: DocumentChatUICommand) {
        documentChatUICommand = command
        documentChatUICommandSerial += 1
    }

    func beginAIGeneration(_ request: AIGenerationRequestContext) {
        aiGenerationTask?.cancel()
        aiGenerationState = AIGenerationState(request: request, status: .running)
        readerDetailVisible = true
        statusMessage = "Generating \(request.operation.rawValue.lowercased())"
    }

    func attachAIGenerationTask(_ task: Task<Void, Never>) {
        aiGenerationTask = task
    }

    func finishAIGeneration(message: String) {
        aiGenerationTask = nil
        aiGenerationState = nil
        statusMessage = message
    }

    func failAIGeneration(message: String) {
        aiGenerationTask = nil
        guard let state = aiGenerationState else {
            statusMessage = message
            return
        }

        aiGenerationState = AIGenerationState(request: state.request, status: .failed(message))
        statusMessage = message
    }

    func cancelAIGeneration() {
        aiGenerationTask?.cancel()
        aiGenerationTask = nil
        aiGenerationState = nil
        statusMessage = "Cancelled AI generation"
    }

    func syncSelectionWorkItems(for knowledgeObject: KnowledgeObject?) {
        guard let knowledgeObject else {
            selectionWorkItems = []
            selectedSelectionWorkItemID = nil
            return
        }

        var rebuiltItems: [SelectionWorkItem] = []
        var maxMarkerNumber = 0

        if let documentNote = knowledgeObject.notes.first(where: {
            $0.title == "Document Note" && $0.sourceAnchor == NoteAnchorCodec.documentNoteAnchor
        }) {
            rebuiltItems.append(
                SelectionWorkItem(
                    kind: .documentNote,
                    title: "Document Note",
                    body: documentNote.markdown,
                    sourceAnchor: NoteAnchorCodec.documentNoteAnchor,
                    markerNumber: 0,
                    relatedID: documentNote.id,
                    createdAt: documentNote.createdAt
                )
            )
        }

        let stickyItems = knowledgeObject.notes.compactMap { note -> SelectionWorkItem? in
            guard let markerNumber = NoteAnchorCodec.stickyMarkerNumber(from: note.sourceAnchor),
                  let anchor = NoteAnchorCodec.stickySelectionAnchor(from: note.sourceAnchor) else {
                return nil
            }

            maxMarkerNumber = max(maxMarkerNumber, markerNumber)
            return SelectionWorkItem(
                kind: .stickyNote,
                title: note.title,
                body: note.markdown,
                sourceAnchor: anchor,
                markerNumber: markerNumber,
                relatedID: note.id,
                createdAt: note.createdAt
            )
        }

        let explanationItems = knowledgeObject.notes.compactMap { note -> SelectionWorkItem? in
            guard let anchor = NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) else {
                return nil
            }

            return SelectionWorkItem(
                kind: .explanation,
                title: note.title,
                body: note.markdown,
                sourceAnchor: anchor,
                markerNumber: 0,
                relatedID: note.id,
                createdAt: note.createdAt
            )
        }

        let chatItems = knowledgeObject.notes.compactMap { note -> SelectionWorkItem? in
            guard NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) else {
                return nil
            }

            return SelectionWorkItem(
                kind: .documentChat,
                title: note.title,
                body: note.markdown,
                sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentChat(sessionID: note.id),
                markerNumber: 0,
                relatedID: note.id,
                createdAt: note.createdAt
            )
        }

        rebuiltItems.append(contentsOf: stickyItems.sorted { $0.markerNumber < $1.markerNumber })
        rebuiltItems.append(contentsOf: explanationItems.sorted { $0.createdAt > $1.createdAt })
        rebuiltItems.append(contentsOf: chatItems.sorted { $0.createdAt > $1.createdAt })
        selectionMarkerCounter = max(selectionMarkerCounter, maxMarkerNumber)
        selectionWorkItems = rebuiltItems

        if let selectedSelectionWorkItemID,
           rebuiltItems.contains(where: { $0.id == selectedSelectionWorkItemID }) {
            if let expandedSelectionWorkItemID,
               !rebuiltItems.contains(where: { $0.id == expandedSelectionWorkItemID }) {
                self.expandedSelectionWorkItemID = nil
            }
            return
        }

        selectedSelectionWorkItemID = rebuiltItems.first(where: { $0.kind != .stickyNote })?.id
        if let expandedSelectionWorkItemID,
           !rebuiltItems.contains(where: { $0.id == expandedSelectionWorkItemID }) {
            self.expandedSelectionWorkItemID = nil
        }
    }

    func updatePDFSelection(_ context: PDFSelectionContext?) {
        pdfSelectionContext = context
        if let context {
            statusMessage = "Selected \(context.text.count) characters"
        } else {
            selectionCommentComposerVisible = false
        }
    }

    func toggleReaderDetailPane() {
        readerDetailVisible.toggle()
        if readerDetailVisible {
            rightZoneSection = nil
            focusedZone = .right
        } else {
            focusedZone = .left
        }
        statusMessage = readerDetailVisible ? "Detail pane shown" : "Focus mode"
    }

    func hideReaderDetailPane() {
        readerDetailVisible = false
        focusedZone = .left
        statusMessage = "Focus mode"
    }

    func armZoneNavigation() {
        zoneNavigationArmed = true
        statusMessage = "Zone navigation armed"
    }

    func disarmZoneNavigation() {
        zoneNavigationArmed = false
    }

    func focusZone(_ zone: AppZone) {
        if zone == .left, zoneExpansion == .rightExpanded {
            zoneExpansion = .balanced
        } else if zone == .right, zoneExpansion == .leftExpanded {
            zoneExpansion = .balanced
        }
        focusedZone = zone
        if zone == .left || zone == .right {
            lastLowerFocusedZone = zone
        }
        statusMessage = "\(zone.title) zone focused"
    }

    func handleZoneNavigation(_ key: String) -> Bool {
        switch key {
        case "h":
            focusZone(.left)
            return true
        case "k":
            focusZone(.top)
            return true
        case "l":
            focusZone(.right)
            return true
        case "j":
            if focusedZone == .top {
                focusZone(lastLowerFocusedZone)
            }
            return true
        case "\u{1b}":
            disarmZoneNavigation()
            return true
        default:
            return false
        }
    }

    func toggleFocusedSideZoneExpansion() {
        switch focusedZone {
        case .left:
            zoneExpansion = zoneExpansion == .leftExpanded ? .balanced : .leftExpanded
            statusMessage = zoneExpansion == .leftExpanded ? "Left zone expanded" : "Side zones balanced"
        case .right:
            zoneExpansion = zoneExpansion == .rightExpanded ? .balanced : .rightExpanded
            statusMessage = zoneExpansion == .rightExpanded ? "Right zone expanded" : "Side zones balanced"
        case .top:
            statusMessage = "Top zone cannot expand"
        }
    }

    func resizeFocusedSideZone(using keyCode: UInt16) -> Bool {
        let step: CGFloat = 0.03
        switch keyCode {
        case 123: // left
            if focusedZone == .left {
                sideZoneSplit = max(0.30, sideZoneSplit - step)
            } else if focusedZone == .right {
                sideZoneSplit = min(0.70, sideZoneSplit + step)
            } else {
                return false
            }
        case 124: // right
            if focusedZone == .left {
                sideZoneSplit = min(0.70, sideZoneSplit + step)
            } else if focusedZone == .right {
                sideZoneSplit = max(0.30, sideZoneSplit - step)
            } else {
                return false
            }
        case 126: // up
            toggleFocusedSideZoneExpansion()
        case 125: // down
            zoneExpansion = .balanced
            statusMessage = "Side zones balanced"
        default:
            return false
        }

        if keyCode == 123 || keyCode == 124 {
            statusMessage = "Zone width adjusted"
        }
        return true
    }

    func exitToNavigationMode() {
        commandPaletteVisible = false
        commandPaletteFocused = false
        activeMode = .navigation
        statusMessage = "Navigation mode"
    }

    func selectNextSection() {
        selectSection(offset: 1)
    }

    func selectPreviousSection() {
        selectSection(offset: -1)
    }

    func selectNextKnowledgeObject(in objects: [KnowledgeObject]) {
        selectKnowledgeObject(offset: 1, in: objects)
    }

    func selectPreviousKnowledgeObject(in objects: [KnowledgeObject]) {
        selectKnowledgeObject(offset: -1, in: objects)
    }

    private func selectSection(offset: Int) {
        let sections = WorkspaceSection.allCases
        guard let currentIndex = sections.firstIndex(of: selectedSection) else {
            select(.library)
            return
        }

        let nextIndex = wrappedIndex(currentIndex + offset, count: sections.count)
        select(sections[nextIndex])
    }

    private func selectKnowledgeObject(offset: Int, in objects: [KnowledgeObject]) {
        guard !objects.isEmpty else {
            return
        }

        let currentIndex = selectedKnowledgeObjectID.flatMap { selectedID in
            objects.firstIndex { $0.id == selectedID }
        } ?? 0

        let nextIndex = wrappedIndex(currentIndex + offset, count: objects.count)
        select(objects[nextIndex])
    }

    private func wrappedIndex(_ index: Int, count: Int) -> Int {
        ((index % count) + count) % count
    }
}

enum AppZone: String, CaseIterable {
    case top
    case left
    case right

    var title: String {
        switch self {
        case .top: "Top"
        case .left: "Left"
        case .right: "Right"
        }
    }
}

enum AppZoneExpansion {
    case balanced
    case leftExpanded
    case rightExpanded
}

struct PDFSelectionContext: Equatable, Codable {
    let text: String
    let sourceAnchor: String
}

struct DocumentChatComposerRequest: Equatable {
    let noteID: UUID
    let selectionContext: PDFSelectionContext
}

enum DocumentChatUICommand: Equatable {
    case toggleHistory(noteID: UUID)
}

enum SelectionActionRequest {
    case addToDocumentNote
    case createStickyNote
    case highlight
    case underline
    case askDocument
    case explain
    case summarize
}

struct AIGenerationRequestContext: Equatable {
    let noteID: UUID
    let knowledgeObjectID: UUID
    let documentTitle: String
    let sourceAnchor: String
    let selectionText: String
    let operation: AIGenerationOperation
}

struct AIGenerationState: Equatable {
    let request: AIGenerationRequestContext
    var status: AIGenerationStatus
}

enum AIGenerationStatus: Equatable {
    case running
    case failed(String)

    var isRunning: Bool {
        if case .running = self {
            return true
        }

        return false
    }
}

enum AIGenerationOperation: String, Equatable {
    case explain = "Explain"
    case summarize = "Summarize"
    case askDocument = "Ask Document"

    var instruction: String {
        switch self {
        case .explain:
            "Explain the selected passage clearly for a research reader. Clarify terminology, assumptions, and implications. Return concise markdown only."
        case .summarize:
            "Summarize the selected passage for a research reader. Preserve the central claim, method, and any important qualifiers. Return concise markdown only."
        case .askDocument:
            "Answer questions about the provided document using only the supplied document content and conversation context. If the answer is not supported by the document, say so clearly. Every substantive claim must include one or more citations in the form [p12] using only the provided page numbers. Return concise markdown only."
        }
    }
}

enum NoteAnchorCodec {
    static let documentNoteAnchor = "document-note"
    static let askDocumentAnchor = "ask-document"
    private static let documentChatPrefix = "ask-document:"

    static func sticky(markerNumber: Int, selectionAnchor: String) -> String {
        "sticky:\(markerNumber)|\(selectionAnchor)"
    }

    static func documentChat(sessionID: UUID) -> String {
        "\(documentChatPrefix)\(sessionID.uuidString)"
    }

    static func explanation(selectionAnchor: String) -> String {
        "explain|\(selectionAnchor)"
    }

    static func isDocumentChatAnchor(_ sourceAnchor: String?) -> Bool {
        guard let sourceAnchor else {
            return false
        }

        return sourceAnchor == askDocumentAnchor || sourceAnchor.hasPrefix(documentChatPrefix)
    }

    static func documentChatSessionID(from sourceAnchor: String?) -> UUID? {
        guard let sourceAnchor else {
            return nil
        }

        if sourceAnchor == askDocumentAnchor {
            return nil
        }

        guard sourceAnchor.hasPrefix(documentChatPrefix) else {
            return nil
        }

        return UUID(uuidString: String(sourceAnchor.dropFirst(documentChatPrefix.count)))
    }

    static func stickyMarkerNumber(from sourceAnchor: String?) -> Int? {
        guard let sourceAnchor,
              sourceAnchor.hasPrefix("sticky:") else {
            return nil
        }

        let parts = sourceAnchor.split(separator: "|", maxSplits: 1).map(String.init)
        guard let markerPart = parts.first?.replacingOccurrences(of: "sticky:", with: ""),
              let markerNumber = Int(markerPart) else {
            return nil
        }

        return markerNumber
    }

    static func stickySelectionAnchor(from sourceAnchor: String?) -> String? {
        guard let sourceAnchor,
              sourceAnchor.hasPrefix("sticky:") else {
            return nil
        }

        let parts = sourceAnchor.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else {
            return nil
        }

        return parts[1]
    }

    static func explanationSelectionAnchor(from sourceAnchor: String?) -> String? {
        guard let sourceAnchor,
              sourceAnchor.hasPrefix("explain|") else {
            return nil
        }

        return String(sourceAnchor.dropFirst("explain|".count))
    }
}

struct SelectionWorkItem: Identifiable, Equatable {
    let id: UUID
    var kind: SelectionWorkItemKind
    var title: String
    var body: String
    var sourceAnchor: String
    var markerNumber: Int
    var relatedID: UUID?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        kind: SelectionWorkItemKind,
        title: String,
        body: String,
        sourceAnchor: String,
        markerNumber: Int,
        relatedID: UUID? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.body = body
        self.sourceAnchor = sourceAnchor
        self.markerNumber = markerNumber
        self.relatedID = relatedID
        self.createdAt = createdAt
    }
}

enum SelectionWorkItemKind: String {
    case documentNote = "Doc Note"
    case documentChat = "Ask Doc"
    case stickyNote = "Sticky"
    case annotation = "Annotation"
    case explanation = "Explain"
    case summary = "Summary"

    var symbolName: String {
        switch self {
        case .documentNote:
            "doc.text"
        case .documentChat:
            "message"
        case .stickyNote:
            "note"
        case .annotation:
            "highlighter"
        case .explanation:
            "sparkles"
        case .summary:
            "text.badge.checkmark"
        }
    }
}

enum PDFReaderCommand {
    case zoomIn
    case zoomOut
    case fitWidth
    case previousPage
    case nextPage
    case searchNext
}

enum WorkspaceSection: String, CaseIterable, Identifiable {
    case library
    case reader
    case notes
    case search
    case imports

    var id: String { rawValue }

    var title: String {
        switch self {
        case .library:
            "Library"
        case .reader:
            "Reader"
        case .notes:
            "Notes"
        case .search:
            "Search"
        case .imports:
            "Imports"
        }
    }

    var symbolName: String {
        switch self {
        case .library:
            "books.vertical"
        case .reader:
            "doc.richtext"
        case .notes:
            "note.text"
        case .search:
            "magnifyingglass"
        case .imports:
            "tray.and.arrow.down"
        }
    }
}

enum WorkspaceMode: String {
    case navigation = "NAV"
    case selection = "SEL"
    case annotation = "ANN"
    case insert = "INS"
    case command = "CMD"

    var title: String {
        switch self {
        case .navigation:
            "Navigation"
        case .selection:
            "Selection"
        case .annotation:
            "Annotation"
        case .insert:
            "Insert"
        case .command:
            "Command"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum LibraryPresentation: String, CaseIterable, Identifiable {
    case grid
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grid: "Grid"
        case .list: "List"
        }
    }

    var symbolName: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}

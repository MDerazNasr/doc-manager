import AppKit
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
    @Published var topBarSelection = TopBarSelection.section(0)
    @Published var topBarActivationSerial = 0
    @Published var topBarSearchFocusRequestID = 0
    @Published var topBarPopup: TopBarPopupKind?
    @Published var topBarPopupSelectionIndex = 0
    @Published var topBarPopupActivationSerial = 0
    @Published var topBarImportLinkDraft = ""
    @Published var topBarImportLinkFocusRequestID = 0
    @Published var topBarSettingsRow = 0
    @Published var leftZoneLayer: LeftZoneLayer = .toolbar
    @Published var leftToolbarSelection: LeftToolbarSelection = .previousPage
    @Published var leftSelectionActionSelection: LeftSelectionActionSelection = .addToDocumentNote
    @Published var rightZoneLayer: RightZoneLayer = .workspace
    @Published var rightZoneLauncherVisible = false
    @Published var rightWorkspaceSelection: RightWorkspaceSelection = .newNote
    @Published var rightWorkspaceNoteIDs: [UUID] = []
    @Published var rightWorkspaceSelectedNoteID: UUID?
    @Published var importsWorkspaceSelection: ImportsWorkspaceSelection = .importPDF
    @Published var rightDetailActionSelection: RightDetailActionSelection = .copy
    @Published var rightDocumentLayer: RightDocumentLayer = .toolbar
    @Published var documentToolbarSelection: DocumentToolbarSelection = .find
    @Published var documentToolbarPopup: DocumentToolbarPopupKind?
    @Published var documentToolbarPopupSelectionIndex = 0
    @Published var documentToolbarActivationSerial = 0
    @Published var documentEditorMode: DocumentEditorMode = .normal
    @Published var documentNoteFocusMode: DocumentEditorFocusMode = .insert
    @Published var readerToolbarActivationSerial = 0
    @Published var readerSelectionActionActivationSerial = 0
    @Published var readerSearchFocusRequestID = 0
    @Published var documentNoteFocusRequestID = 0
    @Published var rightDetailActivationSerial = 0
    @Published var rightWorkspaceActivationSerial = 0
    @Published var zoneTypingContext: ZoneTypingContext?
    @Published var readerDocumentAtTop = true
    @Published var readerDocumentAtBottom = false
    @Published var sidebarVisible = true
    @Published var contextPanelVisible = true
    @Published var statusMessage = "Ready"
    var selectionMarkerCounter = 0
    var aiGenerationTask: Task<Void, Never>?
    var readerDetailVisibleBeforeExpansion = true
    var lastLowerFocusedZone: AppZone = .left

    func select(_ section: WorkspaceSection) {
        selectedSection = section
        rightZoneLauncherVisible = false
        if section == .reader {
            focusZone(.left)
        } else {
            rightZoneSection = section
            focusZone(.right)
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
        rightZoneLauncherVisible = false
        focusZone(.left)
        statusMessage = "Opened \(object.title)"
    }

    func openSettings() {
        openTopBarPopup(.settings)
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
        focusZone(.left)
    }

    func showSelectionCommentComposer() {
        selectionCommentComposerVisible = true
        readerDetailVisible = true
        statusMessage = "Enter comment for selection"
    }
}

enum PDFReaderCommand {
    case zoomIn
    case zoomOut
    case fitWidth
    case previousPage
    case nextPage
    case scrollUp
    case scrollDown
    case pageUp
    case pageDown
    case jumpTop
    case jumpBottom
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

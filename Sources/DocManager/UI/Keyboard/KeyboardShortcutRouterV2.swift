import Foundation

@MainActor
enum KeyboardShortcutRouterV2 {
    private static var pendingReaderG = false

    static func handle(_ event: KeyboardEvent, appState: AppState, knowledgeObjects: [KnowledgeObject]) -> Bool {
        if handleResizeShortcut(event, appState: appState) {
            return true
        }

        if event.hasCommand, event.characters == "j" {
            appState.performCommandJump()
            return true
        }

        if event.hasControl, event.keyCode == KeyboardKeyCode.a {
            appState.armZoneNavigation()
            return true
        }

        if appState.zoneNavigationArmed {
            return handleZoneShortcut(event, appState: appState)
        }

        if appState.commandPaletteVisible || appState.commandPaletteFocused {
            return handleCommandPaletteShortcut(event, appState: appState)
        }

        if appState.topBarPopup != nil {
            return handleTopBarPopupShortcut(event, appState: appState)
        }

        if appState.focusedZone == .right, appState.documentToolbarPopup != nil {
            return handleRightPopupShortcut(event, appState: appState, knowledgeObjects: knowledgeObjects)
        }

        if documentEditorOwnsKeys(event, appState: appState, knowledgeObjects: knowledgeObjects) {
            return false
        }

        if isTypingInZone(appState) {
            if event.keyCode == KeyboardKeyCode.escape {
                appState.exitTypingContext()
                AppKitResponderBridge.clearFirstResponder()
                return true
            }
            return false
        }

        if TextInputFocusDetector.isTextInputActive {
            if event.keyCode == KeyboardKeyCode.escape {
                appState.exitTypingContext()
                AppKitResponderBridge.clearFirstResponder()
                return true
            }
            return false
        }

        if handleGlobalShortcut(event, appState: appState) {
            return true
        }

        switch appState.focusedZone {
        case .top:
            return handleTopZoneShortcut(event, appState: appState)
        case .left:
            return handleLeftZoneShortcut(event, appState: appState)
        case .right:
            return handleRightZoneShortcut(event, appState: appState, knowledgeObjects: knowledgeObjects)
        }
    }

    private static func handleResizeShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        guard event.hasControl else {
            return false
        }

        switch event.keyCode {
        case KeyboardKeyCode.leftArrow, KeyboardKeyCode.rightArrow, KeyboardKeyCode.upArrow, KeyboardKeyCode.downArrow:
            return appState.resizeFocusedSideZone(using: event.keyCode)
        default:
            return false
        }
    }

    private static func handleZoneShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        guard event.hasControl || event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.keyCode {
        case KeyboardKeyCode.h:
            return appState.handleZoneNavigation("h")
        case KeyboardKeyCode.j:
            return appState.handleZoneNavigation("j")
        case KeyboardKeyCode.k:
            return appState.handleZoneNavigation("k")
        case KeyboardKeyCode.l:
            return appState.handleZoneNavigation("l")
        case KeyboardKeyCode.escape:
            return appState.handleZoneNavigation("\u{1b}")
        default:
            return false
        }
    }

    private static func handleCommandPaletteShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if event.keyCode == KeyboardKeyCode.escape {
            appState.closeCommandPalette()
            return true
        }
        return false
    }

    private static func handleTopBarPopupShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if event.keyCode == KeyboardKeyCode.escape {
            appState.closeTopBarPopup()
            return true
        }

        if appState.topBarPopup == .importLink, TextInputFocusDetector.isTextInputActive {
            if isConfirmKey(event) {
                appState.activateTopBarPopup()
                return true
            }
            return false
        }

        if isConfirmKey(event) {
            appState.activateTopBarPopup()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters {
        case "h":
            appState.moveTopBarPopupHorizontal(-1)
            return true
        case "l":
            appState.moveTopBarPopupHorizontal(1)
            return true
        case "j":
            appState.moveTopBarPopupVertical(1)
            return true
        case "k":
            appState.moveTopBarPopupVertical(-1)
            return true
        default:
            return false
        }
    }

    private static func handleRightPopupShortcut(
        _ event: KeyboardEvent,
        appState: AppState,
        knowledgeObjects: [KnowledgeObject]
    ) -> Bool {
        if event.keyCode == KeyboardKeyCode.escape {
            appState.documentToolbarPopup = nil
            return true
        }

        if isConfirmKey(event) {
            appState.activateRightZoneSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters {
        case "j":
            appState.moveRightZoneVertical(1, knowledgeObjects: knowledgeObjects)
            return true
        case "k":
            appState.moveRightZoneVertical(-1, knowledgeObjects: knowledgeObjects)
            return true
        default:
            return true
        }
    }

    private static func handleTopZoneShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if isConfirmKey(event) {
            appState.activateTopBarSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.keyCode {
        case KeyboardKeyCode.h:
            appState.moveTopBarSelectionLeft()
            return true
        case KeyboardKeyCode.l:
            appState.moveTopBarSelectionRight()
            return true
        case KeyboardKeyCode.j, KeyboardKeyCode.k:
            return true
        default:
            return false
        }
    }

    private static func handleLeftZoneShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if appState.leftZoneLayer == .document, handleReaderDocumentShortcut(event, appState: appState) {
            return true
        }

        if isConfirmKey(event) {
            appState.activateLeftZoneSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.keyCode {
        case KeyboardKeyCode.h:
            appState.moveLeftZoneHorizontal(-1)
            return true
        case KeyboardKeyCode.l:
            appState.moveLeftZoneHorizontal(1)
            return true
        case KeyboardKeyCode.j:
            appState.moveLeftZoneVertical(1)
            return true
        case KeyboardKeyCode.k:
            appState.moveLeftZoneVertical(-1)
            return true
        default:
            return false
        }
    }

    private static func handleReaderDocumentShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if event.hasControl {
            switch event.characters {
            case "u":
                appState.sendPDFReaderCommand(.pageUp)
                pendingReaderG = false
                return true
            case "d":
                appState.sendPDFReaderCommand(.pageDown)
                pendingReaderG = false
                return true
            default:
                break
            }
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            pendingReaderG = false
            return false
        }

        if event.rawCharacters == "G" {
            appState.sendPDFReaderCommand(.jumpTop)
            pendingReaderG = false
            return true
        }

        if event.characters == "g" {
            if pendingReaderG {
                appState.sendPDFReaderCommand(.jumpBottom)
                pendingReaderG = false
            } else {
                pendingReaderG = true
            }
            return true
        }

        switch event.characters {
        case "j":
            appState.sendPDFReaderCommand(.scrollDown)
            pendingReaderG = false
            return true
        case "k":
            appState.sendPDFReaderCommand(.scrollUp)
            pendingReaderG = false
            return true
        default:
            pendingReaderG = false
            return false
        }
    }

    private static func handleRightZoneShortcut(
        _ event: KeyboardEvent,
        appState: AppState,
        knowledgeObjects: [KnowledgeObject]
    ) -> Bool {
        if event.hasCommand, event.characters == "w" {
            appState.closeCurrentRightTab()
            return true
        }

        if event.hasCommand, event.characters == "t" {
            appState.openRightZoneLauncher()
            return true
        }

        if isConfirmKey(event) {
            appState.activateRightZoneSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.keyCode {
        case KeyboardKeyCode.h:
            appState.moveRightZoneHorizontal(-1)
            return true
        case KeyboardKeyCode.l:
            appState.moveRightZoneHorizontal(1)
            return true
        case KeyboardKeyCode.j:
            appState.moveRightZoneVertical(1, knowledgeObjects: knowledgeObjects)
            return true
        case KeyboardKeyCode.k:
            appState.moveRightZoneVertical(-1, knowledgeObjects: knowledgeObjects)
            return true
        case KeyboardKeyCode.a:
            return false
        default:
            return handleRightZoneInsertShortcut(event, appState: appState)
        }
    }

    private static func handleRightZoneInsertShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        if event.characters == "i",
           appState.rightZoneLayer == .content,
           appState.selectedRightNoteTab?.kind == .documentNote {
            appState.rightDocumentLayer = .editor
            appState.requestDocumentNoteFocus(mode: .insert)
            return true
        }

        return false
    }

    private static func handleGlobalShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if event.hasCommand, event.characters == "k" {
            appState.openCommandPalette()
            return true
        }

        if event.hasCommand, event.hasOption, event.characters == "s" {
            appState.select(.search)
            return true
        }

        if event.hasCommand, let section = sectionForCommandNumber(event.characters) {
            appState.select(section)
            return true
        }

        if event.keyCode == KeyboardKeyCode.escape {
            appState.exitToNavigationMode()
            return true
        }

        return false
    }

    private static func isTypingInZone(_ appState: AppState) -> Bool {
        switch appState.zoneTypingContext {
        case .documentNoteEditor, .documentChatComposer, .readerSearch, .topBarImportLink:
            return true
        case .none:
            return false
        }
    }

    private static func documentEditorOwnsKeys(
        _ event: KeyboardEvent,
        appState: AppState,
        knowledgeObjects: [KnowledgeObject]
    ) -> Bool {
        guard appState.focusedZone == .right,
              appState.rightZoneLayer == .content,
              appState.rightDocumentLayer == .editor,
              appState.selectedRightNoteTab?.kind == .documentNote else {
            return false
        }

        if event.hasCommand, event.characters == "w" || event.characters == "t" {
            return handleRightZoneShortcut(event, appState: appState, knowledgeObjects: knowledgeObjects)
        }

        return true
    }

    private static func isConfirmKey(_ event: KeyboardEvent) -> Bool {
        event.keyCode == KeyboardKeyCode.enter ||
        event.keyCode == KeyboardKeyCode.returnKey ||
        event.characters == " "
    }

    private static func sectionForCommandNumber(_ number: String) -> WorkspaceSection? {
        switch number {
        case "1":
            .library
        case "2":
            .reader
        case "3":
            .notes
        case "4":
            .search
        case "5":
            .imports
        default:
            nil
        }
    }
}

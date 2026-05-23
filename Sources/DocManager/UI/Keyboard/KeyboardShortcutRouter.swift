import AppKit
import Foundation

@MainActor
enum KeyboardShortcutRouter {
    private static var pendingReaderG = false

    static func handle(_ event: KeyboardEvent, appState: AppState, knowledgeObjects: [KnowledgeObject]) -> Bool {
        if event.hasControl, handleResizeShortcut(event, appState: appState) {
            return true
        }

        if event.hasCommand, event.characters.lowercased() == "j" {
            appState.performCommandJump()
            return true
        }

        if event.hasControl, event.keyCode == KeyCode.a {
            appState.armZoneNavigation()
            return true
        }

        if appState.zoneNavigationArmed {
            if handleZoneShortcut(event, appState: appState) {
                return true
            }
        }

        if appState.commandPaletteFocused || appState.commandPaletteVisible {
            if event.keyCode == KeyCode.escape {
                appState.closeCommandPalette()
                return true
            }
            return false
        }

        if appState.topBarPopup != nil {
            return handleTopBarPopupShortcut(event, appState: appState)
        }

        if appState.zoneTypingContext == .documentNoteEditor || appState.zoneTypingContext == .documentChatComposer {
            return false
        }

        if TextInputFocusDetector.isTextInputActive {
            if event.keyCode == KeyCode.escape {
                appState.exitTypingContext()
                AppKitResponderBridge.clearFirstResponder()
                return true
            }
            return false
        }

        if shouldPassToDocumentEditor(event, appState: appState) {
            return false
        }

        if shouldRouteToFocusedZone(event) {
            switch appState.focusedZone {
            case .top:
                _ = handleTopZoneShortcut(event, appState: appState)
                return true
            case .left:
                _ = handleLeftZoneShortcut(event, appState: appState)
                return true
            case .right:
                _ = handleRightZoneShortcut(event, appState: appState, knowledgeObjects: knowledgeObjects)
                return true
            }
        }

        if handleGlobalShortcut(event, appState: appState) {
            return true
        }

        if handleModeShortcut(event, appState: appState) {
            return true
        }

        if appState.activeMode == .navigation,
           event.hasOnlyShiftOrNoModifiers,
           handleNavigationShortcut(event, appState: appState, knowledgeObjects: knowledgeObjects) {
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

        if event.hasCommand, event.hasOption, event.characters == "0" {
            appState.toggleReaderDetailPane()
            return true
        }

        if event.hasCommand, let section = sectionForCommandNumber(event.characters) {
            appState.select(section)
            return true
        }

        if event.hasCommand, event.hasShift {
            switch event.characters.lowercased() {
            case "d":
                appState.requestSelectionAction(.addToDocumentNote)
                return true
            case "t":
                appState.requestSelectionAction(.createStickyNote)
                return true
            case "h":
                appState.requestSelectionAction(.highlight)
                return true
            case "u":
                appState.requestSelectionAction(.underline)
                return true
            case "q":
                appState.requestSelectionAction(.askDocument)
                return true
            case "m":
                appState.showSelectionCommentComposer()
                return true
            case "e":
                appState.requestSelectionAction(.explain)
                return true
            case "r":
                appState.requestSelectionAction(.summarize)
                return true
            default:
                break
            }
        }

        if event.keyCode == KeyCode.escape {
            if appState.zoneNavigationArmed {
                appState.disarmZoneNavigation()
                return true
            }

            if appState.commandPaletteVisible {
                appState.closeCommandPalette()
                return true
            }

            appState.exitToNavigationMode()
            return true
        }

        return false
    }

    private static func handleZoneShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        guard event.hasControl || event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.keyCode {
        case KeyCode.h:
            return appState.handleZoneNavigation("h")
        case KeyCode.j:
            return appState.handleZoneNavigation("j")
        case KeyCode.k:
            return appState.handleZoneNavigation("k")
        case KeyCode.l:
            return appState.handleZoneNavigation("l")
        case KeyCode.escape:
            return appState.handleZoneNavigation("\u{1b}")
        default:
            return false
        }
    }

    private static func handleResizeShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        switch event.keyCode {
        case KeyCode.leftArrow, KeyCode.rightArrow, KeyCode.upArrow, KeyCode.downArrow:
            return appState.resizeFocusedSideZone(using: event.keyCode)
        default:
            return false
        }
    }

    private static func handleTopZoneShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if event.keyCode == KeyCode.enter || event.keyCode == KeyCode.returnKey {
            appState.activateTopBarSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters {
        case "h":
            appState.moveTopBarSelectionLeft()
            return true
        case "j":
            return true
        case "k":
            return true
        case "l":
            appState.moveTopBarSelectionRight()
            return true
        default:
            return false
        }
    }

    private static func handleTopBarPopupShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if event.keyCode == KeyCode.escape {
            appState.closeTopBarPopup()
            return true
        }

        if appState.topBarPopup == .importLink, TextInputFocusDetector.isTextInputActive {
            if event.keyCode == KeyCode.enter || event.keyCode == KeyCode.returnKey {
                appState.activateTopBarPopup()
                return true
            }
            return false
        }

        if event.keyCode == KeyCode.enter || event.keyCode == KeyCode.returnKey {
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

    private static func handleLeftZoneShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        if appState.leftZoneLayer == .document {
            if handleReaderDocumentShortcut(event, appState: appState) {
                return true
            }
        } else {
            pendingReaderG = false
        }

        if event.keyCode == KeyCode.enter || event.keyCode == KeyCode.returnKey {
            appState.activateLeftZoneSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters {
        case "h":
            appState.moveLeftZoneHorizontal(-1)
            return true
        case "l":
            appState.moveLeftZoneHorizontal(1)
            return true
        case "j":
            appState.moveLeftZoneVertical(1)
            return true
        case "k":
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

        if event.hasOnlyShiftOrNoModifiers {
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
                appState.moveLeftZoneVertical(-1)
                pendingReaderG = false
                return true
            default:
                pendingReaderG = false
            }
        } else {
            pendingReaderG = false
        }

        return false
    }

    private static func handleRightZoneShortcut(
        _ event: KeyboardEvent,
        appState: AppState,
        knowledgeObjects: [KnowledgeObject]
    ) -> Bool {
        if event.keyCode == KeyCode.escape, appState.documentToolbarPopup != nil {
            appState.documentToolbarPopup = nil
            return true
        }

        if event.hasCommand, event.characters.lowercased() == "w" {
            appState.closeCurrentRightTab()
            return true
        }

        if event.hasCommand, event.characters.lowercased() == "t" {
            appState.openRightZoneLauncher()
            return true
        }

        if event.keyCode == KeyCode.enter || event.keyCode == KeyCode.returnKey {
            appState.activateRightZoneSelection()
            return true
        }

        if event.characters == " " {
            appState.activateRightZoneSelection()
            return true
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters {
        case "h":
            appState.moveRightZoneHorizontal(-1)
            return true
        case "l":
            appState.moveRightZoneHorizontal(1)
            return true
        case "j":
            appState.moveRightZoneVertical(1, knowledgeObjects: knowledgeObjects)
            return true
        case "k":
            appState.moveRightZoneVertical(-1, knowledgeObjects: knowledgeObjects)
            return true
        case "i":
            if appState.rightZoneLayer == .content,
               appState.selectedRightNoteTab?.kind == .documentNote {
                appState.rightDocumentLayer = .editor
                appState.requestDocumentNoteFocus(mode: .insert)
                return true
            }
            return false
        default:
            return false
        }
    }

    private static func handleModeShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters {
        case "n":
            appState.setMode(.navigation)
        case "v":
            appState.setMode(.selection)
        case "a":
            appState.setMode(.annotation)
        case "i":
            appState.setMode(.insert)
        case ":":
            appState.setMode(.command)
            appState.openCommandPalette(query: ":")
        default:
            return false
        }

        return true
    }

    private static func handleNavigationShortcut(
        _ event: KeyboardEvent,
        appState: AppState,
        knowledgeObjects: [KnowledgeObject]
    ) -> Bool {
        switch event.characters {
        case "j":
            appState.selectNextKnowledgeObject(in: knowledgeObjects)
        case "k":
            appState.selectPreviousKnowledgeObject(in: knowledgeObjects)
        case "h":
            appState.selectPreviousSection()
        case "l":
            appState.selectNextSection()
        default:
            return false
        }

        return true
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

    private static func shouldRouteToFocusedZone(_ event: KeyboardEvent) -> Bool {
        if event.keyCode == KeyCode.enter || event.keyCode == KeyCode.returnKey {
            return true
        }

        if event.hasControl {
            switch event.characters.lowercased() {
            case "u", "d":
                return true
            default:
                return false
            }
        }

        guard event.hasOnlyShiftOrNoModifiers else {
            return false
        }

        switch event.characters.lowercased() {
        case "h", "j", "k", "l", "i", " ", "g":
            return true
        default:
            return false
        }
    }

    private static func shouldPassToDocumentEditor(_ event: KeyboardEvent, appState: AppState) -> Bool { false }
}

private enum KeyCode {
    static let a: UInt16 = 0
    static let h: UInt16 = 4
    static let l: UInt16 = 37
    static let j: UInt16 = 38
    static let k: UInt16 = 40
    static let escape: UInt16 = 53
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
    static let downArrow: UInt16 = 125
    static let upArrow: UInt16 = 126
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
}

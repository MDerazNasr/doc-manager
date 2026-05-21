import Foundation

@MainActor
enum KeyboardShortcutRouter {
    static func handle(_ event: KeyboardEvent, appState: AppState, knowledgeObjects: [KnowledgeObject]) -> Bool {
        if event.hasControl, handleResizeShortcut(event, appState: appState) {
            return true
        }

        if event.hasControl, event.characters == "a" {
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

        if TextInputFocusDetector.isTextInputActive {
            return false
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

        return appState.handleZoneNavigation(event.characters)
    }

    private static func handleResizeShortcut(_ event: KeyboardEvent, appState: AppState) -> Bool {
        switch event.keyCode {
        case KeyCode.leftArrow, KeyCode.rightArrow, KeyCode.upArrow, KeyCode.downArrow:
            return appState.resizeFocusedSideZone(using: event.keyCode)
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
}

private enum KeyCode {
    static let escape: UInt16 = 53
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
    static let downArrow: UInt16 = 125
    static let upArrow: UInt16 = 126
}

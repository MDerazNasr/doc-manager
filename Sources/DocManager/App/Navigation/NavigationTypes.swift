import Foundation
import SwiftUI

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

enum TopBarSelection: Equatable {
    case section(Int)
    case searchField
    case commandPalette
    case importPDF
    case importLink
    case export
    case settings

    var movedLeft: TopBarSelection {
        switch self {
        case .section(let index):
            return .section(max(0, index - 1))
        case .searchField:
            return .section(WorkspaceSection.allCases.count - 1)
        case .commandPalette:
            return .section(WorkspaceSection.allCases.count - 1)
        case .importPDF:
            return .commandPalette
        case .importLink:
            return .importPDF
        case .export:
            return .importLink
        case .settings:
            return .export
        }
    }

    var movedRight: TopBarSelection {
        switch self {
        case .section(let index):
            if index >= WorkspaceSection.allCases.count - 1 {
                return .commandPalette
            }
            return .section(index + 1)
        case .searchField:
            return .commandPalette
        case .commandPalette:
            return .importPDF
        case .importPDF:
            return .importLink
        case .importLink:
            return .export
        case .export:
            return .settings
        case .settings:
            return .settings
        }
    }

    var movedUp: TopBarSelection { self }
    var movedDown: TopBarSelection { self }
}

enum LeftZoneLayer {
    case header
    case toolbar
    case selectionActions
    case document
}

enum LeftToolbarSelection: CaseIterable {
    case previousPage
    case nextPage
    case zoomOut
    case zoomIn
    case search
    case searchNext
    case askDocument
    case createDocumentNote
}

enum LeftSelectionActionSelection: CaseIterable {
    case addToDocumentNote
    case createStickyNote
    case highlight
    case underline
    case copy
    case comment
    case explain
    case askDocument
    case summarize
    case clear
}

enum RightZoneLayer {
    case workspace
    case tabs
    case actions
    case content
}

enum TopBarPopupKind {
    case importPDF
    case importLink
    case export
    case settings

    var title: String {
        switch self {
        case .importPDF: "Import PDF"
        case .importLink: "Import Link"
        case .export: "Export"
        case .settings: "Settings"
        }
    }
}

enum RightWorkspaceSelection: CaseIterable {
    case newNote
    case newChat
}

enum ImportsWorkspaceSelection: CaseIterable {
    case importPDF
    case importLink
}

enum RightDocumentLayer {
    case toolbar
    case editor
}

enum DocumentToolbarSelection: CaseIterable {
    case find
    case undo
    case redo
    case zoom
    case style
    case fontFamily
    case fontSize
    case bold
    case italic
    case underline
    case textColor
    case highlightColor
    case link
    case alignLeft
    case alignCenter
    case alignRight
    case more
}

enum DocumentToolbarPopupKind {
    case zoom
    case style
    case fontFamily
    case fontSize
    case more
}

enum RightDetailActionSelection: CaseIterable {
    case history
    case newChat
    case regenerate
    case copy
    case export
    case fullScreen
    case delete
}

enum ZoneTypingContext {
    case topBarImportLink
    case readerSearch
    case documentNoteEditor
    case documentChatComposer
}

enum DocumentEditorFocusMode {
    case normal
    case insert
}

enum DocumentEditorMode {
    case normal
    case insert
    case visual
}

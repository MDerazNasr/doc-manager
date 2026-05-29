import CoreGraphics
import Foundation

enum ObsidianDocumentNotePresentationV2 {
    case pane
    case page
}

enum ObsidianEditorTextStyleV2: CaseIterable {
    case title
    case heading
    case subheading
    case body

    var title: String {
        switch self {
        case .title: return "Title"
        case .heading: return "Heading 1"
        case .subheading: return "Heading 2"
        case .body: return "Normal text"
        }
    }

    static let availableSizes: [CGFloat] = [12, 14, 15, 16, 18, 20, 22, 24, 28, 32]
}

enum ObsidianEditorFontFamilyV2: CaseIterable {
    case system
    case serif
    case mono
    case menlo
    case monaco
    case courier

    var title: String {
        switch self {
        case .system: return "System"
        case .serif: return "Serif"
        case .mono: return "SF Mono"
        case .menlo: return "Menlo"
        case .monaco: return "Monaco"
        case .courier: return "Courier New"
        }
    }

    var cssValue: String {
        switch self {
        case .system:
            return "Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
        case .serif:
            return "Georgia, 'Times New Roman', serif"
        case .mono:
            return "'SF Mono', Menlo, Monaco, 'Courier New', monospace"
        case .menlo:
            return "Menlo, monospace"
        case .monaco:
            return "Monaco, monospace"
        case .courier:
            return "'Courier New', monospace"
        }
    }
}

enum ObsidianEditorAlignmentV2: String {
    case left
    case center
    case right
}

enum ObsidianEditorCommandV2 {
    case undo
    case redo
    case find
    case bold
    case italic
    case underline
    case insertLink
    case style(ObsidianEditorTextStyleV2)
    case setFontFamily(ObsidianEditorFontFamilyV2)
    case setFontSize(CGFloat)
    case bulletedList
    case numberedList
    case checklist
    case indent
    case outdent
    case clearFormatting
    case align(ObsidianEditorAlignmentV2)

    var javaScript: String {
        switch self {
        case .undo:
            return "window.marginaliaRunCommand('undo');"
        case .redo:
            return "window.marginaliaRunCommand('redo');"
        case .find:
            return "window.marginaliaRunCommand('find');"
        case .bold:
            return "window.marginaliaRunCommand('bold');"
        case .italic:
            return "window.marginaliaRunCommand('italic');"
        case .underline:
            return "window.marginaliaRunCommand('underline');"
        case .insertLink:
            return "window.marginaliaRunCommand('link');"
        case .style(let style):
            return "window.marginaliaRunCommand('style', {value: '\(style.commandValue)'});"
        case .setFontFamily(let family):
            return "window.marginaliaSetEditorFont('\(Self.escape(family.cssValue))', null);"
        case .setFontSize(let size):
            return "window.marginaliaSetEditorFont(null, \(size));"
        case .bulletedList:
            return "window.marginaliaRunCommand('bulletedList');"
        case .numberedList:
            return "window.marginaliaRunCommand('numberedList');"
        case .checklist:
            return "window.marginaliaRunCommand('checklist');"
        case .indent:
            return "window.marginaliaRunCommand('indent');"
        case .outdent:
            return "window.marginaliaRunCommand('outdent');"
        case .clearFormatting:
            return "window.marginaliaRunCommand('clearFormatting');"
        case .align(let alignment):
            return "window.marginaliaRunCommand('align', {value: '\(alignment.rawValue)'});"
        }
    }

    private static func escape(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
    }
}

private extension ObsidianEditorTextStyleV2 {
    var commandValue: String {
        switch self {
        case .title: return "title"
        case .heading: return "heading"
        case .subheading: return "subheading"
        case .body: return "body"
        }
    }
}

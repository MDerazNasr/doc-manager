import Foundation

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
    case focusComposer(noteID: UUID)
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

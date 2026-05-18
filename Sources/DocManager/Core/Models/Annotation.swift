import Foundation
import SwiftData

@Model
final class Annotation {
    @Attribute(.unique) var id: UUID
    var kindRawValue: String
    var colorRawValue: String
    var selectedText: String
    var comment: String
    var sourceAnchor: String?
    var createdAt: Date
    var updatedAt: Date
    var knowledgeObject: KnowledgeObject?

    init(
        id: UUID = UUID(),
        kind: AnnotationKind,
        color: AnnotationColor = .yellow,
        selectedText: String,
        comment: String = "",
        sourceAnchor: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        knowledgeObject: KnowledgeObject? = nil
    ) {
        self.id = id
        self.kindRawValue = kind.rawValue
        self.colorRawValue = color.rawValue
        self.selectedText = selectedText
        self.comment = comment
        self.sourceAnchor = sourceAnchor
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.knowledgeObject = knowledgeObject
    }

    var kind: AnnotationKind {
        AnnotationKind(rawValue: kindRawValue) ?? .highlight
    }

    var color: AnnotationColor {
        AnnotationColor(rawValue: colorRawValue) ?? .yellow
    }
}

enum AnnotationKind: String, Codable, CaseIterable {
    case highlight = "Highlight"
    case underline = "Underline"
    case strikethrough = "Strike-through"
    case comment = "Comment"
}

enum AnnotationColor: String, Codable, CaseIterable {
    case yellow = "Yellow"
    case green = "Green"
    case blue = "Blue"
    case pink = "Pink"
    case graphite = "Graphite"
}

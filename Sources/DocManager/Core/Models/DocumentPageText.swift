import Foundation
import SwiftData

@Model
final class DocumentPageText {
    @Attribute(.unique) var id: UUID
    var pageIndex: Int
    var text: String
    var characterCount: Int
    var createdAt: Date
    var knowledgeObject: KnowledgeObject?

    init(
        id: UUID = UUID(),
        pageIndex: Int,
        text: String,
        createdAt: Date = .now,
        knowledgeObject: KnowledgeObject? = nil
    ) {
        self.id = id
        self.pageIndex = pageIndex
        self.text = text
        self.characterCount = text.count
        self.createdAt = createdAt
        self.knowledgeObject = knowledgeObject
    }
}

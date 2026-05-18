import Foundation
import SwiftData

@Model
final class ResearchNote {
    @Attribute(.unique) var id: UUID
    var title: String
    var markdown: String
    var richTextData: Data?
    var sourceAnchor: String?
    var createdAt: Date
    var updatedAt: Date
    var knowledgeObject: KnowledgeObject?

    init(
        id: UUID = UUID(),
        title: String,
        markdown: String = "",
        richTextData: Data? = nil,
        sourceAnchor: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        knowledgeObject: KnowledgeObject? = nil
    ) {
        self.id = id
        self.title = title
        self.markdown = markdown
        self.richTextData = richTextData
        self.sourceAnchor = sourceAnchor
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.knowledgeObject = knowledgeObject
    }
}

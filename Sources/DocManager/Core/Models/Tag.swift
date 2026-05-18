import Foundation
import SwiftData

@Model
final class Tag {
    @Attribute(.unique) var id: UUID
    var name: String
    var colorName: String
    var createdAt: Date

    @Relationship
    var knowledgeObjects: [KnowledgeObject]

    init(
        id: UUID = UUID(),
        name: String,
        colorName: String = "accent",
        createdAt: Date = .now,
        knowledgeObjects: [KnowledgeObject] = []
    ) {
        self.id = id
        self.name = name
        self.colorName = colorName
        self.createdAt = createdAt
        self.knowledgeObjects = knowledgeObjects
    }
}

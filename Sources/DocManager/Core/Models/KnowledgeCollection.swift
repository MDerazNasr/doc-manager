import Foundation
import SwiftData

@Model
final class KnowledgeCollection {
    @Attribute(.unique) var id: UUID
    var name: String
    var symbolName: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship
    var knowledgeObjects: [KnowledgeObject]

    init(
        id: UUID = UUID(),
        name: String,
        symbolName: String = "folder",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        knowledgeObjects: [KnowledgeObject] = []
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.knowledgeObjects = knowledgeObjects
    }
}

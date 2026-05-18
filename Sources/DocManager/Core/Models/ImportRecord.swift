import Foundation
import SwiftData

@Model
final class ImportRecord {
    @Attribute(.unique) var id: UUID
    var source: String
    var statusRawValue: String
    var createdAt: Date
    var completedAt: Date?
    var errorMessage: String?
    var knowledgeObject: KnowledgeObject?

    init(
        id: UUID = UUID(),
        source: String,
        status: ImportStatus = .queued,
        createdAt: Date = .now,
        completedAt: Date? = nil,
        errorMessage: String? = nil,
        knowledgeObject: KnowledgeObject? = nil
    ) {
        self.id = id
        self.source = source
        self.statusRawValue = status.rawValue
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.errorMessage = errorMessage
        self.knowledgeObject = knowledgeObject
    }

    var status: ImportStatus {
        get {
            ImportStatus(rawValue: statusRawValue) ?? .queued
        }
        set {
            statusRawValue = newValue.rawValue
        }
    }
}

enum ImportStatus: String, Codable, CaseIterable {
    case queued = "Queued"
    case processing = "Processing"
    case completed = "Completed"
    case failed = "Failed"
}

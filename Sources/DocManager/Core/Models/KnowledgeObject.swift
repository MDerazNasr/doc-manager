import Foundation
import SwiftData

@Model
final class KnowledgeObject {
    @Attribute(.unique) var id: UUID
    var title: String
    var detail: String
    var kindRawValue: String
    var sourceURL: URL?
    var localFilePath: String?
    var summary: String
    var extractedText: String
    var textExtractionStatusRawValue: String
    var pageCount: Int
    var readingStatusRawValue: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \DocumentPageText.knowledgeObject)
    var extractedPages: [DocumentPageText]

    @Relationship(deleteRule: .cascade, inverse: \ResearchNote.knowledgeObject)
    var notes: [ResearchNote]

    @Relationship(deleteRule: .cascade, inverse: \Annotation.knowledgeObject)
    var annotations: [Annotation]

    @Relationship(inverse: \Tag.knowledgeObjects)
    var tags: [Tag]

    @Relationship(inverse: \KnowledgeCollection.knowledgeObjects)
    var collections: [KnowledgeCollection]

    init(
        id: UUID = UUID(),
        title: String,
        detail: String,
        kind: KnowledgeObjectKind,
        sourceURL: URL? = nil,
        localFilePath: String? = nil,
        summary: String = "",
        extractedText: String = "",
        textExtractionStatus: TextExtractionStatus = .notStarted,
        pageCount: Int = 0,
        readingStatus: ReadingStatus = .unread,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        extractedPages: [DocumentPageText] = [],
        notes: [ResearchNote] = [],
        annotations: [Annotation] = [],
        tags: [Tag] = [],
        collections: [KnowledgeCollection] = []
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.kindRawValue = kind.rawValue
        self.sourceURL = sourceURL
        self.localFilePath = localFilePath
        self.summary = summary
        self.extractedText = extractedText
        self.textExtractionStatusRawValue = textExtractionStatus.rawValue
        self.pageCount = pageCount
        self.readingStatusRawValue = readingStatus.rawValue
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.extractedPages = extractedPages
        self.notes = notes
        self.annotations = annotations
        self.tags = tags
        self.collections = collections
    }

    var kind: KnowledgeObjectKind {
        KnowledgeObjectKind(rawValue: kindRawValue) ?? .paper
    }

    var readingStatus: ReadingStatus {
        get {
            ReadingStatus(rawValue: readingStatusRawValue) ?? .unread
        }
        set {
            readingStatusRawValue = newValue.rawValue
            updatedAt = .now
        }
    }

    var textExtractionStatus: TextExtractionStatus {
        get {
            TextExtractionStatus(rawValue: textExtractionStatusRawValue) ?? .notStarted
        }
        set {
            textExtractionStatusRawValue = newValue.rawValue
            updatedAt = .now
        }
    }

    var hasLocalPDF: Bool {
        guard let localFilePath else {
            return false
        }

        return URL(fileURLWithPath: localFilePath).pathExtension.lowercased() == "pdf"
    }
}

enum KnowledgeObjectKind: String, Codable, CaseIterable {
    case paper = "Paper"
    case article = "Article"
    case transcript = "Transcript"
    case note = "Note"
    case video = "Video"
    case audio = "Audio"
}

enum ReadingStatus: String, Codable, CaseIterable {
    case unread = "Unread"
    case reading = "Reading"
    case annotated = "Annotated"
    case archived = "Archived"
}

enum TextExtractionStatus: String, Codable, CaseIterable {
    case notStarted = "Not started"
    case processing = "Processing"
    case completed = "Completed"
    case failed = "Failed"
}

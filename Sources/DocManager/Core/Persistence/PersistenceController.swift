import Foundation
import SwiftData

enum PersistenceController {
    static let shared: ModelContainer = {
        let schema = Schema([
            KnowledgeObject.self,
            KnowledgeCollection.self,
            Tag.self,
            ResearchNote.self,
            Annotation.self,
            DocumentPageText.self,
            ImportRecord.self
        ])

        let storeURL = try! AppSupportPaths.fileURL(
            currentName: "Marginalia.store",
            legacyName: "DocManager.store"
        )
        let configuration = ModelConfiguration(schema: schema, url: storeURL)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            resetStore(at: storeURL)

            do {
                return try ModelContainer(for: schema, configurations: [configuration])
            } catch {
                fatalError("Failed to create SwiftData container: \(error)")
            }
        }
    }()

    private static var storeDirectory: URL {
        try! AppSupportPaths.appDirectory()
    }

    private static func resetStore(at storeURL: URL) {
        let fileManager = FileManager.default
        let relatedURLs = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-shm"),
            URL(fileURLWithPath: storeURL.path + "-wal")
        ]

        for url in relatedURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }
}

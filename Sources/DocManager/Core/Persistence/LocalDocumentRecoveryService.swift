import Foundation
import PDFKit
import SwiftData

@MainActor
enum LocalDocumentRecoveryService {
    static func recoverMissingPDFRecords(
        existingObjects: [KnowledgeObject],
        modelContext: ModelContext
    ) -> Int {
        guard let documentURLs = try? pdfURLsInStorage() else {
            return 0
        }

        let knownPaths = Set(existingObjects.compactMap(\.localFilePath))
        var recoveredCount = 0

        for url in documentURLs where !knownPaths.contains(url.path) {
            let document = PDFDocument(url: url)
            let pageCount = document?.pageCount ?? 0
            let title = nonEmptyString(document?.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)
                ?? url.deletingPathExtension().lastPathComponent

            let detail = pageCount > 0 ? "PDF · \(pageCount) pages" : "PDF"
            let object = KnowledgeObject(
                title: title,
                detail: detail,
                kind: .paper,
                localFilePath: url.path,
                summary: "Recovered from local document storage.",
                pageCount: pageCount,
                readingStatus: .reading
            )

            modelContext.insert(object)
            PDFTextExtractionService.extractText(from: url, into: object, modelContext: modelContext)
            recoveredCount += 1
        }

        if recoveredCount > 0 {
            try? modelContext.save()
        }

        return recoveredCount
    }

    private static func pdfURLsInStorage() throws -> [URL] {
        let directory = try DocumentStorageService.documentsDirectory
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }

        return enumerator.compactMap { item in
            guard let url = item as? URL,
                  url.pathExtension.lowercased() == "pdf" else {
                return nil
            }

            return url
        }
    }

    private static func nonEmptyString(_ value: String?) -> String? {
        guard let trimmedValue = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmedValue.isEmpty else {
            return nil
        }

        return trimmedValue
    }
}

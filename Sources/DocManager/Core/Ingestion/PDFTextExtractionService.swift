import Foundation
import PDFKit
import SwiftData

@MainActor
enum PDFTextExtractionService {
    static func extractMissingText(in objects: [KnowledgeObject], modelContext: ModelContext) -> Int {
        var extractionCount = 0

        for object in objects where object.hasLocalPDF && object.extractedText.isEmpty {
            extractText(from: object, modelContext: modelContext)
            extractionCount += 1
        }

        guard extractionCount > 0 else {
            return 0
        }

        do {
            try modelContext.save()
        } catch {
            // The caller surfaces user-facing status; failed saves leave records dirty for SwiftData retry.
        }

        return extractionCount
    }

    static func extractText(from object: KnowledgeObject, modelContext: ModelContext) {
        guard let localFilePath = object.localFilePath else {
            object.textExtractionStatus = .failed
            object.summary = "Text extraction failed because this object does not have a local file."
            return
        }

        extractText(from: URL(fileURLWithPath: localFilePath), into: object, modelContext: modelContext)
    }

    static func extractText(from url: URL, into object: KnowledgeObject, modelContext: ModelContext) {
        object.textExtractionStatus = .processing

        guard let document = PDFDocument(url: url) else {
            object.textExtractionStatus = .failed
            object.summary = "Text extraction failed because the PDF could not be opened."
            return
        }

        for page in object.extractedPages {
            modelContext.delete(page)
        }
        object.extractedPages.removeAll()

        var pages: [DocumentPageText] = []
        var fullTextChunks: [String] = []

        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else {
                continue
            }

            let pageText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !pageText.isEmpty else {
                continue
            }

            let pageModel = DocumentPageText(
                pageIndex: pageIndex,
                text: pageText,
                knowledgeObject: object
            )
            modelContext.insert(pageModel)
            pages.append(pageModel)
            fullTextChunks.append(pageText)
        }

        object.pageCount = document.pageCount
        object.extractedPages = pages
        object.extractedText = fullTextChunks.joined(separator: "\n\n")
        object.textExtractionStatus = .completed

        if object.summary.isEmpty || object.summary.hasPrefix("Imported local PDF.") {
            object.summary = "Extracted \(object.extractedText.count) characters from \(pages.count) text-bearing pages."
        }
    }
}

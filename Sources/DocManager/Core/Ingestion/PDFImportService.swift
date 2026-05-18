import AppKit
import Foundation
import PDFKit
import SwiftData

@MainActor
enum PDFImportService {
    static func importPDFs(modelContext: ModelContext, appState: AppState) {
        let panel = NSOpenPanel()
        panel.title = "Import PDFs"
        panel.prompt = "Import"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.pdf]

        guard panel.runModal() == .OK else {
            appState.statusMessage = "PDF import cancelled"
            return
        }

        importPDFs(from: panel.urls, modelContext: modelContext, appState: appState)
    }

    static func importPDFs(from urls: [URL], modelContext: ModelContext, appState: AppState) {
        guard !urls.isEmpty else {
            appState.statusMessage = "No PDFs selected"
            return
        }

        var importedObjects: [KnowledgeObject] = []
        var failureCount = 0
        var diagnostics: [String] = []

        for sourceURL in urls {
            guard sourceURL.pathExtension.lowercased() == "pdf" else {
                failureCount += 1
                diagnostics.append("Skipped non-PDF: \(sourceURL.lastPathComponent)")
                continue
            }

            let importRecord = ImportRecord(source: sourceURL.path, status: .processing)
            modelContext.insert(importRecord)

            do {
                let objectID = UUID()
                let storedURL = try DocumentStorageService.copyIntoStorage(
                    sourceURL: sourceURL,
                    objectID: objectID
                )
                diagnostics.append("Copied \(sourceURL.lastPathComponent) -> \(storedURL.path)")

                let metadata = extractMetadata(from: storedURL)
                let object = KnowledgeObject(
                    id: objectID,
                    title: metadata.title,
                    detail: metadata.detail,
                    kind: .paper,
                    sourceURL: sourceURL,
                    localFilePath: storedURL.path,
                    summary: metadata.summary,
                    pageCount: metadata.pageCount,
                    readingStatus: .reading
                )

                modelContext.insert(object)
                PDFTextExtractionService.extractText(from: storedURL, into: object, modelContext: modelContext)
                diagnostics.append("Created record \(object.title) · exists=\(FileManager.default.fileExists(atPath: storedURL.path)) · chars=\(object.extractedText.count)")

                importRecord.status = .completed
                importRecord.completedAt = .now
                importRecord.knowledgeObject = object

                importedObjects.append(object)
            } catch {
                importRecord.status = .failed
                importRecord.errorMessage = error.localizedDescription
                failureCount += 1
                diagnostics.append("Failed \(sourceURL.lastPathComponent): \(error.localizedDescription)")
            }
        }

        do {
            try modelContext.save()
        } catch {
            appState.statusMessage = "Imported PDFs, but failed to save: \(error.localizedDescription)"
            return
        }

        if let firstObject = importedObjects.first {
            appState.openInReader(firstObject)
            appState.selectedKnowledgeObjectID = firstObject.id
        }

        appState.lastImportDiagnostic = diagnostics.joined(separator: "\n")
        DocumentMetadataEnrichmentService.enrichImportedObjects(
            importedObjects,
            modelContext: modelContext,
            appState: appState
        )

        switch (importedObjects.count, failureCount) {
        case (0, 0):
            appState.statusMessage = "No PDFs imported"
        case (0, _):
            appState.statusMessage = "PDF import failed for \(failureCount) file\(failureCount == 1 ? "" : "s")"
        case (_, 0):
            appState.statusMessage = importedObjects.count == 1
                ? "Imported 1 PDF. Generating AI metadata..."
                : "Imported \(importedObjects.count) PDFs. Generating AI metadata..."
        default:
            appState.statusMessage = "Imported \(importedObjects.count), failed \(failureCount)"
        }
    }

    private static func extractMetadata(from url: URL) -> PDFMetadata {
        let document = PDFDocument(url: url)
        let title = nonEmptyString(document?.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let author = nonEmptyString(document?.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String)
        let pageCount = document?.pageCount ?? 0

        let detailParts = [
            "PDF",
            author,
            pageCount > 0 ? "\(pageCount) pages" : nil
        ].compactMap { $0 }

        let summary = "Imported local PDF. Generating AI metadata..."

        return PDFMetadata(
            title: title,
            detail: detailParts.joined(separator: " · "),
            summary: summary,
            pageCount: pageCount
        )
    }

    private static func nonEmptyString(_ value: String?) -> String? {
        guard let trimmedValue = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmedValue.isEmpty else {
            return nil
        }

        return trimmedValue
    }
}

private struct PDFMetadata {
    let title: String
    let detail: String
    let summary: String
    let pageCount: Int
}

import AppKit
import Foundation
import PDFKit
import SwiftData

@MainActor
enum LinkImportService {
    static func importLink(modelContext: ModelContext, appState: AppState) {
        let alert = NSAlert()
        alert.messageText = "Import Link"
        alert.informativeText = "Paste a PDF, article, DOI, or arXiv link."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Import")
        alert.addButton(withTitle: "Cancel")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 420, height: 24))
        textField.placeholderString = "https://..."
        alert.accessoryView = textField

        guard alert.runModal() == .alertFirstButtonReturn else {
            appState.statusMessage = "Link import cancelled"
            return
        }

        importLink(
            from: textField.stringValue,
            modelContext: modelContext,
            appState: appState
        )
    }

    static func importLink(
        from rawValue: String,
        modelContext: ModelContext,
        appState: AppState
    ) {
        guard let sourceURL = normalizedURL(from: rawValue) else {
            appState.statusMessage = "Enter a valid URL"
            return
        }

        appState.statusMessage = "Importing link..."

        Task { @MainActor in
            await performImport(
                sourceURL: sourceURL,
                modelContext: modelContext,
                appState: appState
            )
        }
    }

    private static func performImport(
        sourceURL: URL,
        modelContext: ModelContext,
        appState: AppState
    ) async {
        let importRecord = ImportRecord(source: sourceURL.absoluteString, status: .processing)
        modelContext.insert(importRecord)

        do {
            let remoteDocument = try await fetchRemoteDocument(from: sourceURL)
            let object = try createKnowledgeObject(
                from: remoteDocument,
                originalSourceURL: sourceURL,
                modelContext: modelContext
            )
            importRecord.status = .completed
            importRecord.completedAt = .now
            importRecord.knowledgeObject = object

            try modelContext.save()

            appState.openInReader(object)
            appState.lastImportDiagnostic = "Imported \(sourceURL.absoluteString) -> \(object.title)"
            appState.statusMessage = "Imported link. Generating AI metadata..."
            DocumentMetadataEnrichmentService.enrichImportedObjects(
                [object],
                modelContext: modelContext,
                appState: appState
            )
        } catch {
            importRecord.status = .failed
            importRecord.errorMessage = error.localizedDescription
            try? modelContext.save()
            appState.lastImportDiagnostic = "Failed link import \(sourceURL.absoluteString): \(error.localizedDescription)"
            appState.statusMessage = "Link import failed: \(error.localizedDescription)"
        }
    }

    private static func createKnowledgeObject(
        from remoteDocument: RemoteDocument,
        originalSourceURL: URL,
        modelContext: ModelContext
    ) throws -> KnowledgeObject {
        switch remoteDocument {
        case .pdf(let pdf):
            let objectID = UUID()
            let fileURL = try DocumentStorageService.writeIntoStorage(
                data: pdf.data,
                fileName: pdf.fileName,
                objectID: objectID
            )
            let metadata = pdfMetadata(from: fileURL)
            let object = KnowledgeObject(
                id: objectID,
                title: metadata.title,
                detail: metadata.detail,
                kind: .paper,
                sourceURL: originalSourceURL,
                localFilePath: fileURL.path,
                summary: metadata.summary,
                pageCount: metadata.pageCount,
                readingStatus: .reading
            )
            modelContext.insert(object)
            PDFTextExtractionService.extractText(from: fileURL, into: object, modelContext: modelContext)
            return object

        case .article(let article):
            let host = originalSourceURL.host?.replacingOccurrences(of: "www.", with: "") ?? "Web"
            var compactDetailParts: [String] = [KnowledgeObjectKind.article.rawValue]
            if let author = article.author?.trimmingCharacters(in: .whitespacesAndNewlines),
               !author.isEmpty {
                compactDetailParts.append(author)
            }
            if !host.isEmpty {
                compactDetailParts.append(host)
            }

            let summary = article.description.isEmpty
                ? "Imported article. Generating AI metadata..."
                : article.description

            let object = KnowledgeObject(
                title: article.title,
                detail: compactDetailParts.joined(separator: " · "),
                kind: .article,
                sourceURL: originalSourceURL,
                summary: summary,
                extractedText: article.text,
                textExtractionStatus: article.text.isEmpty ? .failed : .completed,
                pageCount: article.text.isEmpty ? 0 : 1,
                readingStatus: .reading
            )
            modelContext.insert(object)
            if !article.text.isEmpty {
                let page = DocumentPageText(
                    pageIndex: 0,
                    text: article.text,
                    knowledgeObject: object
                )
                modelContext.insert(page)
                object.extractedPages = [page]
            }
            return object
        }
    }

    private static func fetchRemoteDocument(from sourceURL: URL) async throws -> RemoteDocument {
        let resolvedURL = resolvedFetchURL(from: sourceURL)
        var request = URLRequest(url: resolvedURL)
        request.timeoutInterval = 90
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Marginalia/1.0",
            forHTTPHeaderField: "User-Agent"
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw LinkImportError.requestFailed
        }

        let mimeType = httpResponse.mimeType?.lowercased() ?? ""
        if mimeType.contains("pdf") || resolvedURL.pathExtension.lowercased() == "pdf" {
            let fileName = preferredFileName(
                response: httpResponse,
                fallbackURL: resolvedURL,
                defaultBaseName: sourceURL.host ?? "document"
            )
            return .pdf(PDFPayload(data: data, fileName: fileName))
        }

        guard let html = decodedString(data: data, response: httpResponse) else {
            throw LinkImportError.unreadableContent
        }

        let article = parseArticle(from: html, sourceURL: sourceURL)
        if article.text.isEmpty {
            throw LinkImportError.unreadableContent
        }

        return .article(article)
    }

    private static func normalizedURL(from rawValue: String) -> URL? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        if let url = URL(string: trimmed), url.scheme != nil {
            return url
        }

        return URL(string: "https://\(trimmed)")
    }

    private static func resolvedFetchURL(from sourceURL: URL) -> URL {
        guard sourceURL.host?.contains("arxiv.org") == true else {
            return sourceURL
        }

        if sourceURL.path.contains("/abs/") {
            let pdfPath = sourceURL.path.replacingOccurrences(of: "/abs/", with: "/pdf/") + ".pdf"
            var components = URLComponents(url: sourceURL, resolvingAgainstBaseURL: false)
            components?.path = pdfPath
            components?.query = nil
            return components?.url ?? sourceURL
        }

        return sourceURL
    }

    private static func preferredFileName(
        response: HTTPURLResponse,
        fallbackURL: URL,
        defaultBaseName: String
    ) -> String {
        if let disposition = response.value(forHTTPHeaderField: "Content-Disposition"),
           let range = disposition.range(of: "filename=") {
            let rawFileName = disposition[range.upperBound...]
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let candidate = String(rawFileName)
            if !candidate.isEmpty {
                return candidate
            }
        }

        let fallbackName = fallbackURL.lastPathComponent
        if !fallbackName.isEmpty {
            return fallbackName.hasSuffix(".pdf") ? fallbackName : "\(fallbackName).pdf"
        }

        return "\(defaultBaseName).pdf"
    }

    private static func decodedString(
        data: Data,
        response: HTTPURLResponse
    ) -> String? {
        if let text = String(data: data, encoding: .utf8), !text.isEmpty {
            return text
        }

        let encodingName = response.textEncodingName?.lowercased() ?? ""
        if encodingName.contains("iso-8859-1") || encodingName.contains("latin1") {
            return String(data: data, encoding: .isoLatin1)
        }

        return String(data: data, encoding: .windowsCP1252)
    }

    private static func parseArticle(
        from html: String,
        sourceURL: URL
    ) -> ImportedArticle {
        let title = firstMatch(
            pattern: #"<title[^>]*>(.*?)</title>"#,
            in: html
        ) ?? sourceURL.lastPathComponent
        let description = firstMatch(
            pattern: #"<meta[^>]+(?:name|property)=["'](?:description|og:description|twitter:description)["'][^>]+content=["'](.*?)["'][^>]*>"#,
            in: html
        ) ?? ""
        let author = firstMatch(
            pattern: #"<meta[^>]+(?:name|property)=["'](?:author|article:author|citation_author)["'][^>]+content=["'](.*?)["'][^>]*>"#,
            in: html
        )
        let bodyText = plainText(fromHTML: html)
        return ImportedArticle(
            title: cleanText(title),
            author: author.map(cleanText),
            description: cleanText(description),
            text: cleanText(bodyText)
        )
    }

    private static func plainText(fromHTML html: String) -> String {
        let cleanedHTML = html
            .replacingOccurrences(
                of: #"(?is)<script.*?</script>"#,
                with: " ",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: #"(?is)<style.*?</style>"#,
                with: " ",
                options: .regularExpression
            )

        if let data = cleanedHTML.data(using: .utf8),
           let attributed = try? NSAttributedString(
            data: data,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
           ) {
            return attributed.string
        }

        return cleanedHTML.replacingOccurrences(
            of: #"<[^>]+>"#,
            with: " ",
            options: .regularExpression
        )
    }

    private static func firstMatch(
        pattern: String,
        in text: String
    ) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return nil
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1,
              let matchRange = Range(match.range(at: 1), in: text) else {
            return nil
        }

        return String(text[matchRange])
    }

    private static func cleanText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func pdfMetadata(from url: URL) -> PDFImportMetadata {
        let document = PDFDocument(url: url)
        let title = nonEmptyString(document?.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let author = nonEmptyString(document?.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String)
        let pageCount = document?.pageCount ?? 0

        let detailParts = [
            KnowledgeObjectKind.paper.rawValue,
            author,
            pageCount > 0 ? "\(pageCount) pages" : nil
        ].compactMap { $0 }

        return PDFImportMetadata(
            title: title,
            detail: detailParts.joined(separator: " · "),
            summary: "Imported remote PDF. Generating AI metadata...",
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

private enum RemoteDocument {
    case pdf(PDFPayload)
    case article(ImportedArticle)
}

private struct PDFPayload {
    let data: Data
    let fileName: String
}

private struct ImportedArticle {
    let title: String
    let author: String?
    let description: String
    let text: String
}

private struct PDFImportMetadata {
    let title: String
    let detail: String
    let summary: String
    let pageCount: Int
}

enum LinkImportError: LocalizedError {
    case requestFailed
    case unreadableContent

    var errorDescription: String? {
        switch self {
        case .requestFailed:
            "The link could not be downloaded."
        case .unreadableContent:
            "The linked content could not be converted into readable text."
        }
    }
}

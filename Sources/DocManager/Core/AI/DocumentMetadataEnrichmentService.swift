import Foundation
import SwiftData

struct GeneratedDocumentMetadata: Decodable {
    let title: String
    let authors: [String]
    let tags: [String]
    let summary: String
    let category: String
}

@MainActor
enum DocumentMetadataEnrichmentService {
    static func enrichImportedObjects(
        _ objects: [KnowledgeObject],
        modelContext: ModelContext,
        appState: AppState
    ) {
        guard !objects.isEmpty else {
            return
        }

        Task { @MainActor in
            for object in objects {
                await enrich(object, modelContext: modelContext, appState: appState)
            }
        }
    }

    static func enrich(
        _ object: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) async {
        let sourceText = object.extractedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sourceText.isEmpty else {
            return
        }

        do {
            let metadata = try await AITextGenerationService.generateDocumentMetadata(
                titleHint: object.title,
                detailHint: object.detail,
                kind: object.kind,
                sourceURL: object.sourceURL,
                extractedText: sourceText
            )

            apply(metadata, to: object, modelContext: modelContext)
            try modelContext.save()
        } catch {
            if appState.lastImportDiagnostic.isEmpty {
                appState.lastImportDiagnostic = "AI metadata skipped: \(error.localizedDescription)"
            } else {
                appState.lastImportDiagnostic += "\nAI metadata skipped for \(object.title): \(error.localizedDescription)"
            }
        }
    }

    private static func apply(
        _ metadata: GeneratedDocumentMetadata,
        to object: KnowledgeObject,
        modelContext: ModelContext
    ) {
        let trimmedTitle = metadata.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            object.title = trimmedTitle
        }

        let trimmedSummary = metadata.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSummary.isEmpty {
            object.summary = trimmedSummary
        }

        object.detail = detailText(for: object, metadata: metadata)
        object.updatedAt = .now
        object.tags = resolvedTags(for: metadata, currentTags: object.tags, modelContext: modelContext)
    }

    private static func detailText(
        for object: KnowledgeObject,
        metadata: GeneratedDocumentMetadata
    ) -> String {
        let authorText = metadata.authors
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(2)
            .joined(separator: ", ")
        let host = object.sourceURL?.host?
            .replacingOccurrences(of: "www.", with: "")
        let category = metadata.category.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = [object.kind.rawValue]

        if !authorText.isEmpty {
            parts.append(authorText)
        }

        if object.pageCount > 0, object.hasLocalPDF {
            parts.append("\(object.pageCount) pages")
        }

        if let host, !host.isEmpty {
            parts.append(host)
        }

        if !category.isEmpty {
            parts.append(category)
        }

        return parts.joined(separator: " · ")
    }

    private static func resolvedTags(
        for metadata: GeneratedDocumentMetadata,
        currentTags: [Tag],
        modelContext: ModelContext
    ) -> [Tag] {
        let currentByName = Dictionary(uniqueKeysWithValues: currentTags.map { ($0.name.lowercased(), $0) })
        let tagNames = metadata.tags
            .map(sanitizedTagName)
            .filter { !$0.isEmpty }

        guard !tagNames.isEmpty else {
            return currentTags
        }

        let descriptor = FetchDescriptor<Tag>()
        let existingTags = (try? modelContext.fetch(descriptor)) ?? []
        var existingByName = Dictionary(uniqueKeysWithValues: existingTags.map { ($0.name.lowercased(), $0) })
        var resolved: [Tag] = []

        for tagName in tagNames {
            let key = tagName.lowercased()
            if let tag = currentByName[key] ?? existingByName[key] {
                resolved.append(tag)
                continue
            }

            let tag = Tag(name: tagName)
            modelContext.insert(tag)
            existingByName[key] = tag
            resolved.append(tag)
        }

        return resolved
    }

    private static func sanitizedTagName(_ rawValue: String) -> String {
        rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: " ")
    }
}

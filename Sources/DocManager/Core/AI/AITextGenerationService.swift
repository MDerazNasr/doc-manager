import Foundation

enum AITextGenerationService {
    static func generateDocumentMetadata(
        titleHint: String,
        detailHint: String,
        kind: KnowledgeObjectKind,
        sourceURL: URL?,
        extractedText: String
    ) async throws -> GeneratedDocumentMetadata {
        switch provider {
        case .ollama:
            return try await OllamaTextGenerationService.generateDocumentMetadata(
                titleHint: titleHint,
                detailHint: detailHint,
                kind: kind,
                sourceURL: sourceURL,
                extractedText: extractedText
            )
        case .openAI:
            return try await OpenAIResponsesTextService.generateDocumentMetadata(
                titleHint: titleHint,
                detailHint: detailHint,
                kind: kind,
                sourceURL: sourceURL,
                extractedText: extractedText
            )
        }
    }

    static func generateText(
        operation: AIGenerationOperation,
        documentTitle: String,
        selectionText: String,
        sourceAnchor: String
    ) async throws -> String {
        try await streamText(
            operation: operation,
            documentTitle: documentTitle,
            selectionText: selectionText,
            sourceAnchor: sourceAnchor
        ) { _ in }
    }

    static func streamText(
        operation: AIGenerationOperation,
        documentTitle: String,
        selectionText: String,
        sourceAnchor: String,
        onUpdate: @escaping @MainActor (String) -> Void
    ) async throws -> String {
        switch provider {
        case .ollama:
            return try await OllamaTextGenerationService.streamText(
                operation: operation,
                documentTitle: documentTitle,
                selectionText: selectionText,
                sourceAnchor: sourceAnchor,
                onUpdate: onUpdate
            )
        case .openAI:
            return try await OpenAIResponsesTextService.streamText(
                operation: operation,
                documentTitle: documentTitle,
                selectionText: selectionText,
                sourceAnchor: sourceAnchor,
                onUpdate: onUpdate
            )
        }
    }

    static func streamDocumentChatReply(
        documentTitle: String,
        pageContexts: [DocumentChatPageContext],
        conversation: [DocumentChatMessage],
        question: String,
        scope: DocumentChatScope,
        confidence: DocumentChatRetrievalConfidence,
        selectionContext: PDFSelectionContext?,
        attachments: [DocumentChatAttachment],
        onUpdate: @escaping @MainActor (String) -> Void
    ) async throws -> String {
        switch provider {
        case .ollama:
            return try await OllamaTextGenerationService.streamDocumentChatReply(
                documentTitle: documentTitle,
                pageContexts: pageContexts,
                conversation: conversation,
                question: question,
                scope: scope,
                confidence: confidence,
                selectionContext: selectionContext,
                attachments: attachments,
                onUpdate: onUpdate
            )
        case .openAI:
            return try await OpenAIResponsesTextService.streamDocumentChatReply(
                documentTitle: documentTitle,
                pageContexts: pageContexts,
                conversation: conversation,
                question: question,
                scope: scope,
                confidence: confidence,
                selectionContext: selectionContext,
                attachments: attachments,
                onUpdate: onUpdate
            )
        }
    }

    private static var provider: AIProvider {
        let rawValue = ProcessInfo.processInfo.environment["DOCMANAGER_AI_PROVIDER"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        return AIProvider(rawValue: rawValue ?? "") ?? .ollama
    }
}

private enum AIProvider: String {
    case ollama
    case openAI = "openai"
}

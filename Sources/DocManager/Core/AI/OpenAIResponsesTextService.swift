import Foundation

enum OpenAIResponsesTextService {
    static func generateDocumentMetadata(
        titleHint: String,
        detailHint: String,
        kind: KnowledgeObjectKind,
        sourceURL: URL?,
        extractedText: String
    ) async throws -> GeneratedDocumentMetadata {
        let apiKey = try apiKey()
        let url = URL(string: "https://api.openai.com/v1/responses")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload = ResponseRequest(
            model: ProcessInfo.processInfo.environment["OPENAI_MODEL"] ?? "gpt-5",
            reasoning: Reasoning(effort: "low"),
            instructions: """
            You generate ingestion metadata for a local-first research workspace.
            Return only valid JSON with this schema:
            {
              "title": "string",
              "authors": ["string"],
              "tags": ["string"],
              "summary": "string",
              "category": "string"
            }
            Keep tags short and concrete. Use 3 to 6 tags. Keep the summary to 2 to 4 sentences.
            """,
            input: """
            Kind: \(kind.rawValue)
            Source URL: \(sourceURL?.absoluteString ?? "None")
            Current title hint: \(titleHint)
            Current detail hint: \(detailHint)

            Extracted text excerpt:
            \(String(extractedText.prefix(12_000)))
            """
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OpenAIResponsesTextServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let apiError = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data)
            throw OpenAIResponsesTextServiceError.requestFailed(
                apiError?.error.message ?? "OpenAI request failed with status \(httpResponse.statusCode)"
            )
        }

        let decoded = try JSONDecoder().decode(ResponseEnvelope.self, from: data)
        let outputText = decoded.output_text?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? decoded.flattenedOutputText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !outputText.isEmpty else {
            throw OpenAIResponsesTextServiceError.emptyResponse
        }

        let normalized = extractJSONObject(from: outputText)
        guard let jsonData = normalized.data(using: .utf8) else {
            throw OpenAIResponsesTextServiceError.emptyResponse
        }

        do {
            return try JSONDecoder().decode(GeneratedDocumentMetadata.self, from: jsonData)
        } catch {
            throw OpenAIResponsesTextServiceError.requestFailed("AI metadata response was not valid JSON")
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
        let apiKey = try apiKey()
        let url = URL(string: "https://api.openai.com/v1/responses")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload = ResponseRequest(
            model: ProcessInfo.processInfo.environment["OPENAI_MODEL"] ?? "gpt-5",
            reasoning: Reasoning(effort: "low"),
            instructions: operation.instruction,
            input: """
            Document title: \(documentTitle)
            Source anchor: \(sourceAnchor)

            Selected text:
            \(selectionText)
            """
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OpenAIResponsesTextServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let apiError = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data)
            throw OpenAIResponsesTextServiceError.requestFailed(
                apiError?.error.message ?? "OpenAI request failed with status \(httpResponse.statusCode)"
            )
        }

        let decoded = try JSONDecoder().decode(ResponseEnvelope.self, from: data)
        let outputText = decoded.output_text?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? decoded.flattenedOutputText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !outputText.isEmpty else {
            throw OpenAIResponsesTextServiceError.emptyResponse
        }

        await onUpdate(outputText)
        return outputText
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
        let apiKey = try apiKey()
        let url = URL(string: "https://api.openai.com/v1/responses")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload = ResponseRequest(
            model: ProcessInfo.processInfo.environment["OPENAI_MODEL"] ?? "gpt-5",
            reasoning: Reasoning(effort: "low"),
            instructions: """
            \(AIGenerationOperation.askDocument.instruction)

            \(groundingGuidance(scope: scope, confidence: confidence))
            """,
            input: """
            Document title: \(documentTitle)
            Active scope: \(scope.rawValue)
            Retrieval confidence: \(confidence.level.rawValue)
            Confidence summary: \(confidence.summary)

            Conversation so far:
            \(conversationPrompt(from: conversation))

            User question:
            \(question)

            Selected passage:
            \(selectionContext.map { "Anchor: \($0.sourceAnchor)\n\($0.text)" } ?? "No specific passage selected.")

            Extra attachments:
            \(attachmentsPrompt(from: attachments))

            Document pages:
            \(pageContexts.map { "[p\($0.pageNumber)]\n\($0.text)" }.joined(separator: "\n\n"))
            """
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OpenAIResponsesTextServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let apiError = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data)
            throw OpenAIResponsesTextServiceError.requestFailed(
                apiError?.error.message ?? "OpenAI request failed with status \(httpResponse.statusCode)"
            )
        }

        let decoded = try JSONDecoder().decode(ResponseEnvelope.self, from: data)
        let outputText = decoded.output_text?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? decoded.flattenedOutputText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !outputText.isEmpty else {
            throw OpenAIResponsesTextServiceError.emptyResponse
        }

        await onUpdate(outputText)
        return outputText
    }

    private static func groundingGuidance(
        scope: DocumentChatScope,
        confidence: DocumentChatRetrievalConfidence
    ) -> String {
        switch confidence.level {
        case .high:
            return "Ground answers in the provided pages. Keep citations attached to substantive claims."
        case .medium:
            return """
            The retrieved evidence is partial for the active scope \(scope.rawValue).
            Be cautious. If evidence is incomplete, say it is only partially supported by the retrieved context.
            If useful, suggest trying a broader scope such as Whole Document.
            """
        case .low:
            return """
            The retrieved evidence is weak for the active scope \(scope.rawValue).
            Do not answer confidently unless the claim is directly supported by the provided pages.
            Prefer saying that the answer is not supported by the retrieved context.
            Explicitly suggest a broader retry scope when appropriate, especially Whole Document or Current Page.
            """
        }
    }

    private static func apiKey() throws -> String {
        if let envKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }

        let fileURL = try AppSupportPaths.fileURL(
            currentName: "openai_api_key.txt",
            legacyName: "openai_api_key.txt"
        )

        if let fileKey = try? String(contentsOf: fileURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           !fileKey.isEmpty {
            return fileKey
        }

        throw OpenAIResponsesTextServiceError.missingAPIKey
    }

    private static func extractJSONObject(from rawValue: String) -> String {
        guard let startIndex = rawValue.firstIndex(of: "{"),
              let endIndex = rawValue.lastIndex(of: "}") else {
            return rawValue
        }

        return String(rawValue[startIndex...endIndex])
    }

    private static func conversationPrompt(from conversation: [DocumentChatMessage]) -> String {
        guard !conversation.isEmpty else {
            return "No previous conversation."
        }

        return conversation.map { message in
            let visibleBody: String
            if message.role == .user {
                visibleBody = DocumentChatTranscript.question(inUserMessageBody: message.body)
            } else {
                visibleBody = DocumentChatTranscript.visibleBody(in: message.body)
            }

            let attachmentNames = message.role == .user
                ? DocumentChatTranscript.attachments(inUserMessageBody: message.body).map(\.displayName)
                : []
            let attachmentSuffix = attachmentNames.isEmpty ? "" : "\nAttachments: \(attachmentNames.joined(separator: ", "))"
            return "\(message.role.rawValue): \(visibleBody)\(attachmentSuffix)"
        }
        .joined(separator: "\n\n")
    }

    private static func attachmentsPrompt(from attachments: [DocumentChatAttachment]) -> String {
        guard !attachments.isEmpty else {
            return "No extra attachments."
        }

        return attachments.map { attachment in
            """
            [\(attachment.kindLabel)] \(attachment.displayName)
            \(attachment.extractedText.isEmpty ? "No extracted text available." : attachment.extractedText)
            """
        }
        .joined(separator: "\n\n")
    }
}

private struct ResponseRequest: Encodable {
    let model: String
    let reasoning: Reasoning
    let instructions: String
    let input: String
}

private struct Reasoning: Encodable {
    let effort: String
}

private struct ResponseEnvelope: Decodable {
    let output_text: String?
    let output: [OutputItem]?

    var flattenedOutputText: String {
        output?
            .flatMap { $0.content ?? [] }
            .compactMap(\.text)
            .joined(separator: "\n") ?? ""
    }
}

private struct OutputItem: Decodable {
    let content: [OutputContent]?
}

private struct OutputContent: Decodable {
    let text: String?
}

private struct APIErrorEnvelope: Decodable {
    let error: APIError
}

private struct APIError: Decodable {
    let message: String
}

enum OpenAIResponsesTextServiceError: LocalizedError {
    case missingAPIKey
    case invalidResponse
    case requestFailed(String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "Missing OpenAI API key. Set OPENAI_API_KEY or create ~/Library/Application Support/Marginalia/openai_api_key.txt"
        case .invalidResponse:
            "Received an invalid response from OpenAI"
        case .requestFailed(let message):
            message
        case .emptyResponse:
            "OpenAI returned an empty response"
        }
    }
}

import Foundation

enum OllamaTextGenerationService {
    static func generateDocumentMetadata(
        titleHint: String,
        detailHint: String,
        kind: KnowledgeObjectKind,
        sourceURL: URL?,
        extractedText: String
    ) async throws -> GeneratedDocumentMetadata {
        let response = try await stream(
            system: """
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
            prompt: """
            Kind: \(kind.rawValue)
            Source URL: \(sourceURL?.absoluteString ?? "None")
            Current title hint: \(titleHint)
            Current detail hint: \(detailHint)

            Extracted text excerpt:
            \(metadataExcerpt(from: extractedText))
            """,
            model: ProcessInfo.processInfo.environment["OLLAMA_MODEL"] ?? "llama3.2",
            onUpdate: { _ in }
        )

        return try decodeGeneratedDocumentMetadata(from: response)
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
        try await stream(
            system: operation.instruction,
            prompt: """
            Document title: \(documentTitle)
            Source anchor: \(sourceAnchor)

            Selected text:
            \(selectionText)
            """,
            model: ProcessInfo.processInfo.environment["OLLAMA_MODEL"] ?? "llama3.2",
            onUpdate: onUpdate
        )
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
        try await stream(
            system: """
            \(AIGenerationOperation.askDocument.instruction)

            \(groundingGuidance(scope: scope, confidence: confidence))
            """,
            prompt: """
            Document title: \(documentTitle)
            Active scope: \(scope.rawValue)
            Retrieval confidence: \(confidence.level.rawValue)
            Confidence summary: \(confidence.summary)

            Conversation so far:
            \(conversationPrompt(from: conversation))

            User question:
            \(question)

            Selected passage:
            \(selectionContextPrompt(selectionContext))

            Extra attachments:
            \(attachmentsPrompt(from: attachments))

            Document pages:
            \(pageContextPrompt(from: pageContexts))
            """,
            model: ProcessInfo.processInfo.environment["OLLAMA_MODEL"] ?? "llama3.2",
            onUpdate: onUpdate
        )
    }

    private static func stream(
        system: String,
        prompt: String,
        model: String,
        onUpdate: @escaping @MainActor (String) -> Void
    ) async throws -> String {
        let baseURLString = ProcessInfo.processInfo.environment["OLLAMA_BASE_URL"] ?? "http://127.0.0.1:11434"
        guard let url = URL(string: baseURLString)?.appending(path: "/api/generate") else {
            throw OllamaTextGenerationServiceError.invalidBaseURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = OllamaGenerateRequest(
            model: model,
            prompt: prompt,
            system: system,
            stream: true
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw OllamaTextGenerationServiceError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
            }

            let serverMessage = String(data: data, encoding: .utf8) ?? ""
            let message = friendlyErrorMessage(
                serverMessage: serverMessage,
                model: payload.model,
                statusCode: httpResponse.statusCode
            )
            throw OllamaTextGenerationServiceError.requestFailed(message)
        }

        var output = ""
        for try await line in bytes.lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedLine.isEmpty else {
                continue
            }

            let decoded = try JSONDecoder().decode(OllamaGenerateResponse.self, from: Data(trimmedLine.utf8))

            if let error = decoded.error, !error.isEmpty {
                throw OllamaTextGenerationServiceError.requestFailed(
                    friendlyErrorMessage(
                        serverMessage: error,
                        model: payload.model,
                        statusCode: httpResponse.statusCode
                    )
                )
            }

            if let chunk = decoded.response, !chunk.isEmpty {
                output += chunk
                await onUpdate(output)
            }
        }

        output = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !output.isEmpty else {
            throw OllamaTextGenerationServiceError.emptyResponse
        }

        return output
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

    private static func selectionContextPrompt(_ selectionContext: PDFSelectionContext?) -> String {
        guard let selectionContext else {
            return "No specific passage selected."
        }

        return """
        Anchor: \(selectionContext.sourceAnchor)
        \(selectionContext.text)
        """
    }

    private static func pageContextPrompt(from pageContexts: [DocumentChatPageContext]) -> String {
        pageContexts.map { context in
            """
            [p\(context.pageNumber)]
            \(context.text)
            """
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

    private static func friendlyErrorMessage(serverMessage: String, model: String, statusCode: Int) -> String {
        if serverMessage.contains("not found") && serverMessage.contains("model") {
            return "No local Ollama model named '\(model)' is installed. Run `ollama pull \(model)` and try again."
        }

        if !serverMessage.isEmpty {
            return "Ollama request failed: \(serverMessage)"
        }

        return "Ollama request failed with status \(statusCode)"
    }

    private static func metadataExcerpt(from text: String) -> String {
        String(text.prefix(12_000))
    }

    private static func decodeGeneratedDocumentMetadata(from rawValue: String) throws -> GeneratedDocumentMetadata {
        let normalized = extractJSONObject(from: rawValue)
        guard let data = normalized.data(using: .utf8) else {
            throw OllamaTextGenerationServiceError.emptyResponse
        }

        do {
            return try JSONDecoder().decode(GeneratedDocumentMetadata.self, from: data)
        } catch {
            throw OllamaTextGenerationServiceError.requestFailed("AI metadata response was not valid JSON.")
        }
    }

    private static func extractJSONObject(from rawValue: String) -> String {
        guard let startIndex = rawValue.firstIndex(of: "{"),
              let endIndex = rawValue.lastIndex(of: "}") else {
            return rawValue
        }

        return String(rawValue[startIndex...endIndex])
    }
}

private struct OllamaGenerateRequest: Encodable {
    let model: String
    let prompt: String
    let system: String
    let stream: Bool
}

private struct OllamaGenerateResponse: Decodable {
    let response: String?
    let done: Bool?
    let error: String?
}

enum OllamaTextGenerationServiceError: LocalizedError {
    case invalidBaseURL
    case invalidResponse
    case requestFailed(String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidBaseURL:
            "Invalid Ollama base URL"
        case .invalidResponse:
            "Received an invalid response from Ollama"
        case .requestFailed(let message):
            "Ollama request failed: \(message)"
        case .emptyResponse:
            "Ollama returned an empty response"
        }
    }
}

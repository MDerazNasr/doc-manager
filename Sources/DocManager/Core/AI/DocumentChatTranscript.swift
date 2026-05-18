import Foundation

enum DocumentChatRole: String {
    case user = "User"
    case assistant = "Assistant"
}

enum DocumentChatScope: String, CaseIterable, Codable, Equatable {
    case wholeDocument = "Whole Document"
    case currentPage = "Current Page"
    case selectionNearby = "Selection + Nearby"
}

struct DocumentChatAttachment: Identifiable, Codable, Equatable {
    let id: UUID
    let displayName: String
    let filePath: String
    let kindLabel: String
    let extractedText: String
}

struct DocumentChatMessage: Identifiable, Equatable {
    let id: Int
    let role: DocumentChatRole
    var body: String
}

struct DocumentChatPageContext: Codable, Equatable {
    let pageNumber: Int
    let text: String
}

struct DocumentChatCitation: Identifiable, Equatable {
    let id: String
    let pageNumber: Int

    init(pageNumber: Int) {
        self.id = "p\(pageNumber)"
        self.pageNumber = pageNumber
    }
}

enum DocumentChatConfidenceLevel: String, Codable, Equatable {
    case high
    case medium
    case low

    var warningText: String? {
        switch self {
        case .high:
            return nil
        case .medium:
            return "Moderate confidence: partial matching context was found."
        case .low:
            return "Low confidence: limited matching context was found."
        }
    }

    var isWeak: Bool {
        self != .high
    }
}

struct DocumentChatRetrievalConfidence: Codable, Equatable {
    let level: DocumentChatConfidenceLevel
    let summary: String
}

struct DocumentChatRetrievalStats: Codable, Equatable {
    let scope: DocumentChatScope
    let topScore: Int
    let chunksUsed: Int
    let pagesUsed: Int
}

private struct DocumentChatAssistantMetadata: Codable {
    let contexts: [DocumentChatPageContext]
    let confidence: DocumentChatRetrievalConfidence
    let stats: DocumentChatRetrievalStats?
}

private struct DocumentChatUserMetadata: Codable {
    let scope: DocumentChatScope
    let selectionContext: PDFSelectionContext?
    let attachments: [DocumentChatAttachment]
}

enum DocumentChatTranscript {
    private static let contextStartMarker = "\n\n[[docmanager_context]]\n"
    private static let contextEndMarker = "\n[[/docmanager_context]]"
    private static let userContextStartMarker = "\n\n[[docmanager_user_context]]\n"
    private static let userContextEndMarker = "\n[[/docmanager_user_context]]"

    static func messages(from markdown: String) -> [DocumentChatMessage] {
        let normalized = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else {
            return []
        }

        var parsed: [(role: DocumentChatRole, body: String)] = []
        var currentRole: DocumentChatRole?
        var currentLines: [String] = []

        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if let role = role(for: line) {
                flushCurrentMessage(role: currentRole, lines: currentLines, into: &parsed)
                currentRole = role
                currentLines = []
            } else {
                currentLines.append(line)
            }
        }

        flushCurrentMessage(role: currentRole, lines: currentLines, into: &parsed)

        return parsed.enumerated().map { index, item in
            DocumentChatMessage(
                id: index,
                role: item.role,
                body: item.body
            )
        }
    }

    static func markdown(from messages: [DocumentChatMessage]) -> String {
        messages.map { message in
            """
            ### \(message.role.rawValue)
            \(message.body.trimmingCharacters(in: .whitespacesAndNewlines))
            """
        }
        .joined(separator: "\n\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func replacingLastAssistantMessage(in markdown: String, with body: String) -> String {
        var messages = messages(from: markdown)
        guard let lastAssistantIndex = messages.lastIndex(where: { $0.role == .assistant }) else {
            return markdown
        }

        messages[lastAssistantIndex].body = body
        return self.markdown(from: messages)
    }

    static func assistantBody(
        answer: String,
        contexts: [DocumentChatPageContext],
        confidence: DocumentChatRetrievalConfidence,
        stats: DocumentChatRetrievalStats
    ) -> String {
        let trimmedAnswer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let metadata = DocumentChatAssistantMetadata(
            contexts: contexts,
            confidence: confidence,
            stats: stats
        )
        guard (!contexts.isEmpty || confidence.level != .high),
              let data = try? JSONEncoder().encode(metadata),
              !data.isEmpty else {
            return trimmedAnswer
        }

        let encoded = data.base64EncodedString()
        return "\(trimmedAnswer)\(contextStartMarker)\(encoded)\(contextEndMarker)"
    }

    static func visibleBody(in rawBody: String) -> String {
        guard let range = rawBody.range(of: contextStartMarker) else {
            return rawBody.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return String(rawBody[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func retrievedContexts(in rawBody: String) -> [DocumentChatPageContext] {
        metadata(in: rawBody)?.contexts ?? legacyRetrievedContexts(in: rawBody)
    }

    static func retrievalConfidence(in rawBody: String) -> DocumentChatRetrievalConfidence? {
        metadata(in: rawBody)?.confidence
    }

    static func retrievalStats(in rawBody: String) -> DocumentChatRetrievalStats? {
        metadata(in: rawBody)?.stats
    }

    private static func metadata(in rawBody: String) -> DocumentChatAssistantMetadata? {
        guard let startRange = rawBody.range(of: contextStartMarker),
              let endRange = rawBody.range(of: contextEndMarker),
              startRange.upperBound <= endRange.lowerBound else {
            return nil
        }

        let encoded = String(rawBody[startRange.upperBound..<endRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: encoded),
              let metadata = try? JSONDecoder().decode(DocumentChatAssistantMetadata.self, from: data) else {
            return nil
        }

        return metadata
    }

    private static func legacyRetrievedContexts(in rawBody: String) -> [DocumentChatPageContext] {
        guard let startRange = rawBody.range(of: contextStartMarker),
              let endRange = rawBody.range(of: contextEndMarker),
              startRange.upperBound <= endRange.lowerBound else {
            return []
        }

        let encoded = String(rawBody[startRange.upperBound..<endRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: encoded),
              let contexts = try? JSONDecoder().decode([DocumentChatPageContext].self, from: data) else {
            return []
        }

        return contexts
    }

    static func citations(in body: String) -> [DocumentChatCitation] {
        let visibleBody = visibleBody(in: body)
        let pattern = #"\[p(\d+)\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }

        let nsBody = visibleBody as NSString
        let matches = regex.matches(in: visibleBody, range: NSRange(location: 0, length: nsBody.length))
        var seen: Set<Int> = []
        var citations: [DocumentChatCitation] = []

        for match in matches {
            guard match.numberOfRanges > 1 else {
                continue
            }

            let pageText = nsBody.substring(with: match.range(at: 1))
            guard let pageNumber = Int(pageText),
                  seen.insert(pageNumber).inserted else {
                continue
            }

            citations.append(DocumentChatCitation(pageNumber: pageNumber))
        }

        return citations
    }

    static func question(inUserMessageBody body: String) -> String {
        if let range = body.range(of: userContextStartMarker) {
            return String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let range = body.range(of: "\n\nScope: ") {
            return String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func scope(inUserMessageBody body: String) -> DocumentChatScope {
        if let metadata = userMetadata(in: body) {
            return metadata.scope
        }

        guard let range = body.range(of: "\n\nScope: ") else {
            return .wholeDocument
        }

        let tail = String(body[range.upperBound...])
        let firstLine = tail.components(separatedBy: .newlines).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return DocumentChatScope(rawValue: firstLine) ?? .wholeDocument
    }

    static func selectionContext(inUserMessageBody body: String) -> PDFSelectionContext? {
        if let metadata = userMetadata(in: body) {
            return metadata.selectionContext
        }

        guard let anchorRange = body.range(of: "\nSelection @ ") ?? body.range(of: "\n\nSelection @ ") else {
            return nil
        }

        let tail = String(body[anchorRange.upperBound...])
        let lines = tail.components(separatedBy: .newlines)
        guard let anchorLine = lines.first?.trimmingCharacters(in: .whitespacesAndNewlines),
              !anchorLine.isEmpty else {
            return nil
        }

        let selectionLines = lines.dropFirst().compactMap { line -> String? in
            guard line.hasPrefix("> ") else {
                return nil
            }

            return String(line.dropFirst(2))
        }

        let selectionText = selectionLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selectionText.isEmpty else {
            return nil
        }

        return PDFSelectionContext(text: selectionText, sourceAnchor: anchorLine)
    }

    static func attachments(inUserMessageBody body: String) -> [DocumentChatAttachment] {
        userMetadata(in: body)?.attachments ?? []
    }

    static func userBody(
        question: String,
        scope: DocumentChatScope,
        selectionContext: PDFSelectionContext?,
        attachments: [DocumentChatAttachment]
    ) -> String {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let metadata = DocumentChatUserMetadata(
            scope: scope,
            selectionContext: selectionContext,
            attachments: attachments
        )

        guard let data = try? JSONEncoder().encode(metadata) else {
            return trimmedQuestion
        }

        let encoded = data.base64EncodedString()
        return "\(trimmedQuestion)\(userContextStartMarker)\(encoded)\(userContextEndMarker)"
    }

    static func lastSelectionAnchor(in markdown: String) -> String? {
        messages(from: markdown)
            .reversed()
            .lazy
            .compactMap { message in
                selectionContext(inUserMessageBody: message.body)?.sourceAnchor
            }
            .first
    }

    private static func role(for line: String) -> DocumentChatRole? {
        switch line.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "### User":
            return .user
        case "### Assistant":
            return .assistant
        default:
            return nil
        }
    }

    private static func userMetadata(in rawBody: String) -> DocumentChatUserMetadata? {
        guard let startRange = rawBody.range(of: userContextStartMarker),
              let endRange = rawBody.range(of: userContextEndMarker),
              startRange.upperBound <= endRange.lowerBound else {
            return nil
        }

        let encoded = String(rawBody[startRange.upperBound..<endRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: encoded),
              let metadata = try? JSONDecoder().decode(DocumentChatUserMetadata.self, from: data) else {
            return nil
        }

        return metadata
    }

    private static func flushCurrentMessage(
        role: DocumentChatRole?,
        lines: [String],
        into parsed: inout [(role: DocumentChatRole, body: String)]
    ) {
        guard let role else {
            return
        }

        parsed.append(
            (
                role: role,
                body: lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        )
    }
}

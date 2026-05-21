import Foundation
import SwiftData

@MainActor
enum DocumentChatCoordinator {
    static func openTab(
        for knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let note = latestChatNote(for: knowledgeObject, modelContext: modelContext)
        appState.openInReader(knowledgeObject)
        appState.openDocumentChatTab(for: note)
    }

    static func startNewChat(
        for knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let note = createChatNote(for: knowledgeObject, modelContext: modelContext)
        do {
            try modelContext.save()
            appState.openInReader(knowledgeObject)
            appState.openDocumentChatTab(for: note)
            appState.statusMessage = "Started a new chat"
        } catch {
            appState.statusMessage = "Failed to start chat: \(error.localizedDescription)"
        }
    }

    static func send(
        question: String,
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState,
        scope: DocumentChatScope = .wholeDocument,
        selectionContext: PDFSelectionContext? = nil,
        attachments: [DocumentChatAttachment] = []
    ) {
        send(
            question: question,
            note: note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState,
            appendQuestion: true,
            scope: .wholeDocument,
            selectionContext: selectionContext,
            attachments: attachments
        )
    }

    static func sendAboutSelection(
        _ selection: PDFSelectionContext,
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        send(
            question: "What does this selected passage mean in the context of the document?",
            note: note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState,
            appendQuestion: true,
            scope: .wholeDocument,
            selectionContext: selection
        )
    }

    static func regenerateLastAnswer(
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState,
        scopeOverride: DocumentChatScope? = nil
    ) {
        let messages = DocumentChatTranscript.messages(from: note.markdown)
        guard let lastUserMessage = messages.last(where: { $0.role == .user }) else {
            appState.statusMessage = "No previous question to regenerate"
            return
        }

        send(
            question: DocumentChatTranscript.question(inUserMessageBody: lastUserMessage.body),
            note: note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState,
            appendQuestion: false,
            scope: scopeOverride ?? .wholeDocument,
            selectionContext: DocumentChatTranscript.selectionContext(inUserMessageBody: lastUserMessage.body),
            attachments: DocumentChatTranscript.attachments(inUserMessageBody: lastUserMessage.body)
        )
    }

    static func retryBroader(
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let messages = DocumentChatTranscript.messages(from: note.markdown)
        guard let lastUserMessage = messages.last(where: { $0.role == .user }) else {
            appState.statusMessage = "No previous question to retry"
            return
        }

        let currentScope = DocumentChatTranscript.scope(inUserMessageBody: lastUserMessage.body)
        guard let broaderScope = nextBroaderScope(after: currentScope) else {
            appState.statusMessage = "Already using the broadest scope"
            return
        }

        send(
            question: DocumentChatTranscript.question(inUserMessageBody: lastUserMessage.body),
            note: note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState,
            appendQuestion: true,
            scope: broaderScope,
            selectionContext: DocumentChatTranscript.selectionContext(inUserMessageBody: lastUserMessage.body),
            attachments: DocumentChatTranscript.attachments(inUserMessageBody: lastUserMessage.body)
        )
    }

    static func pinAssistantMessage(
        _ message: DocumentChatMessage,
        anchorHint: String?,
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let documentNote = documentNote(for: knowledgeObject, modelContext: modelContext)
        let anchor = anchorForPinnedMessage(message, anchorHint: anchorHint, chatNote: note)
        let body = """
        ### Chat Answer
        \(DocumentChatTranscript.visibleBody(in: message.body).trimmingCharacters(in: .whitespacesAndNewlines))
        """

        DocumentNoteStorage.appendPlainSection(
            to: documentNote,
            anchor: anchor,
            body: body
        )
        documentNote.updatedAt = .now

        do {
            try modelContext.save()
            appState.upsertDocumentNoteWorkItem(
                title: documentNote.title,
                body: documentNote.markdown,
                sourceAnchor: anchor,
                relatedID: documentNote.id
            )
            appState.statusMessage = "Pinned answer to document note"
        } catch {
            appState.statusMessage = "Failed to pin answer: \(error.localizedDescription)"
        }
    }

    static func renameChat(
        _ note: ResearchNote,
        title: String,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            return
        }

        note.title = trimmedTitle
        note.updatedAt = .now
        refreshChatTab(note: note, appState: appState)

        do {
            try modelContext.save()
        } catch {
            appState.statusMessage = "Failed to rename chat: \(error.localizedDescription)"
        }
    }

    static func deleteChat(
        _ note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let remainingChats = chatNotes(for: knowledgeObject).filter { $0.id != note.id }

        if let tab = appState.selectionWorkItems.first(where: {
            $0.kind == .documentChat && $0.relatedID == note.id
        }) {
            appState.closeSelectionWorkItem(tab)
        }

        appState.clearDocumentChatComposerRequest(for: note.id)
        knowledgeObject.notes.removeAll { $0.id == note.id }
        modelContext.delete(note)

        do {
            try modelContext.save()
            if let nextChat = remainingChats.first {
                appState.openDocumentChatTab(for: nextChat)
            } else {
                appState.selectedSelectionWorkItemID = appState.selectionWorkItems.first?.id
                if appState.selectionWorkItems.isEmpty {
                    appState.hideReaderDetailPane()
                }
            }
            appState.statusMessage = "Deleted chat"
        } catch {
            appState.statusMessage = "Failed to delete chat: \(error.localizedDescription)"
        }
    }

    private static func send(
        question: String,
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState,
        appendQuestion: Bool,
        scope: DocumentChatScope = .wholeDocument,
        selectionContext: PDFSelectionContext? = nil,
        attachments: [DocumentChatAttachment] = []
    ) {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuestion.isEmpty else {
            return
        }

        let effectiveScope: DocumentChatScope = .wholeDocument

        if knowledgeObject.extractedText.isEmpty, knowledgeObject.hasLocalPDF {
            PDFTextExtractionService.extractText(from: knowledgeObject, modelContext: modelContext)
        }

        let existingMessages = DocumentChatTranscript.messages(from: note.markdown)
        let retrieval = relevantPageContexts(
            for: knowledgeObject,
            question: trimmedQuestion,
            conversation: existingMessages,
            scope: effectiveScope,
            currentPageNumber: appState.pdfCurrentPageNumber,
            selectionContext: selectionContext
        )
        guard !retrieval.contexts.isEmpty else {
            appState.statusMessage = "Extract text from this document before asking AI questions"
            return
        }
        refreshTitleIfNeeded(
            note: note,
            existingMessages: existingMessages,
            question: trimmedQuestion,
            selectionContext: selectionContext
        )
        var messages = existingMessages
        if appendQuestion {
            messages.append(
                DocumentChatMessage(
                    id: messages.count,
                    role: .user,
                    body: DocumentChatTranscript.userBody(
                        question: trimmedQuestion,
                        scope: effectiveScope,
                        selectionContext: selectionContext,
                        attachments: attachments
                    )
                )
            )
            messages.append(DocumentChatMessage(id: messages.count + 1, role: .assistant, body: ""))
        } else if let lastAssistantIndex = messages.lastIndex(where: { $0.role == .assistant }) {
            messages[lastAssistantIndex].body = ""
        } else {
            messages.append(DocumentChatMessage(id: messages.count, role: .assistant, body: ""))
        }
        note.markdown = DocumentChatTranscript.markdown(from: messages)
        note.updatedAt = .now
        refreshChatTab(note: note, appState: appState)

        do {
            try modelContext.save()
        } catch {
            appState.statusMessage = "Failed to save question: \(error.localizedDescription)"
            return
        }

        if retrieval.confidence.level == .low {
            let fallbackAnswer = lowConfidenceFallbackAnswer(
                scope: effectiveScope,
                confidence: retrieval.confidence
            )
            let storedAssistantBody = DocumentChatTranscript.assistantBody(
                answer: fallbackAnswer,
                contexts: retrieval.contexts,
                confidence: retrieval.confidence,
                stats: retrieval.stats
            )
            note.markdown = DocumentChatTranscript.replacingLastAssistantMessage(
                in: note.markdown,
                with: storedAssistantBody
            )
            note.updatedAt = .now
            refreshChatTab(note: note, appState: appState)

            do {
                try modelContext.save()
                appState.statusMessage = "Answer constrained by low retrieval confidence"
            } catch {
                appState.statusMessage = "Failed to save constrained answer: \(error.localizedDescription)"
            }
            return
        }

        let request = AIGenerationRequestContext(
            noteID: note.id,
            knowledgeObjectID: knowledgeObject.id,
            documentTitle: knowledgeObject.title,
            sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentChat(sessionID: note.id),
            selectionText: trimmedQuestion,
            operation: .askDocument
        )

        appState.beginAIGeneration(request)

        let conversation: [DocumentChatMessage]
        if appendQuestion {
            conversation = existingMessages
        } else if existingMessages.count >= 2 {
            conversation = Array(existingMessages.dropLast(2))
        } else {
            conversation = []
        }
        let task = Task {
            do {
                let response = try await AITextGenerationService.streamDocumentChatReply(
                    documentTitle: knowledgeObject.title,
                    pageContexts: retrieval.contexts,
                    conversation: conversation,
                    question: trimmedQuestion,
                    scope: effectiveScope,
                    confidence: retrieval.confidence,
                    selectionContext: selectionContext,
                    attachments: attachments
                ) { partialText in
                    note.markdown = DocumentChatTranscript.replacingLastAssistantMessage(
                        in: note.markdown,
                        with: partialText
                    )
                    note.updatedAt = .now
                    refreshChatTab(note: note, appState: appState)
                }
                try Task.checkCancellation()

                let storedAssistantBody = DocumentChatTranscript.assistantBody(
                    answer: response,
                    contexts: retrieval.contexts,
                    confidence: retrieval.confidence,
                    stats: retrieval.stats
                )
                note.markdown = DocumentChatTranscript.replacingLastAssistantMessage(
                    in: note.markdown,
                    with: storedAssistantBody
                )
                note.updatedAt = .now
                refreshChatTab(note: note, appState: appState)

                try modelContext.save()
                appState.finishAIGeneration(message: "Updated document chat")
            } catch is CancellationError {
                appState.cancelAIGeneration()
            } catch {
                appState.failAIGeneration(message: error.localizedDescription)
            }
        }

        appState.attachAIGenerationTask(task)
    }

    static func retry(
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let messages = DocumentChatTranscript.messages(from: note.markdown)
        guard let lastUserMessage = messages.last(where: { $0.role == .user }) else {
            return
        }

        send(
            question: DocumentChatTranscript.question(inUserMessageBody: lastUserMessage.body),
            note: note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState,
            appendQuestion: false,
            scope: .wholeDocument,
            selectionContext: DocumentChatTranscript.selectionContext(inUserMessageBody: lastUserMessage.body),
            attachments: DocumentChatTranscript.attachments(inUserMessageBody: lastUserMessage.body)
        )
    }

    static func latestChatNote(
        for knowledgeObject: KnowledgeObject,
        modelContext: ModelContext
    ) -> ResearchNote {
        if let existing = chatNotes(for: knowledgeObject).first {
            return existing
        }

        return createChatNote(for: knowledgeObject, modelContext: modelContext)
    }

    static func chatNotes(for knowledgeObject: KnowledgeObject) -> [ResearchNote] {
        knowledgeObject.notes
            .filter { NoteAnchorCodec.isDocumentChatAnchor($0.sourceAnchor) }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    static func previousChatNotes(
        for knowledgeObject: KnowledgeObject,
        excluding note: ResearchNote
    ) -> [ResearchNote] {
        chatNotes(for: knowledgeObject).filter { $0.id != note.id }
    }

    static func createChatNote(
        for knowledgeObject: KnowledgeObject,
        modelContext: ModelContext
    ) -> ResearchNote {
        let note = ResearchNote(
            title: "Ask Document",
            markdown: "",
            sourceAnchor: NoteAnchorCodec.documentChat(sessionID: UUID()),
            knowledgeObject: knowledgeObject
        )
        modelContext.insert(note)
        knowledgeObject.notes.append(note)
        return note
    }

    private static func refreshTitleIfNeeded(
        note: ResearchNote,
        existingMessages: [DocumentChatMessage],
        question: String,
        selectionContext: PDFSelectionContext?
    ) {
        guard existingMessages.isEmpty else {
            return
        }

        let seed = selectionContext?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? selectionContext?.text ?? question
            : question
        let trimmed = seed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        note.title = truncatedTitle(from: trimmed)
    }

    private static func truncatedTitle(from text: String) -> String {
        let normalized = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.count > 36 else {
            return normalized
        }

        let cutoff = normalized.index(normalized.startIndex, offsetBy: 36)
        return String(normalized[..<cutoff]).trimmingCharacters(in: .whitespacesAndNewlines) + "..."
    }

    private static func refreshChatTab(note: ResearchNote, appState: AppState) {
        let item = appState.addOrUpdateTabWorkItem(
            kind: .documentChat,
            title: note.title,
            body: note.markdown,
            sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentChat(sessionID: note.id),
            relatedID: note.id
        )
        appState.selectedSelectionWorkItemID = item.id
        appState.readerDetailVisible = true
        appState.rightZoneSection = nil
        appState.focusedZone = .right
    }

    private static func documentNote(
        for knowledgeObject: KnowledgeObject,
        modelContext: ModelContext
    ) -> ResearchNote {
        if let existing = knowledgeObject.notes.first(where: {
            $0.title == "Document Note" && $0.sourceAnchor == NoteAnchorCodec.documentNoteAnchor
        }) {
            return existing
        }

        let note = ResearchNote(
            title: "Document Note",
            markdown: "# Document Note\n",
            sourceAnchor: NoteAnchorCodec.documentNoteAnchor,
            knowledgeObject: knowledgeObject
        )
        modelContext.insert(note)
        knowledgeObject.notes.append(note)
        return note
    }

    private static func anchorForPinnedMessage(
        _ message: DocumentChatMessage,
        anchorHint: String?,
        chatNote: ResearchNote
    ) -> String {
        if let anchorHint, !anchorHint.isEmpty {
            return anchorHint
        }

        if let selectionAnchor = DocumentChatTranscript.lastSelectionAnchor(in: chatNote.markdown) {
            return selectionAnchor
        }

        if let firstCitation = DocumentChatTranscript.citations(in: message.body).first {
            return "page:\(firstCitation.pageNumber)"
        }

        return NoteAnchorCodec.documentNoteAnchor
    }

    private static func relevantPageContexts(
        for knowledgeObject: KnowledgeObject,
        question: String,
        conversation: [DocumentChatMessage],
        scope: DocumentChatScope,
        currentPageNumber: Int?,
        selectionContext: PDFSelectionContext?
    ) -> RetrievalOutcome {
        let pages = knowledgeObject.extractedPages.sorted { $0.pageIndex < $1.pageIndex }
        guard !pages.isEmpty else {
            return RetrievalOutcome(
                contexts: [],
                confidence: DocumentChatRetrievalConfidence(
                    level: .low,
                    summary: "No extracted text pages were available."
                ),
                stats: DocumentChatRetrievalStats(
                    scope: scope,
                    topScore: 0,
                    chunksUsed: 0,
                    pagesUsed: 0
                )
            )
        }

        let scopedPages: [DocumentPageText]
        switch scope {
        case .wholeDocument:
            scopedPages = pages
        case .currentPage:
            if let currentPageNumber {
                scopedPages = pages.filter { $0.pageIndex + 1 == currentPageNumber }
            } else {
                scopedPages = pages
            }
        case .selectionNearby:
            if let selectionPageNumber = pageNumber(from: selectionContext?.sourceAnchor) {
                scopedPages = pages.filter {
                    abs(($0.pageIndex + 1) - selectionPageNumber) <= 1
                }
            } else {
                scopedPages = pages
            }
        }

        guard !scopedPages.isEmpty else {
            return RetrievalOutcome(
                contexts: [],
                confidence: DocumentChatRetrievalConfidence(
                    level: .low,
                    summary: "The selected scope did not contain extracted text."
                ),
                stats: DocumentChatRetrievalStats(
                    scope: scope,
                    topScore: 0,
                    chunksUsed: 0,
                    pagesUsed: 0
                )
            )
        }

        let queryTokens = searchTokens(
            from: ([question] + conversation.suffix(4).map(\.body) + [selectionContext?.text ?? ""])
                .joined(separator: " ")
        )
        let selectionTokens = searchTokens(from: selectionContext?.text ?? "")
        let selectionPageNumber = pageNumber(from: selectionContext?.sourceAnchor)
        let chunks = scopedPages.flatMap { chunkedPage($0) }
        let scoredChunks = chunks.map { chunk in
            (
                chunk: chunk,
                score: score(
                    chunk.text,
                    queryTokens: queryTokens,
                    selectionTokens: selectionTokens,
                    pageNumber: chunk.pageNumber,
                    selectionPageNumber: selectionPageNumber
                )
            )
        }

        let maxCharacters = 24000
        let topChunks = scoredChunks
            .sorted(by: {
                if $0.score == $1.score {
                    if $0.chunk.pageNumber == $1.chunk.pageNumber {
                        return $0.chunk.chunkIndex < $1.chunk.chunkIndex
                    }

                    return $0.chunk.pageNumber < $1.chunk.pageNumber
                }

                return $0.score > $1.score
            })
            .prefix(6)
            .map(\.chunk)

        var selectedChunkIDs: Set<String> = []
        var selectedChunks: [RetrievalChunk] = []

        func include(_ chunk: RetrievalChunk) {
            guard selectedChunkIDs.insert(chunk.id).inserted else {
                return
            }

            selectedChunks.append(chunk)
        }

        for chunk in topChunks {
            include(chunk)

            if let previous = chunks.first(where: {
                $0.pageNumber == chunk.pageNumber && $0.chunkIndex == chunk.chunkIndex - 1
            }) {
                include(previous)
            }

            if let next = chunks.first(where: {
                $0.pageNumber == chunk.pageNumber && $0.chunkIndex == chunk.chunkIndex + 1
            }) {
                include(next)
            }
        }

        if selectedChunks.isEmpty, let fallbackChunk = chunks.first {
            selectedChunks = [fallbackChunk]
        }

        let pageTexts = Dictionary(grouping: selectedChunks.sorted(by: {
            if $0.pageNumber == $1.pageNumber {
                return $0.chunkIndex < $1.chunkIndex
            }

            return $0.pageNumber < $1.pageNumber
        }), by: \.pageNumber)
            .mapValues { chunks in
                chunks.map(\.text).joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }

        var collectedCharacters = 0
        var contexts: [DocumentChatPageContext] = []

        for pageNumber in pageTexts.keys.sorted() {
            guard let text = pageTexts[pageNumber], !text.isEmpty else {
                continue
            }

            let projected = collectedCharacters + text.count
            if !contexts.isEmpty && projected > maxCharacters {
                continue
            }

            contexts.append(
                DocumentChatPageContext(
                    pageNumber: pageNumber,
                    text: text
                )
            )
            collectedCharacters = projected
        }

        return RetrievalOutcome(
            contexts: contexts,
            confidence: retrievalConfidence(
                scopedPageCount: scopedPages.count,
                selectedChunkCount: selectedChunks.count,
                selectedPageCount: contexts.count,
                topScore: scoredChunks.map(\.score).max() ?? 0,
                scope: scope
            ),
            stats: DocumentChatRetrievalStats(
                scope: scope,
                topScore: scoredChunks.map(\.score).max() ?? 0,
                chunksUsed: selectedChunks.count,
                pagesUsed: contexts.count
            )
        )
    }

    private static func score(
        _ pageText: String,
        queryTokens: Set<String>,
        selectionTokens: Set<String>,
        pageNumber: Int,
        selectionPageNumber: Int?
    ) -> Int {
        guard !queryTokens.isEmpty else {
            return 1
        }

        let pageTokens = searchTokens(from: pageText)
        var total = pageTokens.intersection(queryTokens).count

        if !selectionTokens.isEmpty {
            total += pageTokens.intersection(selectionTokens).count * 2
        }

        if let selectionPageNumber {
            if pageNumber == selectionPageNumber {
                total += 6
            } else if abs(pageNumber - selectionPageNumber) == 1 {
                total += 3
            }
        }

        return total
    }

    private static func searchTokens(from text: String) -> Set<String> {
        Set(
            text.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 3 }
        )
    }

    private static func chunkedPage(_ page: DocumentPageText) -> [RetrievalChunk] {
        let paragraphs = page.text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !paragraphs.isEmpty else {
            return []
        }

        let targetChunkLength = 900
        var chunks: [RetrievalChunk] = []
        var buffer: [String] = []
        var bufferLength = 0
        var chunkIndex = 0

        func flushBuffer() {
            guard !buffer.isEmpty else {
                return
            }

            chunks.append(
                RetrievalChunk(
                    id: "\(page.id.uuidString)-\(chunkIndex)",
                    pageNumber: page.pageIndex + 1,
                    chunkIndex: chunkIndex,
                    text: buffer.joined(separator: "\n\n")
                )
            )
            chunkIndex += 1
            buffer = []
            bufferLength = 0
        }

        for paragraph in paragraphs {
            let paragraphLength = paragraph.count
            if bufferLength > 0 && bufferLength + paragraphLength > targetChunkLength {
                flushBuffer()
            }

            buffer.append(paragraph)
            bufferLength += paragraphLength
        }

        flushBuffer()
        return chunks
    }

    private static func pageNumber(from anchor: String?) -> Int? {
        guard let anchor else {
            return nil
        }

        if anchor.hasPrefix("page:") {
            let firstPart = anchor.split(separator: ";").first.map(String.init) ?? anchor
            return Int(firstPart.replacingOccurrences(of: "page:", with: ""))
        }

        if anchor.hasPrefix("pages:") {
            let pageText = anchor
                .replacingOccurrences(of: "pages:", with: "")
                .split(separator: ",")
                .first
                .map(String.init)
            return pageText.flatMap(Int.init)
        }

        return nil
    }

    private static func retrievalConfidence(
        scopedPageCount: Int,
        selectedChunkCount: Int,
        selectedPageCount: Int,
        topScore: Int,
        scope: DocumentChatScope
    ) -> DocumentChatRetrievalConfidence {
        if topScore <= 1 || selectedChunkCount <= 1 {
            return DocumentChatRetrievalConfidence(
                level: .low,
                summary: "Limited matching context was retrieved for \(scope.rawValue.lowercased())."
            )
        }

        if topScore <= 3 || selectedPageCount <= 1 || scopedPageCount <= 1 {
            return DocumentChatRetrievalConfidence(
                level: .medium,
                summary: "The answer uses a narrow slice of retrieved context."
            )
        }

        return DocumentChatRetrievalConfidence(
            level: .high,
            summary: "Retrieved context was sufficiently broad for this scope."
        )
    }

    private static func lowConfidenceFallbackAnswer(
        scope: DocumentChatScope,
        confidence: DocumentChatRetrievalConfidence
    ) -> String {
        let suggestions = broaderScopeSuggestions(for: scope)
        let suggestionText = suggestions.isEmpty
            ? ""
            : "\n\nTry a broader scope: \(suggestions.joined(separator: ", "))."

        return """
        This is not supported by the retrieved context.

        \(confidence.summary)\(suggestionText)
        """
    }

    private static func broaderScopeSuggestions(for scope: DocumentChatScope) -> [String] {
        switch scope {
        case .wholeDocument:
            []
        case .currentPage:
            [DocumentChatScope.wholeDocument.rawValue]
        case .selectionNearby:
            [DocumentChatScope.currentPage.rawValue, DocumentChatScope.wholeDocument.rawValue]
        }
    }

    static func nextBroaderScope(after scope: DocumentChatScope) -> DocumentChatScope? {
        switch scope {
        case .wholeDocument:
            nil
        case .currentPage:
            .wholeDocument
        case .selectionNearby:
            .currentPage
        }
    }
}

private struct RetrievalChunk: Equatable {
    let id: String
    let pageNumber: Int
    let chunkIndex: Int
    let text: String
}

private struct RetrievalOutcome: Equatable {
    let contexts: [DocumentChatPageContext]
    let confidence: DocumentChatRetrievalConfidence
    let stats: DocumentChatRetrievalStats
}

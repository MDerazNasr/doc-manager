import Foundation

@MainActor
extension AppState {
    func openSelectionWorkItem(markerNumber: Int) {
        guard let item = selectionWorkItems.first(where: { $0.markerNumber == markerNumber }) else {
            statusMessage = "No item for marker \(markerNumber)"
            return
        }

        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        rightZoneSection = nil
        rightZoneLauncherVisible = false
        focusZone(.right)
        statusMessage = "Opened \(item.title)"
    }

    func selectContextPanelTab() {
        selectedSelectionWorkItemID = nil
        readerDetailVisible = false
        statusMessage = "Opened context"
    }

    @discardableResult
    func addSelectionWorkItem(
        kind: SelectionWorkItemKind,
        title: String,
        body: String,
        sourceAnchor: String,
        relatedID: UUID? = nil
    ) -> SelectionWorkItem {
        selectionMarkerCounter += 1
        let item = SelectionWorkItem(
            kind: kind,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            markerNumber: selectionMarkerCounter,
            relatedID: relatedID
        )
        selectionWorkItems.insert(item, at: 0)
        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        return item
    }

    @discardableResult
    func addStickyNoteWorkItem(
        title: String,
        body: String,
        sourceAnchor: String,
        markerNumber: Int,
        relatedID: UUID
    ) -> SelectionWorkItem {
        selectionMarkerCounter = max(selectionMarkerCounter, markerNumber)
        let item = SelectionWorkItem(
            kind: .stickyNote,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            markerNumber: markerNumber,
            relatedID: relatedID
        )
        selectionWorkItems.insert(item, at: 0)
        return item
    }

    func updateSelectionWorkItem(
        kind: SelectionWorkItemKind,
        relatedID: UUID,
        title: String,
        body: String,
        sourceAnchor: String
    ) {
        guard let existingIndex = selectionWorkItems.firstIndex(where: {
            $0.kind == kind && $0.relatedID == relatedID
        }) else {
            return
        }

        selectionWorkItems[existingIndex].title = title
        selectionWorkItems[existingIndex].body = body
        selectionWorkItems[existingIndex].sourceAnchor = sourceAnchor
    }

    @discardableResult
    func upsertDocumentNoteWorkItem(
        title: String,
        body: String,
        sourceAnchor: String,
        relatedID: UUID
    ) -> SelectionWorkItem {
        if let existingIndex = selectionWorkItems.firstIndex(where: { $0.kind == .documentNote && $0.relatedID == relatedID }) {
            selectionWorkItems[existingIndex].title = title
            selectionWorkItems[existingIndex].body = body
            selectionWorkItems[existingIndex].sourceAnchor = sourceAnchor
            selectedSelectionWorkItemID = selectionWorkItems[existingIndex].id
            readerDetailVisible = true
            return selectionWorkItems[existingIndex]
        }

        return addSelectionWorkItem(
            kind: .documentNote,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            relatedID: relatedID
        )
    }

    @discardableResult
    func addOrUpdateTabWorkItem(
        kind: SelectionWorkItemKind,
        title: String,
        body: String,
        sourceAnchor: String,
        relatedID: UUID
    ) -> SelectionWorkItem {
        if let existingIndex = selectionWorkItems.firstIndex(where: {
            $0.kind == kind && $0.relatedID == relatedID
        }) {
            selectionWorkItems[existingIndex].title = title
            selectionWorkItems[existingIndex].body = body
            selectionWorkItems[existingIndex].sourceAnchor = sourceAnchor
            selectedSelectionWorkItemID = selectionWorkItems[existingIndex].id
            readerDetailVisible = true
            return selectionWorkItems[existingIndex]
        }

        return addSelectionWorkItem(
            kind: kind,
            title: title,
            body: body,
            sourceAnchor: sourceAnchor,
            relatedID: relatedID
        )
    }

    func closeSelectionWorkItem(_ item: SelectionWorkItem) {
        selectionWorkItems.removeAll { $0.id == item.id }
        if selectedSelectionWorkItemID == item.id {
            selectedSelectionWorkItemID = nil
        }
        if expandedSelectionWorkItemID == item.id {
            expandedSelectionWorkItemID = nil
        }
        statusMessage = "Closed \(item.title)"
    }

    func openDocumentNoteTab(for note: ResearchNote) {
        let item = upsertDocumentNoteWorkItem(
            title: note.title,
            body: note.markdown,
            sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentNoteAnchor,
            relatedID: note.id
        )
        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        selectedSection = .reader
        rightZoneSection = nil
        rightZoneLauncherVisible = false
        focusZone(.right)
        statusMessage = "Opened \(note.title)"
    }

    func openDocumentChatTab(for note: ResearchNote) {
        let item = addOrUpdateTabWorkItem(
            kind: .documentChat,
            title: note.title,
            body: note.markdown,
            sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentChat(sessionID: note.id),
            relatedID: note.id
        )
        selectedSelectionWorkItemID = item.id
        readerDetailVisible = true
        selectedSection = .reader
        rightZoneSection = nil
        rightZoneLauncherVisible = false
        focusZone(.right)
        statusMessage = "Opened \(note.title)"
    }

    func expandSelectionWorkItem(_ item: SelectionWorkItem) {
        readerDetailVisibleBeforeExpansion = readerDetailVisible
        selectedSelectionWorkItemID = item.id
        expandedSelectionWorkItemID = item.id
        readerDetailVisible = false
        rightZoneSection = nil
        selectedSection = .reader
        zoneExpansion = .leftExpanded
        focusZone(.left)
        statusMessage = "Expanded \(item.title)"
    }

    func collapseExpandedSelectionWorkItem() {
        guard expandedSelectionWorkItemID != nil else {
            return
        }

        expandedSelectionWorkItemID = nil
        readerDetailVisible = readerDetailVisibleBeforeExpansion
        zoneExpansion = .balanced
        statusMessage = "Exited full-screen tab"
    }

    func openDocumentChatComposer(noteID: UUID, selectionContext: PDFSelectionContext) {
        documentChatComposerRequest = DocumentChatComposerRequest(
            noteID: noteID,
            selectionContext: selectionContext
        )
        readerDetailVisible = true
        rightZoneSection = nil
        rightZoneLauncherVisible = false
        focusZone(.right)
        statusMessage = "Selection queued for chat"
    }

    func clearDocumentChatComposerRequest(for noteID: UUID) {
        guard documentChatComposerRequest?.noteID == noteID else {
            return
        }

        documentChatComposerRequest = nil
    }

    func requestDocumentChatUICommand(_ command: DocumentChatUICommand) {
        documentChatUICommand = command
        documentChatUICommandSerial += 1
    }

    func beginAIGeneration(_ request: AIGenerationRequestContext) {
        aiGenerationTask?.cancel()
        aiGenerationState = AIGenerationState(request: request, status: .running)
        readerDetailVisible = true
        statusMessage = "Generating \(request.operation.rawValue.lowercased())"
    }

    func attachAIGenerationTask(_ task: Task<Void, Never>) {
        aiGenerationTask = task
    }

    func finishAIGeneration(message: String) {
        aiGenerationTask = nil
        aiGenerationState = nil
        statusMessage = message
    }

    func failAIGeneration(message: String) {
        aiGenerationTask = nil
        guard let state = aiGenerationState else {
            statusMessage = message
            return
        }

        aiGenerationState = AIGenerationState(request: state.request, status: .failed(message))
        statusMessage = message
    }

    func cancelAIGeneration() {
        aiGenerationTask?.cancel()
        aiGenerationTask = nil
        aiGenerationState = nil
        statusMessage = "Cancelled AI generation"
    }

    func syncSelectionWorkItems(for knowledgeObject: KnowledgeObject?) {
        guard let knowledgeObject else {
            selectionWorkItems = []
            selectedSelectionWorkItemID = nil
            return
        }

        var rebuiltItems: [SelectionWorkItem] = []
        var maxMarkerNumber = 0

        if let documentNote = knowledgeObject.notes.first(where: {
            $0.title == "Document Note" && $0.sourceAnchor == NoteAnchorCodec.documentNoteAnchor
        }) {
            rebuiltItems.append(
                SelectionWorkItem(
                    kind: .documentNote,
                    title: "Document Note",
                    body: documentNote.markdown,
                    sourceAnchor: NoteAnchorCodec.documentNoteAnchor,
                    markerNumber: 0,
                    relatedID: documentNote.id,
                    createdAt: documentNote.createdAt
                )
            )
        }

        let stickyItems = knowledgeObject.notes.compactMap { note -> SelectionWorkItem? in
            guard let markerNumber = NoteAnchorCodec.stickyMarkerNumber(from: note.sourceAnchor),
                  let anchor = NoteAnchorCodec.stickySelectionAnchor(from: note.sourceAnchor) else {
                return nil
            }

            maxMarkerNumber = max(maxMarkerNumber, markerNumber)
            return SelectionWorkItem(
                kind: .stickyNote,
                title: note.title,
                body: note.markdown,
                sourceAnchor: anchor,
                markerNumber: markerNumber,
                relatedID: note.id,
                createdAt: note.createdAt
            )
        }

        let explanationItems = knowledgeObject.notes.compactMap { note -> SelectionWorkItem? in
            guard let anchor = NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) else {
                return nil
            }

            return SelectionWorkItem(
                kind: .explanation,
                title: note.title,
                body: note.markdown,
                sourceAnchor: anchor,
                markerNumber: 0,
                relatedID: note.id,
                createdAt: note.createdAt
            )
        }

        let chatItems = knowledgeObject.notes.compactMap { note -> SelectionWorkItem? in
            guard NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) else {
                return nil
            }

            return SelectionWorkItem(
                kind: .documentChat,
                title: note.title,
                body: note.markdown,
                sourceAnchor: note.sourceAnchor ?? NoteAnchorCodec.documentChat(sessionID: note.id),
                markerNumber: 0,
                relatedID: note.id,
                createdAt: note.createdAt
            )
        }

        rebuiltItems.append(contentsOf: stickyItems.sorted { $0.markerNumber < $1.markerNumber })
        rebuiltItems.append(contentsOf: explanationItems.sorted { $0.createdAt > $1.createdAt })
        rebuiltItems.append(contentsOf: chatItems.sorted { $0.createdAt > $1.createdAt })
        selectionMarkerCounter = max(selectionMarkerCounter, maxMarkerNumber)
        selectionWorkItems = rebuiltItems

        if let selectedSelectionWorkItemID,
           rebuiltItems.contains(where: { $0.id == selectedSelectionWorkItemID }) {
            if let expandedSelectionWorkItemID,
               !rebuiltItems.contains(where: { $0.id == expandedSelectionWorkItemID }) {
                self.expandedSelectionWorkItemID = nil
            }
            return
        }

        selectedSelectionWorkItemID = rebuiltItems.first(where: { $0.kind != .stickyNote })?.id
        if let expandedSelectionWorkItemID,
           !rebuiltItems.contains(where: { $0.id == expandedSelectionWorkItemID }) {
            self.expandedSelectionWorkItemID = nil
        }
    }

    func updatePDFSelection(_ context: PDFSelectionContext?) {
        pdfSelectionContext = context
        if let context {
            focusZone(.left)
            leftZoneLayer = .selectionActions
            leftSelectionActionSelection = .addToDocumentNote
            statusMessage = "Selected \(context.text.count) characters"
        } else {
            selectionCommentComposerVisible = false
            if focusedZone == .left, leftZoneLayer == .selectionActions {
                leftZoneLayer = .document
            }
        }
    }
}

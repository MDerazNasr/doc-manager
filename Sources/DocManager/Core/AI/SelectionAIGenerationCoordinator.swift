import SwiftData

@MainActor
enum SelectionAIGenerationCoordinator {
    static func start(
        operation: AIGenerationOperation,
        selection: PDFSelectionContext,
        knowledgeObject: KnowledgeObject,
        note: ResearchNote,
        updateMode: AIGenerationUpdateMode,
        modelContext: ModelContext,
        appState: AppState
    ) {
        let request = AIGenerationRequestContext(
            noteID: note.id,
            knowledgeObjectID: knowledgeObject.id,
            documentTitle: knowledgeObject.title,
            sourceAnchor: selection.sourceAnchor,
            selectionText: selection.text,
            operation: operation
        )

        appState.selectedKnowledgeObjectID = knowledgeObject.id
        appState.beginAIGeneration(request)

        let task = Task {
            do {
                let generatedText = try await AITextGenerationService.streamText(
                    operation: operation,
                    documentTitle: knowledgeObject.title,
                    selectionText: selection.text,
                    sourceAnchor: selection.sourceAnchor
                ) { partialText in
                    applyGeneratedText(
                        partialText,
                        to: note,
                        selection: selection,
                        updateMode: updateMode,
                        appState: appState
                    )
                }
                try Task.checkCancellation()

                await MainActor.run {
                    applyGeneratedText(
                        generatedText,
                        to: note,
                        selection: selection,
                        updateMode: updateMode,
                        appState: appState
                    )

                    do {
                        try modelContext.save()
                        appState.finishAIGeneration(message: finishMessage(for: operation, mode: updateMode))
                    } catch {
                        appState.failAIGeneration(message: "Failed to save AI note: \(error.localizedDescription)")
                    }
                }
            } catch is CancellationError {
                await MainActor.run {
                    appState.cancelAIGeneration()
                }
            } catch {
                await MainActor.run {
                    appState.failAIGeneration(message: error.localizedDescription)
                }
            }
        }

        appState.attachAIGenerationTask(task)
    }

    static func retry(
        note: ResearchNote,
        knowledgeObject: KnowledgeObject,
        updateMode: AIGenerationUpdateMode,
        modelContext: ModelContext,
        appState: AppState
    ) {
        guard let state = appState.aiGenerationState else {
            return
        }

        let selection = PDFSelectionContext(
            text: state.request.selectionText,
            sourceAnchor: state.request.sourceAnchor
        )

        start(
            operation: state.request.operation,
            selection: selection,
            knowledgeObject: knowledgeObject,
            note: note,
            updateMode: updateMode,
            modelContext: modelContext,
            appState: appState
        )
    }

    private static func applyGeneratedText(
        _ generatedText: String,
        to note: ResearchNote,
        selection: PDFSelectionContext,
        updateMode: AIGenerationUpdateMode,
        appState: AppState
    ) {
        note.markdown = generatedText
        note.updatedAt = .now

        switch updateMode {
        case .replaceAndOpenTab(let kind):
            let item = appState.addOrUpdateTabWorkItem(
                kind: kind,
                title: note.title,
                body: note.markdown,
                sourceAnchor: selection.sourceAnchor,
                relatedID: note.id
            )
            appState.selectedSelectionWorkItemID = item.id
        case .replaceOnly:
            appState.updateSelectionWorkItem(
                kind: .stickyNote,
                relatedID: note.id,
                title: note.title,
                body: note.markdown,
                sourceAnchor: selection.sourceAnchor
            )
        }
    }

    private static func finishMessage(for operation: AIGenerationOperation, mode: AIGenerationUpdateMode) -> String {
        switch mode {
        case .replaceAndOpenTab:
            return "Opened \(operation.rawValue.lowercased()) in a new tab"
        case .replaceOnly:
            return "Updated \(operation.rawValue.lowercased()) sticky note"
        }
    }
}

enum AIGenerationUpdateMode: Equatable {
    case replaceAndOpenTab(SelectionWorkItemKind)
    case replaceOnly

    var opensTab: Bool {
        switch self {
        case .replaceAndOpenTab:
            true
        case .replaceOnly:
            false
        }
    }
}

import AppKit
import SwiftData
import SwiftUI

struct PDFSelectionPanelView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    let knowledgeObject: KnowledgeObject?
    @State private var commentDraft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            if let selection = appState.pdfSelectionContext {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppSpacing.small) {
                        compactSelectionAction("doc.text", "Add to Note") {
                            addToDocumentNote(from: selection)
                        }

                        compactSelectionAction("note", "Sticky") {
                            createStickyNote(from: selection)
                        }

                        compactSelectionAction(AnnotationKind.highlight.symbolName, "Highlight") {
                            createAnnotation(from: selection, kind: .highlight)
                        }

                        compactSelectionAction(AnnotationKind.underline.symbolName, "Underline") {
                            createAnnotation(from: selection, kind: .underline)
                        }

                        compactSelectionAction("doc.on.doc", "Copy") {
                            copy(selection)
                        }

                        compactSelectionAction(AnnotationKind.comment.symbolName, "Comment") {
                            appState.selectionCommentComposerVisible = true
                            appState.statusMessage = "Enter comment for selection"
                        }

                        compactSelectionAction("sparkles", "Explain") {
                            createExplanationTab(from: selection)
                        }

                        compactSelectionAction("message", "Ask Doc") {
                            askDocumentAboutSelection(selection)
                        }

                        compactSelectionAction("text.badge.checkmark", "Summarize") {
                            createSummaryStickyNote(from: selection)
                        }

                        Button {
                            appState.updatePDFSelection(nil)
                        } label: {
                            Image(systemName: "xmark")
                                .frame(width: 28, height: 28)
                                .appPill()
                        }
                        .buttonStyle(.plain)
                        .help("Clear selection")
                    }
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, AppSpacing.small)
                }
                .background(AppColor.panelBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))

                if appState.selectionCommentComposerVisible {
                    HStack(spacing: AppSpacing.small) {
                        TextField("Comment annotation", text: $commentDraft, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                            .lineLimit(1...3)

                        compactSelectionAction(AnnotationKind.comment.symbolName, "Add") {
                            createCommentAnnotation(from: selection)
                        }
                        .disabled(commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || knowledgeObject == nil)

                        Button("Cancel") {
                            commentDraft = ""
                            appState.selectionCommentComposerVisible = false
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 6)
                        .appPill()
                    }
                }
            } else {
                Text("Select text in the PDF to open actions.")
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: appState.selectionActionRequestSerial) { _, _ in
            executeRequestedSelectionAction()
        }
    }

    private func addToDocumentNote(from selection: PDFSelectionContext) {
        guard let knowledgeObject else {
            return
        }

        let note = documentNote(for: knowledgeObject)
        DocumentNoteStorage.appendPlainSection(
            to: note,
            anchor: selection.sourceAnchor,
            body: selection.text
        )
        note.updatedAt = .now

        do {
            try modelContext.save()
            appState.selectedKnowledgeObjectID = knowledgeObject.id
            appState.upsertDocumentNoteWorkItem(
                title: "Document Note",
                body: note.markdown,
                sourceAnchor: selection.sourceAnchor,
                relatedID: note.id
            )
            appState.statusMessage = "Added reference to document note"
        } catch {
            appState.statusMessage = "Failed to save note: \(error.localizedDescription)"
        }
    }

    private func createStickyNote(from selection: PDFSelectionContext) {
        guard let knowledgeObject else {
            return
        }

        let markerNumber = appState.nextStickyMarkerNumber(for: knowledgeObject)
        let note = ResearchNote(
            title: "Sticky note",
            markdown: selection.text,
            sourceAnchor: NoteAnchorCodec.sticky(markerNumber: markerNumber, selectionAnchor: selection.sourceAnchor),
            knowledgeObject: knowledgeObject
        )
        modelContext.insert(note)
        knowledgeObject.notes.append(note)

        do {
            try modelContext.save()
            appState.selectedKnowledgeObjectID = knowledgeObject.id
            let item = appState.addStickyNoteWorkItem(
                title: "Sticky Note",
                body: selection.text,
                sourceAnchor: selection.sourceAnchor,
                markerNumber: markerNumber,
                relatedID: note.id
            )
            appState.applyNoteMarkerToCurrentPDFSelection(number: item.markerNumber)
            appState.statusMessage = "Created sticky note"
        } catch {
            appState.statusMessage = "Failed to save sticky note: \(error.localizedDescription)"
        }
    }

    private func createAnnotation(from selection: PDFSelectionContext, kind: AnnotationKind) {
        guard let knowledgeObject else {
            return
        }

        appState.selectedKnowledgeObjectID = knowledgeObject.id
        appState.applyAnnotationToCurrentPDFSelection(kind: kind)
    }

    private func createCommentAnnotation(from selection: PDFSelectionContext) {
        guard let knowledgeObject else {
            return
        }

        let trimmedComment = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedComment.isEmpty else {
            return
        }

        appState.selectedKnowledgeObjectID = knowledgeObject.id
        appState.applyAnnotationToCurrentPDFSelection(kind: .comment, comment: trimmedComment)
        commentDraft = ""
        appState.selectionCommentComposerVisible = false
    }

    private func copy(_ selection: PDFSelectionContext) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(selection.text, forType: .string)
        appState.statusMessage = "Copied selection"
    }

    private func createExplanationTab(from selection: PDFSelectionContext) {
        guard let knowledgeObject else {
            return
        }

        let note = ResearchNote(
            title: "Explanation",
            markdown: "Generating explanation...",
            sourceAnchor: NoteAnchorCodec.explanation(selectionAnchor: selection.sourceAnchor),
            knowledgeObject: knowledgeObject
        )
        modelContext.insert(note)
        knowledgeObject.notes.append(note)

        do {
            try modelContext.save()
            let item = appState.addOrUpdateTabWorkItem(
                kind: .explanation,
                title: note.title,
                body: note.markdown,
                sourceAnchor: selection.sourceAnchor,
                relatedID: note.id
            )
            appState.selectedSelectionWorkItemID = item.id
            SelectionAIGenerationCoordinator.start(
                operation: .explain,
                selection: selection,
                knowledgeObject: knowledgeObject,
                note: note,
                updateMode: .replaceAndOpenTab(.explanation),
                modelContext: modelContext,
                appState: appState
            )
        } catch {
            appState.statusMessage = "Failed to create explanation note: \(error.localizedDescription)"
        }
    }

    private func askDocumentAboutSelection(_ selection: PDFSelectionContext) {
        guard let knowledgeObject else {
            return
        }

        let note = DocumentChatCoordinator.latestChatNote(
            for: knowledgeObject,
            modelContext: modelContext
        )
        appState.openInReader(knowledgeObject)
        appState.openDocumentChatTab(for: note)
        appState.openDocumentChatComposer(noteID: note.id, selectionContext: selection)
    }

    private func compactSelectionAction(_ systemImage: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(AppText.caption)
                .padding(.horizontal, AppSpacing.small)
                .padding(.vertical, 6)
                .appPill()
        }
        .buttonStyle(.plain)
        .help(title)
    }

    private func createSummaryStickyNote(from selection: PDFSelectionContext) {
        guard let knowledgeObject else {
            return
        }

        let markerNumber = appState.nextStickyMarkerNumber(for: knowledgeObject)
        let note = ResearchNote(
            title: "Summary",
            markdown: "Generating summary...",
            sourceAnchor: NoteAnchorCodec.sticky(markerNumber: markerNumber, selectionAnchor: selection.sourceAnchor),
            knowledgeObject: knowledgeObject
        )
        modelContext.insert(note)
        knowledgeObject.notes.append(note)

        do {
            try modelContext.save()
            appState.selectedKnowledgeObjectID = knowledgeObject.id
            let item = appState.addStickyNoteWorkItem(
                title: note.title,
                body: note.markdown,
                sourceAnchor: selection.sourceAnchor,
                markerNumber: markerNumber,
                relatedID: note.id
            )
            appState.applyNoteMarkerToCurrentPDFSelection(number: item.markerNumber)
            SelectionAIGenerationCoordinator.start(
                operation: .summarize,
                selection: selection,
                knowledgeObject: knowledgeObject,
                note: note,
                updateMode: .replaceOnly,
                modelContext: modelContext,
                appState: appState
            )
        } catch {
            appState.statusMessage = "Failed to create summary note: \(error.localizedDescription)"
        }
    }

    private func documentNote(for knowledgeObject: KnowledgeObject) -> ResearchNote {
        if let existingNote = knowledgeObject.notes.first(where: {
            $0.title == "Document Note" && $0.sourceAnchor == NoteAnchorCodec.documentNoteAnchor
        }) {
            return existingNote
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

    private func selectionActionButton(_ title: String, _ symbolName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbolName)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(knowledgeObject == nil)
    }

    private func executeRequestedSelectionAction() {
        guard let selection = appState.pdfSelectionContext else {
            appState.statusMessage = "Select text in the PDF first"
            return
        }

        switch appState.selectionActionRequest {
        case .addToDocumentNote:
            addToDocumentNote(from: selection)
        case .createStickyNote:
            createStickyNote(from: selection)
        case .highlight:
            createAnnotation(from: selection, kind: .highlight)
        case .underline:
            createAnnotation(from: selection, kind: .underline)
        case .askDocument:
            askDocumentAboutSelection(selection)
        case .explain:
            createExplanationTab(from: selection)
        case .summarize:
            createSummaryStickyNote(from: selection)
        case .none:
            break
        }

        appState.selectionActionRequest = nil
    }
}

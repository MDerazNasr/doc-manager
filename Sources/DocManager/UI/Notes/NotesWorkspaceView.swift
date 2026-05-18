import SwiftData
import SwiftUI

struct NotesWorkspaceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]
    @Query(sort: \ResearchNote.updatedAt, order: .reverse) private var notes: [ResearchNote]

    @State private var selectedNoteID: UUID?

    private var selectedKnowledgeObject: KnowledgeObject? {
        guard let selectedID = appState.selectedKnowledgeObjectID else {
            return nil
        }

        return knowledgeObjects.first { $0.id == selectedID }
    }

    private var visibleNotes: [ResearchNote] {
        guard let selectedKnowledgeObject else {
            return notes
        }

        return notes.filter { $0.knowledgeObject?.id == selectedKnowledgeObject.id }
    }

    private var selectedNote: ResearchNote? {
        if let selectedNoteID,
           let note = visibleNotes.first(where: { $0.id == selectedNoteID }) {
            return note
        }

        return visibleNotes.first
    }

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                PanelHeader(
                    title: "Notes Index",
                    subtitle: selectedKnowledgeObject?.title ?? "All notes"
                )

                HStack(spacing: AppSpacing.small) {
                    AdaptiveToolbarButton(title: "New Note", symbolName: "square.and.pencil", helpText: "Create a general note") {
                        createGeneralNote()
                    }

                    if selectedKnowledgeObject != nil {
                        AdaptiveToolbarButton(title: "All Notes", symbolName: "tray.full", helpText: "Show all notes") {
                            appState.selectedKnowledgeObjectID = nil
                        }
                    }
                }

                ScrollView {
                    LazyVStack(spacing: AppSpacing.small) {
                        if visibleNotes.isEmpty {
                            ReaderEmptyState(
                                title: "No Notes",
                                message: "Notes created from PDF selections will appear here.",
                                symbolName: "note.text"
                            )
                        } else {
                            ForEach(visibleNotes) { note in
                                Button {
                                    selectedNoteID = note.id
                                } label: {
                                    NoteIndexRow(
                                        note: note,
                                        isSelected: note.id == selectedNote?.id,
                                        documentTitle: note.knowledgeObject?.title ?? "Unlinked"
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(AppSpacing.xlarge)
            .frame(minWidth: 300)

            VStack(alignment: .leading, spacing: AppSpacing.large) {
                if let selectedNote {
                    PanelHeader(
                        title: selectedNote.title,
                        subtitle: noteKindLabel(for: selectedNote)
                    )

                    HStack(spacing: AppSpacing.small) {
                        if isDocumentNote(selectedNote) {
                            Button {
                                appState.openDocumentNoteTab(for: selectedNote)
                            } label: {
                                Label("Open Beside Reader", systemImage: "rectangle.split.2x1")
                            }
                        }

                        if NoteAnchorCodec.isDocumentChatAnchor(selectedNote.sourceAnchor) {
                            Button {
                                appState.openDocumentChatTab(for: selectedNote)
                            } label: {
                                Label("Open Chat", systemImage: "message")
                            }
                        }

                        if let anchor = navigableAnchor(for: selectedNote),
                           let object = selectedNote.knowledgeObject {
                            Button {
                                appState.openInReader(object)
                                appState.navigateToPDFAnchor(anchor)
                            } label: {
                                Label("Jump To PDF", systemImage: "arrow.up.forward.square")
                            }
                        }
                    }

                    ScrollView {
                        if isDocumentNote(selectedNote) {
                            Text(selectedNote.markdown)
                                .font(AppText.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        } else {
                            TextEditor(
                                text: Binding(
                                    get: { selectedNote.markdown },
                                    set: { newValue in
                                        selectedNote.markdown = newValue
                                        selectedNote.updatedAt = .now
                                        try? modelContext.save()
                                    }
                                )
                            )
                            .font(AppText.body)
                            .scrollContentBackground(.hidden)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        }
                    }
                    .padding(AppSpacing.medium)
                    .background(AppColor.panelBackground)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
                } else {
                    ReaderEmptyState(
                        title: "No Note Selected",
                        message: "Choose a note from the index to inspect it.",
                        symbolName: "doc.text.magnifyingglass"
                    )
                }
            }
            .padding(AppSpacing.xlarge)
            .frame(minWidth: 360)
        }
        .onAppear {
            if selectedNoteID == nil {
                selectedNoteID = visibleNotes.first?.id
            }
        }
        .onChange(of: appState.selectedKnowledgeObjectID) { _, _ in
            selectedNoteID = visibleNotes.first?.id
        }
    }

    private func noteKindLabel(for note: ResearchNote) -> String {
        if isDocumentNote(note) {
            return "Document note"
        }

        if NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) {
            return "Document chat"
        }

        if NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) != nil {
            return "Explanation"
        }

        if NoteAnchorCodec.stickyMarkerNumber(from: note.sourceAnchor) != nil {
            return "Sticky note"
        }

        return note.knowledgeObject?.title ?? "Linked note"
    }

    private func isDocumentNote(_ note: ResearchNote) -> Bool {
        note.sourceAnchor == NoteAnchorCodec.documentNoteAnchor
    }

    private func navigableAnchor(for note: ResearchNote) -> String? {
        if let stickyAnchor = NoteAnchorCodec.stickySelectionAnchor(from: note.sourceAnchor) {
            return stickyAnchor
        }

        if NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) {
            return nil
        }

        if let explanationAnchor = NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) {
            return explanationAnchor
        }

        let sourceAnchor = note.sourceAnchor
        guard sourceAnchor != NoteAnchorCodec.documentNoteAnchor else {
            return nil
        }

        return sourceAnchor
    }

    private func createGeneralNote() {
        let note = ResearchNote(title: "Untitled Note", markdown: "")
        modelContext.insert(note)
        try? modelContext.save()
        appState.selectedKnowledgeObjectID = nil
        selectedNoteID = note.id
        appState.selectedSection = .notes
        appState.statusMessage = "Created note"
    }
}

private struct NoteIndexRow: View {
    let note: ResearchNote
    let isSelected: Bool
    let documentTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
            HStack {
                Text(note.title)
                    .font(AppText.row.weight(.semibold))
                    .lineLimit(1)

                Spacer()

                Text(kindLabel)
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
            }

            Text(documentTitle)
                .font(AppText.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(note.markdown)
                .font(AppText.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.medium)
        .background(isSelected ? AppColor.objectSelected : AppColor.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
    }

    private var kindLabel: String {
        if note.sourceAnchor == NoteAnchorCodec.documentNoteAnchor {
            return "DOC"
        }

        if NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) {
            return "CHAT"
        }

        if NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) != nil {
            return "EXPLAIN"
        }

        if NoteAnchorCodec.stickyMarkerNumber(from: note.sourceAnchor) != nil {
            return "STICKY"
        }

        return "NOTE"
    }
}

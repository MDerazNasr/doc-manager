import AppKit
import SwiftData
import SwiftUI

struct SelectionWorkItemContentView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    let item: SelectionWorkItem
    let knowledgeObject: KnowledgeObject?

    private var aiState: AIGenerationState? {
        guard let note = note(for: item),
              appState.aiGenerationState?.request.noteID == note.id else {
            return nil
        }

        return appState.aiGenerationState
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                    Label(item.title, systemImage: item.kind.symbolName)
                        .font(AppText.row.weight(.semibold))
                        .lineLimit(2)

                    Text(item.sourceAnchor)
                        .font(AppText.monoCaption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    copy(note(for: item)?.markdown ?? item.body)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .help("Copy content")
            }

            if let note = note(for: item),
               let aiState,
               note.sourceAnchor != NoteAnchorCodec.documentNoteAnchor {
                AIGenerationBanner(
                    state: aiState,
                    cancel: {
                        appState.cancelAIGeneration()
                    },
                    retry: {
                        guard let knowledgeObject else {
                            return
                        }

                        if NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor) {
                            DocumentChatCoordinator.retry(
                                note: note,
                                knowledgeObject: knowledgeObject,
                                modelContext: modelContext,
                                appState: appState
                            )
                        } else {
                            SelectionAIGenerationCoordinator.retry(
                                note: note,
                                knowledgeObject: knowledgeObject,
                                updateMode: aiUpdateMode(for: note),
                                modelContext: modelContext,
                                appState: appState
                            )
                        }
                    }
                )
            }

            if let note = note(for: item), note.sourceAnchor == NoteAnchorCodec.documentNoteAnchor {
                DocumentNoteEditorView(
                    note: note,
                    save: save,
                    navigate: appState.navigateToPDFAnchor
                )
            } else if let note = note(for: item),
                      NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor),
                      let knowledgeObject {
                DocumentChatTabView(
                    note: note,
                    knowledgeObject: knowledgeObject
                )
            } else if let note = note(for: item),
                      NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) != nil {
                MarkdownPreviewView(markdown: note.markdown)
            } else if let note = note(for: item) {
                TextEditor(
                    text: Binding(
                        get: { note.markdown },
                        set: { newValue in
                            note.markdown = newValue
                            note.updatedAt = .now
                            save(note)
                        }
                    )
                )
                .font(AppText.body)
                .scrollContentBackground(.hidden)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(AppSpacing.xsmall)
                .background(AppColor.readerBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
            } else {
                ScrollView {
                    Text(item.body)
                        .font(AppText.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(AppSpacing.small)
                .background(AppColor.readerBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
            }
        }
        .padding(AppSpacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppColor.panelBackground)
    }

    private func note(for item: SelectionWorkItem) -> ResearchNote? {
        guard let noteID = item.relatedID else {
            return nil
        }

        return knowledgeObject?.notes.first { $0.id == noteID }
    }

    private func save(_ note: ResearchNote, announceSuccess: Bool = false) {
        do {
            try modelContext.save()
            if announceSuccess {
                appState.statusMessage = "Saved note"
            }
        } catch {
            appState.statusMessage = "Failed to save note: \(error.localizedDescription)"
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        appState.statusMessage = "Copied tab content"
    }

    private func aiUpdateMode(for note: ResearchNote) -> AIGenerationUpdateMode {
        if NoteAnchorCodec.explanationSelectionAnchor(from: note.sourceAnchor) != nil {
            return .replaceAndOpenTab(.explanation)
        }

        return .replaceOnly
    }
}

private struct MarkdownPreviewView: View {
    let markdown: String

    var body: some View {
        ScrollView {
            Group {
                if let attributed = try? AttributedString(
                    markdown: markdown,
                    options: AttributedString.MarkdownParsingOptions(
                        interpretedSyntax: .full,
                        failurePolicy: .returnPartiallyParsedIfPossible
                    )
                ) {
                    Text(attributed)
                } else {
                    Text(markdown)
                }
            }
            .font(AppText.body)
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(AppSpacing.small)
        .background(AppColor.readerBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }
}

private struct DocumentChatTabView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Bindable var note: ResearchNote
    let knowledgeObject: KnowledgeObject
    @State private var draft = ""
    @State private var historyVisible = false
    @State private var titleDraft = ""
    @State private var expandedRetrievedContextMessageIDs: Set<Int> = []
    @State private var composerAttachments: [DocumentChatAttachment] = []

    private var messages: [DocumentChatMessage] {
        DocumentChatTranscript.messages(from: note.markdown)
    }

    private var composerSelectionContext: PDFSelectionContext? {
        guard appState.documentChatComposerRequest?.noteID == note.id else {
            return nil
        }

        return appState.documentChatComposerRequest?.selectionContext
    }

    private var currentItem: SelectionWorkItem? {
        appState.selectionWorkItems.first { $0.kind == .documentChat && $0.relatedID == note.id }
    }

    private var isExpanded: Bool {
        currentItem?.id == appState.expandedSelectionWorkItemID
    }

    private var openChatTabs: [SelectionWorkItem] {
        appState.selectionWorkItems
            .filter { $0.kind == .documentChat }
            .sorted { lhs, rhs in
                if lhs.relatedID == note.id {
                    return true
                }
                if rhs.relatedID == note.id {
                    return false
                }
                return lhs.createdAt < rhs.createdAt
            }
    }

    private var closedChats: [ResearchNote] {
        let openChatIDs = Set(openChatTabs.compactMap(\.relatedID))
        return DocumentChatCoordinator.previousChatNotes(for: knowledgeObject, excluding: note)
            .filter { !openChatIDs.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            header
            openTabsRow
            transcriptView
            composerView
        }
        .onAppear {
            titleDraft = note.title
        }
        .onChange(of: note.title) { _, newValue in
            if newValue != titleDraft {
                titleDraft = newValue
            }
        }
    }

    private var header: some View {
        HStack(spacing: AppSpacing.small) {
            VStack(alignment: .leading, spacing: 4) {
                TextField("Chat title", text: $titleDraft)
                    .textFieldStyle(.plain)
                    .font(AppText.row.weight(.semibold))
                    .onSubmit(renameChat)

                Text("Whole document")
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 8)
            .background(AppColor.readerBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))

            Spacer()

            headerButton("clock.arrow.circlepath", "History") {
                historyVisible.toggle()
            }

            headerButton("arrow.clockwise", "Regenerate") {
                DocumentChatCoordinator.regenerateLastAnswer(
                    note: note,
                    knowledgeObject: knowledgeObject,
                    modelContext: modelContext,
                    appState: appState
                )
            }
            .disabled(messages.last(where: { $0.role == .user }) == nil)

            headerButton("plus.bubble", "New Chat") {
                DocumentChatCoordinator.startNewChat(
                    for: knowledgeObject,
                    modelContext: modelContext,
                    appState: appState
                )
            }

            headerButton("pencil", "Rename") {
                renameChat()
            }
            .disabled(titleDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            headerButton(
                isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                isExpanded ? "Exit Full Screen" : "Full Screen"
            ) {
                toggleFullScreen()
            }

            headerButton("trash", "Delete", destructive: true) {
                deleteChat()
            }
        }
    }

    private var openTabsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.small) {
                ForEach(openChatTabs) { tab in
                    Button {
                        appState.selectedSelectionWorkItemID = tab.id
                        appState.readerDetailVisible = true
                    } label: {
                        HStack(spacing: AppSpacing.xsmall) {
                            Image(systemName: "message")
                                .font(.system(size: 11, weight: .medium))
                            Text(tab.title)
                                .font(AppText.caption)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 7)
                        .appPill(selected: tab.relatedID == note.id)
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }
        }
    }

    private var transcriptView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.medium) {
                    if messages.isEmpty {
                        VStack(alignment: .leading, spacing: AppSpacing.small) {
                            Text("Ask about this document")
                                .font(AppText.row.weight(.semibold))
                            Text("This chat always uses the whole document as context. Add attachments if you want to compare against other files.")
                                .font(AppText.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AppSpacing.medium)
                        .background(AppColor.panelBackground)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
                    } else {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                            chatRow(for: message, at: index)
                                .id(message.id)
                        }
                    }
                }
                .padding(AppSpacing.medium)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AppColor.readerBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
            .onAppear {
                scrollToLatestMessage(with: proxy)
            }
            .onChange(of: messages.count) { _, _ in
                scrollToLatestMessage(with: proxy)
            }
        }
    }

    private var composerView: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            if historyVisible {
                historyView
            }

            if let composerSelectionContext {
                selectionContextComposerView(composerSelectionContext)
            }

            if !composerAttachments.isEmpty {
                attachmentsView(composerAttachments, removable: true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.small) {
                ZStack(alignment: .topLeading) {
                    if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Ask about this document")
                            .font(AppText.body)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                    }

                    TextEditor(text: $draft)
                        .font(AppText.body)
                        .frame(minHeight: 92, maxHeight: 160)
                        .scrollContentBackground(.hidden)
                        .background(Color.clear)
                }

                HStack(spacing: AppSpacing.small) {
                    headerButton("paperclip", "Add Attachment") {
                        composerAttachments.append(contentsOf: DocumentChatAttachmentService.pickAttachments(appState: appState))
                    }

                    Spacer()

                    headerButton("arrow.up.circle.fill", "Send") {
                        send()
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(AppSpacing.small)
            .background(AppColor.readerBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
        }
    }

    @ViewBuilder
    private var historyView: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack {
                Text("Closed Chats")
                    .font(AppText.caption.weight(.semibold))

                Spacer()

                Button("Close") {
                    historyVisible = false
                }
                .buttonStyle(.plain)
            }

            if closedChats.isEmpty {
                Text("No closed chats for this document.")
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                        ForEach(closedChats) { chat in
                            HStack(alignment: .top, spacing: AppSpacing.small) {
                                Button {
                                    appState.openDocumentChatTab(for: chat)
                                    historyVisible = false
                                } label: {
                                    VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                                        HStack {
                                            Text(chat.title)
                                                .font(AppText.caption.weight(.semibold))
                                                .lineLimit(1)

                                            Spacer()

                                            Text(chatTimestamp(chat))
                                                .font(AppText.monoCaption)
                                                .foregroundStyle(.secondary)
                                        }

                                        Text(chatPreview(chat))
                                            .font(AppText.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)

                                        Text("\(DocumentChatTranscript.messages(from: chat.markdown).count / 2) turns")
                                            .font(AppText.monoCaption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(AppSpacing.small)
                                    .background(AppColor.readerBackground)
                                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
                                }
                                .buttonStyle(.plain)

                                Button(role: .destructive) {
                                    DocumentChatCoordinator.deleteChat(
                                        chat,
                                        knowledgeObject: knowledgeObject,
                                        modelContext: modelContext,
                                        appState: appState
                                    )
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("Delete chat")
                            }
                        }
                    }
                }
                .frame(maxHeight: 180)
            }
        }
        .padding(AppSpacing.small)
        .background(AppColor.panelBackground)
        .overlay(
            RoundedRectangle(cornerRadius: AppRadius.medium)
                .stroke(AppColor.borderMuted, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
    }

    @ViewBuilder
    private func chatRow(for message: DocumentChatMessage, at index: Int) -> some View {
        let isUser = message.role == .user
        HStack {
            if isUser {
                Spacer(minLength: 40)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                HStack {
                    Text(isUser ? "You" : "Marginalia AI")
                        .font(AppText.monoCaption)
                        .foregroundStyle(.secondary)

                    Spacer()

                    if message.role == .assistant {
                        Button {
                            DocumentChatCoordinator.pinAssistantMessage(
                                message,
                                anchorHint: previousUserAnchor(forAssistantAt: index),
                                note: note,
                                knowledgeObject: knowledgeObject,
                                modelContext: modelContext,
                                appState: appState
                            )
                        } label: {
                            Label("Pin", systemImage: "pin")
                                .font(AppText.monoCaption)
                        }
                        .buttonStyle(.plain)
                        .help("Pin answer to document note")
                    }
                }

                messageBodyView(for: message)

                if message.role == .user {
                    let attachments = DocumentChatTranscript.attachments(inUserMessageBody: message.body)
                    if !attachments.isEmpty {
                        attachmentsView(attachments, removable: false)
                    }

                    if let selectionContext = DocumentChatTranscript.selectionContext(inUserMessageBody: message.body) {
                        selectionContextMessageView(selectionContext)
                    }
                } else {
                    weakContextWarningView(for: message, at: index)
                    retrievalStatsView(for: message)
                    citationRow(for: message)
                    retrievedContextView(for: message)
                }
            }
            .padding(AppSpacing.medium)
            .background(isUser ? AppColor.objectSelected : AppColor.panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
            .frame(maxWidth: 620, alignment: .leading)

            if !isUser {
                Spacer(minLength: 40)
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }

    @ViewBuilder
    private func messageBodyView(for message: DocumentChatMessage) -> some View {
        let visibleBody = message.role == .user
            ? DocumentChatTranscript.question(inUserMessageBody: message.body)
            : DocumentChatTranscript.visibleBody(in: message.body)
        Group {
            if let attributed = try? AttributedString(
                markdown: visibleBody,
                options: AttributedString.MarkdownParsingOptions(
                    interpretedSyntax: .full,
                    failurePolicy: .returnPartiallyParsedIfPossible
                )
            ) {
                Text(attributed)
            } else {
                Text(visibleBody)
            }
        }
        .font(AppText.body)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func selectionContextComposerView(_ selectionContext: PDFSelectionContext) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
            HStack {
                Text("Queued Selection")
                    .font(AppText.caption.weight(.semibold))

                Spacer()

                Button("Clear") {
                    appState.clearDocumentChatComposerRequest(for: note.id)
                }
                .buttonStyle(.plain)
            }

            Text(selectionContext.text)
                .font(AppText.caption)
                .lineLimit(4)
                .padding(AppSpacing.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColor.readerBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))

            Text(selectionContext.sourceAnchor)
                .font(AppText.monoCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(AppSpacing.small)
        .background(AppColor.panelBackground)
        .overlay(
            RoundedRectangle(cornerRadius: AppRadius.medium)
                .stroke(AppColor.borderMuted, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
    }

    @ViewBuilder
    private func attachmentsView(_ attachments: [DocumentChatAttachment], removable: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.xsmall) {
                ForEach(attachments) { attachment in
                    HStack(spacing: 6) {
                        Button {
                            DocumentChatAttachmentService.open(attachment, appState: appState)
                        } label: {
                            Label(attachment.displayName, systemImage: "paperclip")
                                .font(AppText.monoCaption)
                        }
                        .buttonStyle(.plain)
                        .help(attachment.filePath)

                        if removable {
                            Button {
                                composerAttachments.removeAll { $0.id == attachment.id }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Remove attachment")
                        }
                    }
                    .padding(.horizontal, AppSpacing.xsmall)
                    .padding(.vertical, 6)
                    .background(AppColor.panelBackground)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
                }
            }
        }
    }

    @ViewBuilder
    private func citationRow(for message: DocumentChatMessage) -> some View {
        let citations = DocumentChatTranscript.citations(in: message.body)
        if !citations.isEmpty {
            HStack(spacing: AppSpacing.xsmall) {
                ForEach(citations) { citation in
                    Button {
                        appState.navigateToPDFAnchor("page:\(citation.pageNumber)")
                    } label: {
                        Text("p\(citation.pageNumber)")
                            .font(AppText.monoCaption)
                            .foregroundStyle(Color.accentColor)
                            .underline()
                    }
                    .buttonStyle(.plain)
                    .help("Jump to page \(citation.pageNumber)")
                }
            }
        }
    }

    @ViewBuilder
    private func retrievalStatsView(for message: DocumentChatMessage) -> some View {
        if let stats = DocumentChatTranscript.retrievalStats(in: message.body) {
            HStack(spacing: AppSpacing.small) {
                statsPill("Scope", "Whole")
                statsPill("Top", "\(stats.topScore)")
                statsPill("Chunks", "\(stats.chunksUsed)")
                statsPill("Pages", "\(stats.pagesUsed)")
            }
        }
    }

    @ViewBuilder
    private func weakContextWarningView(for message: DocumentChatMessage, at index: Int) -> some View {
        if isLatestAssistantMessage(index),
           let confidence = DocumentChatTranscript.retrievalConfidence(in: message.body),
           confidence.level.isWeak {
            Text(confidence.summary)
                .font(AppText.caption.weight(.semibold))
                .foregroundStyle(Color.orange)
                .padding(AppSpacing.small)
                .background(Color.orange.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
        }
    }

    @ViewBuilder
    private func retrievedContextView(for message: DocumentChatMessage) -> some View {
        let contexts = DocumentChatTranscript.retrievedContexts(in: message.body)
        if !contexts.isEmpty {
            DisclosureGroup(
                isExpanded: Binding(
                    get: { expandedRetrievedContextMessageIDs.contains(message.id) },
                    set: { isExpanded in
                        if isExpanded {
                            expandedRetrievedContextMessageIDs.insert(message.id)
                        } else {
                            expandedRetrievedContextMessageIDs.remove(message.id)
                        }
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    ForEach(Array(contexts.enumerated()), id: \.offset) { _, context in
                        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                            Button {
                                appState.navigateToPDFAnchor("page:\(context.pageNumber)")
                            } label: {
                                Text("Page \(context.pageNumber)")
                                    .font(AppText.monoCaption)
                                    .foregroundStyle(Color.accentColor)
                                    .underline()
                            }
                            .buttonStyle(.plain)
                            .help("Jump to page \(context.pageNumber)")

                            Text(context.text)
                                .font(AppText.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(6)
                                .textSelection(.enabled)
                        }
                        .padding(AppSpacing.small)
                        .background(AppColor.readerBackground)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
                    }
                }
                .padding(.top, AppSpacing.xsmall)
            } label: {
                Text("Retrieved Context")
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func statsPill(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
        }
        .font(AppText.monoCaption)
        .padding(.horizontal, AppSpacing.xsmall)
        .padding(.vertical, 4)
        .background(AppColor.readerBackground)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }

    private func previousUserAnchor(forAssistantAt assistantIndex: Int) -> String? {
        guard assistantIndex > 0 else {
            return nil
        }

        for index in stride(from: assistantIndex - 1, through: 0, by: -1) {
            let candidate = messages[index]
            guard candidate.role == .user else {
                continue
            }

            return DocumentChatTranscript.selectionContext(inUserMessageBody: candidate.body)?.sourceAnchor
        }

        return nil
    }

    private func isLatestAssistantMessage(_ assistantIndex: Int) -> Bool {
        guard let lastAssistantIndex = messages.lastIndex(where: { $0.role == .assistant }) else {
            return false
        }

        return assistantIndex == lastAssistantIndex
    }

    @ViewBuilder
    private func selectionContextMessageView(_ selectionContext: PDFSelectionContext) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
            Text(selectionContext.sourceAnchor)
                .font(AppText.monoCaption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(selectionContext.text)
                .font(AppText.caption)
                .lineLimit(4)
                .padding(AppSpacing.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColor.readerBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
        }
    }

    private func headerButton(
        _ symbolName: String,
        _ title: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbolName)
                .font(AppText.caption)
                .padding(.horizontal, AppSpacing.small)
                .padding(.vertical, 7)
                .appPill()
        }
        .buttonStyle(.plain)
        .foregroundStyle(destructive ? Color.red : Color.primary)
        .help(title)
    }

    private func scrollToLatestMessage(with proxy: ScrollViewProxy) {
        guard let messageID = messages.last?.id else {
            return
        }

        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(messageID, anchor: .bottom)
            }
        }
    }

    private func toggleFullScreen() {
        guard let currentItem else {
            return
        }

        if isExpanded {
            appState.collapseExpandedSelectionWorkItem()
        } else {
            appState.expandSelectionWorkItem(currentItem)
        }
    }

    private func send() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else {
            return
        }

        draft = ""
        historyVisible = false
        DocumentChatCoordinator.send(
            question: question,
            note: note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState,
            scope: .wholeDocument,
            selectionContext: composerSelectionContext,
            attachments: composerAttachments
        )
        composerAttachments = []
        appState.clearDocumentChatComposerRequest(for: note.id)
    }

    private func renameChat() {
        DocumentChatCoordinator.renameChat(
            note,
            title: titleDraft,
            modelContext: modelContext,
            appState: appState
        )
    }

    private func deleteChat() {
        DocumentChatCoordinator.deleteChat(
            note,
            knowledgeObject: knowledgeObject,
            modelContext: modelContext,
            appState: appState
        )
    }

    private func chatPreview(_ chat: ResearchNote) -> String {
        let messages = DocumentChatTranscript.messages(from: chat.markdown)
        if let firstUser = messages.first(where: { $0.role == .user }) {
            return DocumentChatTranscript.question(inUserMessageBody: firstUser.body)
        }

        return "Empty chat"
    }

    private func chatTimestamp(_ chat: ResearchNote) -> String {
        chatTimestampFormatter.string(from: chat.updatedAt)
    }
}

private let chatTimestampFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter
}()

private struct AIGenerationBanner: View {
    let state: AIGenerationState
    let cancel: () -> Void
    let retry: () -> Void

    var body: some View {
        HStack(spacing: AppSpacing.small) {
            Image(systemName: state.status.isRunning ? "sparkles" : "exclamationmark.triangle")
                .foregroundStyle(state.status.isRunning ? Color.accentColor : Color.orange)

            VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                Text(message)
                    .font(AppText.caption)

                Text(state.request.sourceAnchor)
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            switch state.status {
            case .running:
                Button("Cancel", action: cancel)
                    .buttonStyle(.plain)
            case .failed:
                Button("Retry", action: retry)
                    .buttonStyle(.plain)
            }
        }
        .padding(AppSpacing.small)
        .background(AppColor.rowHover)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }

    private var message: String {
        switch state.status {
        case .running:
            return "\(state.request.operation.rawValue) in progress..."
        case .failed(let error):
            return "\(state.request.operation.rawValue) failed: \(error)"
        }
    }

}

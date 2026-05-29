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

    private var isDocumentChatItem: Bool {
        guard let note = note(for: item) else {
            return false
        }

        return NoteAnchorCodec.isDocumentChatAnchor(note.sourceAnchor)
    }

    private var isDocumentNoteItem: Bool {
        note(for: item)?.sourceAnchor == NoteAnchorCodec.documentNoteAnchor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            if !isDocumentChatItem && !isDocumentNoteItem {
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
                ObsidianDocumentNoteEditorV2(
                    note: note,
                    save: save,
                    presentation: appState.expandedSelectionWorkItemID == item.id ? .page : .pane,
                    focusRequestID: appState.documentNoteFocusRequestID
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
        .padding((isDocumentChatItem || isDocumentNoteItem) ? AppSpacing.medium : AppSpacing.large)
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
    @State private var expandedRetrievedContextMessageIDs: Set<Int> = []
    @State private var composerAttachments: [DocumentChatAttachment] = []
    @State private var composerFocusRequestID = 0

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

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var slashCommandText: String? {
        guard trimmedDraft.hasPrefix("/") else {
            return nil
        }

        return trimmedDraft
    }

    private var slashSuggestions: [DocumentChatSlashCommand] {
        guard let slashCommandText else {
            return []
        }

        let token = slashCommandText
            .dropFirst()
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            .first
            .map { String($0).lowercased() } ?? ""

        if token.isEmpty {
            return DocumentChatSlashCommand.allCases
        }

        return DocumentChatSlashCommand.allCases.filter {
            $0.command.hasPrefix(token) || $0.aliases.contains(where: { $0.hasPrefix(token) })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            transcriptView
            composerView
        }
        .onChange(of: appState.documentChatUICommandSerial) { _, _ in
            handleExternalChatCommand()
        }
    }

    private var transcriptView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.large) {
                    if !messages.isEmpty {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                            chatRow(for: message, at: index)
                                .id(message.id)
                        }
                    }
                }
                .frame(maxWidth: 920, alignment: .center)
                .padding(AppSpacing.medium)
                .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(AppColor.readerBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))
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
                if !slashSuggestions.isEmpty {
                    slashCommandsView
                }

                ZStack(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Ask about this document")
                            .font(AppText.body)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 8)
                    }

                    ChatComposerTextView(
                        text: $draft,
                        focusRequestID: composerFocusRequestID,
                        onFocusChanged: handleComposerFocusChanged
                    )
                        .frame(minHeight: 76, maxHeight: 132)
                }

                HStack(spacing: AppSpacing.small) {
                    Text("/ for commands")
                        .font(AppText.monoCaption)
                        .foregroundStyle(.secondary)

                    chatToolbarButton("paperclip", "Add Attachment") {
                        composerAttachments.append(contentsOf: DocumentChatAttachmentService.pickAttachments(appState: appState))
                    }

                    Spacer()

                    chatToolbarButton("arrow.up.circle.fill", "Send") {
                        send()
                    }
                    .disabled(trimmedDraft.isEmpty)
                }
            }
            .padding(AppSpacing.medium)
            .background(AppColor.readerBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))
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
        HStack(alignment: .bottom, spacing: AppSpacing.small) {
            if !isUser {
                chatAvatar(symbolName: "sparkles", fill: Color.accentColor.opacity(0.12), foreground: Color.accentColor)
            } else {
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
                    citationRow(for: message)
                }
            }
            .padding(AppSpacing.medium)
            .background(isUser ? AppColor.objectSelected : AppColor.panelBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .stroke(
                        isUser ? Color.accentColor.opacity(0.14) : AppColor.borderMuted,
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))
            .frame(maxWidth: isUser ? 520 : 620, alignment: .leading)

            if isUser {
                chatAvatar(symbolName: "person.fill", fill: AppColor.subtleFill, foreground: .primary)
            } else {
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
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func selectionContextComposerView(_ selectionContext: PDFSelectionContext) -> some View {
        HStack(spacing: AppSpacing.small) {
            Text("Selection queued")
                .font(AppText.monoCaption)
                .foregroundStyle(.secondary)

            Spacer()

            Button("Clear") {
                appState.clearDocumentChatComposerRequest(for: note.id)
            }
            .buttonStyle(.plain)
            .font(AppText.monoCaption)
        }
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
            Text(selectionContext.text)
                .font(AppText.caption)
                .lineLimit(4)
                .padding(AppSpacing.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColor.readerBackground)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
        }
    }

    private func chatToolbarButton(
        _ symbolName: String,
        _ title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 34, height: 34)
                .appPill()
        }
        .buttonStyle(.plain)
        .help(title)
    }

    private func chatAvatar(symbolName: String, fill: Color, foreground: Color) -> some View {
        Image(systemName: symbolName)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(width: 28, height: 28)
            .background(fill)
            .clipShape(Circle())
    }

    @ViewBuilder
    private var slashCommandsView: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
            Text("Commands")
                .font(AppText.monoCaption)
                .foregroundStyle(.secondary)

            ForEach(slashSuggestions) { command in
                Button {
                    applySlashSuggestion(command)
                } label: {
                    HStack(alignment: .top, spacing: AppSpacing.small) {
                        Text(command.syntax)
                            .font(AppText.monoCaption)
                            .frame(width: 168, alignment: .leading)

                        Text(command.summary)
                            .font(AppText.caption)
                            .foregroundStyle(.secondary)

                        Spacer()
                    }
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 8)
                    .background(AppColor.readerBackground)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
                }
                .buttonStyle(.plain)
                .help(command.summary)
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

    private func handleExternalChatCommand() {
        guard let command = appState.documentChatUICommand else {
            return
        }

        switch command {
        case .toggleHistory(let noteID):
            guard noteID == note.id else {
                return
            }
            historyVisible.toggle()
        case .focusComposer(let noteID):
            guard noteID == note.id else {
                return
            }
            historyVisible = false
            composerFocusRequestID += 1
        }
    }

    private func handleComposerFocusChanged(_ focused: Bool) {
        if focused {
            appState.focusedZone = .right
            appState.rightZoneLayer = .content
            appState.zoneTypingContext = .documentChatComposer
        } else if appState.zoneTypingContext == .documentChatComposer {
            appState.zoneTypingContext = nil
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
        let question = trimmedDraft
        guard !question.isEmpty else {
            return
        }

        if handleSlashCommand(question) {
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

    private func renameChat(to title: String) {
        DocumentChatCoordinator.renameChat(
            note,
            title: title,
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

    private func applySlashSuggestion(_ command: DocumentChatSlashCommand) {
        if command.requiresArgument {
            draft = command.syntax + " "
        } else {
            draft = command.syntax
            _ = handleSlashCommand(draft)
        }
    }

    @discardableResult
    private func handleSlashCommand(_ commandText: String) -> Bool {
        guard commandText.hasPrefix("/") else {
            return false
        }

        let body = String(commandText.dropFirst())
        let parts = body.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let rawCommand = parts.first?.lowercased() else {
            return true
        }

        let argument = parts.count > 1
            ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""

        guard let command = DocumentChatSlashCommand.resolve(rawCommand) else {
            appState.statusMessage = "Unknown command: /\(rawCommand)"
            return true
        }

        switch command {
        case .help:
            historyVisible = false
            draft = "/"
            appState.statusMessage = "Chat commands shown"
        case .new:
            draft = ""
            DocumentChatCoordinator.startNewChat(
                for: knowledgeObject,
                modelContext: modelContext,
                appState: appState
            )
        case .history:
            draft = ""
            historyVisible = true
            appState.statusMessage = "Showing closed chats"
        case .resume:
            draft = ""
            if argument.isEmpty {
                historyVisible = true
                appState.statusMessage = "Showing closed chats"
            } else {
                openClosedChat(matching: argument)
            }
        case .switchTab:
            draft = ""
            openChatTab(matching: argument)
        case .rename:
            guard !argument.isEmpty else {
                appState.statusMessage = "Use /rename <title>"
                return true
            }
            renameChat(to: argument)
            draft = ""
        case .delete:
            draft = ""
            deleteChat()
        case .regenerate:
            draft = ""
            DocumentChatCoordinator.regenerateLastAnswer(
                note: note,
                knowledgeObject: knowledgeObject,
                modelContext: modelContext,
                appState: appState
            )
        case .attach:
            draft = ""
            composerAttachments.append(contentsOf: DocumentChatAttachmentService.pickAttachments(appState: appState))
        case .expand:
            draft = ""
            if !isExpanded {
                toggleFullScreen()
            }
        case .collapse:
            draft = ""
            if isExpanded {
                toggleFullScreen()
            }
        case .clearSelection:
            draft = ""
            appState.clearDocumentChatComposerRequest(for: note.id)
            appState.statusMessage = "Cleared queued selection"
        }

        return true
    }

    private func openChatTab(matching argument: String) {
        guard !argument.isEmpty else {
            appState.statusMessage = "Use /switch <number|title>"
            return
        }

        if let index = Int(argument), index > 0, index <= openChatTabs.count {
            let tab = openChatTabs[index - 1]
            appState.selectedSelectionWorkItemID = tab.id
            appState.readerDetailVisible = true
            appState.rightZoneSection = nil
            appState.focusZone(.right)
            appState.statusMessage = "Opened \(tab.title)"
            return
        }

        let lowercased = argument.lowercased()
        guard let tab = openChatTabs.first(where: { $0.title.lowercased().contains(lowercased) }) else {
            appState.statusMessage = "No open chat matched '\(argument)'"
            return
        }

        appState.selectedSelectionWorkItemID = tab.id
        appState.readerDetailVisible = true
        appState.rightZoneSection = nil
        appState.focusZone(.right)
        appState.statusMessage = "Opened \(tab.title)"
    }

    private func openClosedChat(matching argument: String) {
        if let index = Int(argument), index > 0, index <= closedChats.count {
            let chat = closedChats[index - 1]
            appState.openDocumentChatTab(for: chat)
            historyVisible = false
            return
        }

        let lowercased = argument.lowercased()
        guard let chat = closedChats.first(where: { $0.title.lowercased().contains(lowercased) }) else {
            appState.statusMessage = "No closed chat matched '\(argument)'"
            return
        }

        appState.openDocumentChatTab(for: chat)
        historyVisible = false
    }
}

private enum DocumentChatSlashCommand: String, CaseIterable, Identifiable {
    case help
    case new
    case history
    case resume
    case switchTab = "switch"
    case rename
    case delete
    case regenerate
    case attach
    case expand
    case collapse
    case clearSelection = "clearselection"

    var id: String { rawValue }

    var command: String { rawValue }

    var syntax: String {
        switch self {
        case .help: "/help"
        case .new: "/new"
        case .history: "/history"
        case .resume: "/resume <number|title>"
        case .switchTab: "/switch <number|title>"
        case .rename: "/rename <title>"
        case .delete: "/delete"
        case .regenerate: "/regenerate"
        case .attach: "/attach"
        case .expand: "/expand"
        case .collapse: "/collapse"
        case .clearSelection: "/clearselection"
        }
    }

    var summary: String {
        switch self {
        case .help: "Show available chat commands."
        case .new: "Start a new chat tab for this document."
        case .history: "Open the closed-chat history list."
        case .resume: "Reopen a closed chat by index or title."
        case .switchTab: "Switch to another open chat tab."
        case .rename: "Rename the current chat tab."
        case .delete: "Delete the current chat."
        case .regenerate: "Regenerate the latest assistant answer."
        case .attach: "Attach files to the next message."
        case .expand: "Expand the current chat to full screen."
        case .collapse: "Return the chat from full screen."
        case .clearSelection: "Remove the queued PDF selection context."
        }
    }

    var aliases: [String] {
        switch self {
        case .switchTab:
            ["tab", "tabs"]
        case .clearSelection:
            ["clearselection", "clear", "selection"]
        case .resume:
            ["open"]
        default:
            []
        }
    }

    var requiresArgument: Bool {
        switch self {
        case .resume, .switchTab, .rename:
            return true
        default:
            return false
        }
    }

    static func resolve(_ rawValue: String) -> DocumentChatSlashCommand? {
        allCases.first { command in
            command.command == rawValue || command.aliases.contains(rawValue)
        }
    }
}

private struct ChatComposerTextView: NSViewRepresentable {
    @Binding var text: String
    let focusRequestID: Int
    let onFocusChanged: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onFocusChanged: onFocusChanged)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFindBar = false
        textView.font = NSFont.preferredFont(forTextStyle: .body)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 6, height: 8)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.string = text

        context.coordinator.textView = textView
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else {
            return
        }

        if textView.string != text {
            textView.string = text
        }

        if context.coordinator.lastFocusRequestID != focusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            textView.window?.makeFirstResponder(textView)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        let onFocusChanged: (Bool) -> Void
        weak var textView: NSTextView?
        var lastFocusRequestID = 0

        init(text: Binding<String>, onFocusChanged: @escaping (Bool) -> Void) {
            _text = text
            self.onFocusChanged = onFocusChanged
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }

            let updated = textView.string
            if updated != text {
                text = updated
            }
        }

        func textDidBeginEditing(_ notification: Notification) {
            onFocusChanged(true)
        }

        func textDidEndEditing(_ notification: Notification) {
            onFocusChanged(false)
        }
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

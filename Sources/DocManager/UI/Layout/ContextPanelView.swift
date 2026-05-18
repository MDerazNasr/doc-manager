import SwiftUI
import SwiftData

struct ContextPanelView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

    private var selectedKnowledgeObject: KnowledgeObject? {
        guard let selectedID = appState.selectedKnowledgeObjectID else {
            return nil
        }

        return knowledgeObjects.first { $0.id == selectedID }
    }

    private var noteTabs: [SelectionWorkItem] {
        appState.selectionWorkItems.filter { item in
            item.kind == .documentNote || item.kind == .explanation || item.kind == .documentChat
        }
    }

    private var selectedNoteTab: SelectionWorkItem? {
        guard let selectedID = appState.selectedSelectionWorkItemID else {
            return nil
        }

        return noteTabs.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            tabBar

            AppDivider()

            Group {
                if let selectedNoteTab {
                    SelectionWorkItemContentView(
                        item: selectedNoteTab,
                        knowledgeObject: selectedKnowledgeObject
                    )
                } else {
                    contextTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(AppColor.panelBackground)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.small) {
                Button {
                    appState.selectContextPanelTab()
                } label: {
                    HStack(spacing: AppSpacing.xsmall) {
                        Image(systemName: "sidebar.right")
                            .frame(width: 14)
                        Text("Context")
                            .font(AppText.caption)
                    }
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 7)
                    .appPill(selected: selectedNoteTab == nil)
                }
                .buttonStyle(.plain)

                ForEach(noteTabs) { item in
                    HStack(spacing: AppSpacing.xsmall) {
                        Button {
                            appState.selectedSelectionWorkItemID = item.id
                            appState.contextPanelVisible = true
                            appState.statusMessage = "Opened \(item.title)"
                        } label: {
                            HStack(spacing: AppSpacing.xsmall) {
                                Image(systemName: item.kind.symbolName)
                                    .frame(width: 14)
                                Text(item.title)
                                    .font(AppText.caption)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, AppSpacing.small)
                            .padding(.vertical, 7)
                            .appPill(selected: item.id == selectedNoteTab?.id)
                        }
                        .buttonStyle(.plain)

                        Button {
                            appState.closeSelectionWorkItem(item)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Close tab")
                    }
                    .padding(.trailing, AppSpacing.xsmall)
                }
            }
            .padding(AppSpacing.medium)
        }
    }

    private var contextTabContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                PanelHeader(title: "Context")

                if let object = selectedKnowledgeObject {
                    VStack(alignment: .leading, spacing: AppSpacing.small) {
                        Text(object.title)
                            .font(.subheadline.weight(.semibold))

                        HStack(spacing: AppSpacing.xsmall) {
                            contextChip(object.kind.rawValue, symbolName: "doc.text")
                            contextChip(object.readingStatus.rawValue, symbolName: "circle.dotted")
                        }

                        Label(textExtractionLabel(for: object), systemImage: "text.page")
                            .font(AppText.caption)
                            .foregroundStyle(.secondary)

                        if !object.tags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: AppSpacing.xsmall) {
                                    ForEach(object.tags.prefix(6)) { tag in
                                        Text(tag.name)
                                            .font(AppText.monoCaption)
                                            .foregroundStyle(Color.accentColor)
                                            .padding(.horizontal, AppSpacing.small)
                                            .padding(.vertical, 4)
                                            .background(Color.accentColor.opacity(0.10))
                                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
                                    }
                                }
                            }
                        }

                        Text(object.summary.isEmpty ? "Metadata, notes, related items, and contextual AI will live in this panel." : object.summary)
                            .font(AppText.body)
                            .foregroundStyle(.secondary)

                        HStack(spacing: AppSpacing.small) {
                            Button {
                                DocumentChatCoordinator.openTab(
                                    for: object,
                                    modelContext: modelContext,
                                    appState: appState
                                )
                            } label: {
                                Label("Ask Document", systemImage: "message")
                                    .padding(.horizontal, AppSpacing.small)
                                    .padding(.vertical, 6)
                                    .appPill()
                            }
                            .buttonStyle(.plain)

                            Button {
                                DocumentExportService.export(selectedKnowledgeObject, format: .markdown, appState: appState)
                            } label: {
                                Label("Export Markdown", systemImage: "square.and.arrow.up")
                                    .padding(.horizontal, AppSpacing.small)
                                    .padding(.vertical, 6)
                                    .appPill()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(AppSpacing.medium)
                    .appCard()
                } else {
                    Text("Select a knowledge object to inspect context.")
                        .font(AppText.body)
                        .foregroundStyle(.secondary)
                }

                AppDivider()

                PDFSelectionPanelView(knowledgeObject: selectedKnowledgeObject)

                AppDivider()

                AnnotationPanelView(knowledgeObject: selectedKnowledgeObject)

                AppDivider()

                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    SectionLabel(title: "Last Import")

                    Text(appState.lastImportDiagnostic)
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(5)
                }

                AppDivider()

                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    SectionLabel(title: "Next Surfaces")

                    Label("Metadata", systemImage: "tag")
                    Label("Linked notes", systemImage: "link")
                    Label("AI actions", systemImage: "sparkles")
                }
                .font(AppText.body)

                Button {
                    extractTextForSelectedObject()
                } label: {
                    Label("Extract Text", systemImage: "text.page.badge.magnifyingglass")
                }
                .disabled(selectedKnowledgeObject?.hasLocalPDF != true)
            }
            .padding(AppSpacing.large)
        }
    }

    @ViewBuilder
    private func contextChip(_ text: String, symbolName: String) -> some View {
        Label(text, systemImage: symbolName)
            .font(AppText.monoCaption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 4)
            .background(AppColor.subtleFill)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }

    private func textExtractionLabel(for object: KnowledgeObject) -> String {
        let pageText = object.pageCount > 0 ? "\(object.pageCount) pages" : "No page count"
        let characterText = object.extractedText.isEmpty ? "no text" : "\(object.extractedText.count) chars"
        return "\(object.textExtractionStatus.rawValue) · \(pageText) · \(characterText)"
    }

    private func extractTextForSelectedObject() {
        guard let selectedKnowledgeObject else {
            return
        }

        PDFTextExtractionService.extractText(from: selectedKnowledgeObject, modelContext: modelContext)

        do {
            try modelContext.save()
            appState.statusMessage = "Extracted text from \(selectedKnowledgeObject.title)"
        } catch {
            appState.statusMessage = "Text extracted, but save failed: \(error.localizedDescription)"
        }
    }
}

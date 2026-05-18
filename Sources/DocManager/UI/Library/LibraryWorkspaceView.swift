import SwiftData
import SwiftUI

struct LibraryWorkspaceView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]
    @Query(sort: \ImportRecord.createdAt, order: .reverse) private var importRecords: [ImportRecord]

    private var filteredObjects: [KnowledgeObject] {
        let query = appState.librarySearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return knowledgeObjects
        }

        return knowledgeObjects.filter { object in
            [
                object.title,
                object.detail,
                object.summary,
                object.extractedText,
                object.tags.map(\.name).joined(separator: " ")
            ]
            .joined(separator: " ")
            .localizedCaseInsensitiveContains(query)
        }
    }

    private var libraryColumns: [GridItem] {
        [
            GridItem(.adaptive(minimum: 280, maximum: 380), spacing: AppSpacing.large, alignment: .top)
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                HStack(alignment: .top, spacing: AppSpacing.large) {
                    PanelHeader(
                        title: "Library",
                        subtitle: "\(knowledgeObjects.count) documents and saved notes"
                    )

                    Spacer()

                    HStack(spacing: AppSpacing.small) {
                        HStack(spacing: AppSpacing.xsmall) {
                            ForEach(LibraryPresentation.allCases) { presentation in
                                Button {
                                    appState.libraryPresentation = presentation
                                } label: {
                                    Image(systemName: presentation.symbolName)
                                        .font(.system(size: 14, weight: .medium))
                                        .frame(width: 30, height: 30)
                                        .contentShape(Rectangle())
                                        .appPill(selected: appState.libraryPresentation == presentation)
                                }
                                .buttonStyle(.plain)
                                .help("\(presentation.title) view")
                            }
                        }

                        AdaptiveToolbarButton(title: "Import PDF", symbolName: "doc.badge.plus", helpText: "Import PDF") {
                            PDFImportService.importPDFs(modelContext: modelContext, appState: appState)
                        }

                        AdaptiveToolbarButton(title: "Import Link", symbolName: "link.badge.plus", helpText: "Import link") {
                            LinkImportService.importLink(modelContext: modelContext, appState: appState)
                        }
                    }
                }

                HStack(spacing: AppSpacing.small) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField("Search titles, summaries, notes, or remembered phrases", text: $appState.librarySearchText)
                        .textFieldStyle(.plain)
                        .onSubmit {
                            appState.select(.search)
                        }
                }
                .padding(.horizontal, AppSpacing.medium)
                .padding(.vertical, 10)
                .background(AppColor.fieldBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: AppRadius.large)
                        .stroke(AppColor.borderMuted, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))

                if !appState.lastImportDiagnostic.isEmpty {
                    Text(appState.lastImportDiagnostic)
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .padding(AppSpacing.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .appCard()
                }

                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    SectionLabel(title: appState.librarySearchText.isEmpty ? "Documents" : "Matches")

                    if filteredObjects.isEmpty {
                        ReaderEmptyState(
                            title: "No Documents",
                            message: "Import a PDF or link to create the first library record.",
                            symbolName: "books.vertical"
                        )
                    } else if appState.libraryPresentation == .grid {
                        LazyVGrid(columns: libraryColumns, spacing: AppSpacing.large) {
                            ForEach(filteredObjects) { object in
                                LibraryObjectCard(
                                    object: object,
                                    isSelected: object.id == appState.selectedKnowledgeObjectID,
                                    compact: false
                                )
                            }
                        }
                    } else {
                        LazyVStack(alignment: .leading, spacing: AppSpacing.medium) {
                            ForEach(filteredObjects) { object in
                                LibraryObjectCard(
                                    object: object,
                                    isSelected: object.id == appState.selectedKnowledgeObjectID,
                                    compact: true
                                )
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    SectionLabel(title: "Recent Imports")

                    if importRecords.isEmpty {
                        Text("No import records yet.")
                            .font(AppText.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(importRecords.prefix(8)) { record in
                            LibraryImportRecordCard(record: record)
                        }
                    }
                }
            }
            .padding(AppSpacing.xlarge)
        }
    }
}

private struct LibraryObjectCard: View {
    @EnvironmentObject private var appState: AppState
    let object: KnowledgeObject
    let isSelected: Bool
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            HStack(alignment: .top, spacing: AppSpacing.small) {
                Image(systemName: object.hasLocalPDF ? "doc.richtext" : "doc.text")
                    .font(.system(size: compact ? 18 : 20, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: compact ? 24 : 28)

                VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                    HStack(alignment: .top, spacing: AppSpacing.small) {
                        Text(object.title)
                            .font(AppText.row.weight(.semibold))
                            .lineLimit(compact ? 1 : 2)

                        Spacer(minLength: AppSpacing.small)

                        metadataChip(object.kind.rawValue, tint: .secondary)
                        metadataChip(object.readingStatus.rawValue, tint: isSelected ? .accentColor : .secondary)
                    }

                    Text(sourceLabel)
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if !object.summary.isEmpty {
                Text(object.summary)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(compact ? 2 : 3)
            }

            if !object.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppSpacing.xsmall) {
                        ForEach(object.tags.prefix(compact ? 4 : 6)) { tag in
                            metadataChip(tag.name, tint: .accentColor)
                        }
                    }
                }
            }

            HStack(spacing: AppSpacing.small) {
                statChip("\(pageCountLabel)", symbolName: "doc.text")
                statChip("\(wordCountLabel)", symbolName: "textformat.abc")
                statChip("\(object.notes.count) notes", symbolName: "note.text")
            }

            HStack(spacing: AppSpacing.small) {
                AdaptiveToolbarButton(title: "Open", symbolName: "arrow.up.forward.square", helpText: "Open in reader") {
                    appState.openInReader(object)
                }

                if !object.extractedText.isEmpty {
                    AdaptiveToolbarButton(title: "Search Text", symbolName: "magnifyingglass", helpText: "Open search for this document") {
                        appState.librarySearchText = object.title
                        appState.select(.search)
                    }
                }
            }
        }
        .padding(AppSpacing.medium)
        .appCard(selected: isSelected)
    }

    private var sourceLabel: String {
        if let sourceURL = object.sourceURL {
            return sourceURL.host?.replacingOccurrences(of: "www.", with: "") ?? sourceURL.absoluteString
        }

        return object.detail
    }

    private var pageCountLabel: String {
        if object.pageCount > 0 {
            return "\(object.pageCount) pages"
        }

        return "Text"
    }

    private var wordCountLabel: String {
        let words = object.extractedText.split { $0.isWhitespace || $0.isNewline }.count
        if words > 0 {
            return "\(words) words"
        }

        return "No text"
    }

    @ViewBuilder
    private func metadataChip(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(AppText.monoCaption)
            .foregroundStyle(tint)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 4)
            .background(tint.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }

    @ViewBuilder
    private func statChip(_ text: String, symbolName: String) -> some View {
        Label(text, systemImage: symbolName)
            .font(AppText.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 4)
            .background(AppColor.subtleFill)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }
}

private struct LibraryImportRecordCard: View {
    @EnvironmentObject private var appState: AppState
    let record: ImportRecord

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            Image(systemName: record.status == .completed ? "checkmark.circle" : "exclamationmark.triangle")
                .foregroundStyle(record.status == .completed ? .green : .red)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                Text(record.knowledgeObject?.title ?? recordSourceTitle)
                    .font(AppText.row)
                    .lineLimit(1)

                Text(detailText)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            if let object = record.knowledgeObject {
                AdaptiveToolbarButton(title: "Open", symbolName: "arrow.up.forward.square", helpText: "Open in reader") {
                    appState.openInReader(object)
                }
            }
        }
        .padding(AppSpacing.medium)
        .appCard()
    }

    private var detailText: String {
        if let errorMessage = record.errorMessage, !errorMessage.isEmpty {
            return "\(record.status.rawValue) · \(errorMessage)"
        }

        if let object = record.knowledgeObject {
            return "\(record.status.rawValue) · \(object.detail)"
        }

        return "\(record.status.rawValue) · \(record.source)"
    }

    private var recordSourceTitle: String {
        if let url = URL(string: record.source), url.scheme != nil {
            return url.host?.replacingOccurrences(of: "www.", with: "") ?? record.source
        }

        return URL(fileURLWithPath: record.source).lastPathComponent
    }
}

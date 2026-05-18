import SwiftData
import SwiftUI

struct LibrarySearchView: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

    private var results: [SearchResult] {
        let query = appState.librarySearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return knowledgeObjects.map { object in
                SearchResult(object: object, score: 0, snippet: object.summary.isEmpty ? object.detail : object.summary)
            }
        }

        return knowledgeObjects.compactMap { object in
            let haystacks = [
                object.title,
                object.detail,
                object.summary,
                object.extractedText,
                object.tags.map(\.name).joined(separator: " ")
            ]

            let joined = haystacks.joined(separator: "\n")
            guard joined.localizedCaseInsensitiveContains(query) else {
                return nil
            }

            let score = scoreMatch(query: query, object: object)
            let snippet = snippetForMatch(query: query, object: object)
            return SearchResult(object: object, score: score, snippet: snippet)
        }
        .sorted { lhs, rhs in
            if lhs.score == rhs.score {
                return lhs.object.updatedAt > rhs.object.updatedAt
            }
            return lhs.score > rhs.score
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            HStack(spacing: AppSpacing.small) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Search titles, notes, summaries, or remembered text", text: $appState.librarySearchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, AppSpacing.medium)
            .padding(.vertical, 10)
            .background(AppColor.fieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))

            Text(appState.librarySearchText.isEmpty
                 ? "Search exact phrases from titles, summaries, notes, or extracted document text."
                 : "\(results.count) matches")
                .font(AppText.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                LazyVStack(spacing: AppSpacing.medium) {
                    if results.isEmpty {
                        ReaderEmptyState(
                            title: "No Results",
                            message: "Search matches exact local document text, metadata, and notes. Semantic search can come later.",
                            symbolName: "magnifyingglass"
                        )
                    } else {
                        ForEach(results) { result in
                            SearchResultCard(result: result)
                        }
                    }
                }
            }
        }
        .padding(AppSpacing.xlarge)
    }

    private func scoreMatch(query: String, object: KnowledgeObject) -> Int {
        var score = 0
        if object.title.localizedCaseInsensitiveContains(query) { score += 80 }
        if object.summary.localizedCaseInsensitiveContains(query) { score += 40 }
        if object.detail.localizedCaseInsensitiveContains(query) { score += 20 }
        if object.extractedText.localizedCaseInsensitiveContains(query) { score += 60 }
        if object.notes.contains(where: { $0.markdown.localizedCaseInsensitiveContains(query) }) { score += 45 }
        return score
    }

    private func snippetForMatch(query: String, object: KnowledgeObject) -> String {
        if let snippet = excerpt(from: object.summary, query: query) { return snippet }
        if let snippet = excerpt(from: object.extractedText, query: query) { return snippet }
        if let snippet = object.notes.compactMap({ excerpt(from: $0.markdown, query: query) }).first { return snippet }
        if let snippet = excerpt(from: object.detail, query: query) { return snippet }
        return object.summary.isEmpty ? object.detail : object.summary
    }

    private func excerpt(from source: String, query: String) -> String? {
        guard !source.isEmpty,
              let range = source.range(of: query, options: .caseInsensitive) else {
            return nil
        }

        let nsString = source as NSString
        let matchRange = NSRange(range, in: source)
        let start = max(0, matchRange.location - 80)
        let end = min(nsString.length, matchRange.location + matchRange.length + 120)
        let excerptRange = NSRange(location: start, length: end - start)
        let excerpt = nsString.substring(with: excerptRange)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return start > 0 ? "…\(excerpt)" : excerpt
    }
}

private struct SearchResult: Identifiable {
    let object: KnowledgeObject
    let score: Int
    let snippet: String

    var id: UUID { object.id }
}

private struct SearchResultCard: View {
    @EnvironmentObject private var appState: AppState
    let result: SearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack(alignment: .top, spacing: AppSpacing.small) {
                Image(systemName: result.object.hasLocalPDF ? "doc.richtext" : "doc.text")
                    .foregroundStyle(.secondary)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
                    Text(result.object.title)
                        .font(AppText.row.weight(.semibold))

                    Text(result.object.detail)
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                AdaptiveToolbarButton(title: "Open", symbolName: "arrow.up.forward.square", helpText: "Open in reader") {
                    appState.openInReader(result.object)
                }
            }

            Text(result.snippet)
                .font(AppText.body)
                .foregroundStyle(.secondary)
                .lineLimit(4)

            HStack(spacing: AppSpacing.small) {
                Text(result.object.readingStatus.rawValue)
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.secondary)
                Text("\(result.object.extractedText.split { $0.isWhitespace || $0.isNewline }.count) words indexed")
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(AppSpacing.medium)
        .appCard(selected: result.object.id == appState.selectedKnowledgeObjectID)
    }
}

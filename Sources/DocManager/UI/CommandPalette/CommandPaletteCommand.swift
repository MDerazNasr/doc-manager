import Foundation

struct CommandPaletteCommand: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbolName: String
    let keywords: [String]
    let action: @MainActor () -> Void

    func matches(_ query: String) -> Bool {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedQuery.isEmpty else {
            return true
        }

        let searchableText = ([title, subtitle] + keywords)
            .joined(separator: " ")
            .lowercased()

        return searchableText.contains(normalizedQuery)
    }
}

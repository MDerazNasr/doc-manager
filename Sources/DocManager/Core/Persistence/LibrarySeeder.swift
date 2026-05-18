import SwiftData

@MainActor
enum LibrarySeeder {
    static func seed(in modelContext: ModelContext) -> [KnowledgeObject] {
        let paper = KnowledgeObject(
            title: "Attention Is All You Need",
            detail: "Paper · transformer architecture",
            kind: .paper,
            summary: "Seed paper used to exercise the local library shell.",
            readingStatus: .reading
        )

        let scaling = KnowledgeObject(
            title: "Scaling Laws for Neural Language Models",
            detail: "Paper · model behavior",
            kind: .paper,
            summary: "Seed paper for model behavior and research comparison workflows.",
            readingStatus: .unread
        )

        let transcript = KnowledgeObject(
            title: "Lecture transcript: retrieval systems",
            detail: "Transcript · 01:12:43",
            kind: .transcript,
            summary: "Seed transcript for later transcript reader and timestamp navigation work.",
            readingStatus: .annotated
        )

        let systemsTag = Tag(name: "systems")
        let aiTag = Tag(name: "ai")
        let seedCollection = KnowledgeCollection(name: "Reading Queue", symbolName: "tray.full")

        paper.tags = [aiTag]
        scaling.tags = [aiTag]
        transcript.tags = [systemsTag]
        seedCollection.knowledgeObjects = [paper, scaling, transcript]

        modelContext.insert(paper)
        modelContext.insert(scaling)
        modelContext.insert(transcript)
        modelContext.insert(systemsTag)
        modelContext.insert(aiTag)
        modelContext.insert(seedCollection)

        return [paper, scaling, transcript]
    }
}

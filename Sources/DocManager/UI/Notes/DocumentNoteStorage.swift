import AppKit
import Foundation

struct DocumentNoteSectionModel: Identifiable {
    let id: UUID
    let anchor: String
    var body: NSAttributedString
}

enum DocumentNoteStorage {
    private static let header = "# Document Note"

    static func sections(from note: ResearchNote) -> [DocumentNoteSectionModel] {
        if let richTextData = note.richTextData,
           let stored = decodeStoredSections(from: richTextData) {
            return stored
        }

        return legacySections(fromMarkdown: note.markdown)
    }

    static func appendPlainSection(to note: ResearchNote, anchor: String, body: String) {
        var sections = sections(from: note)
        sections.append(
            DocumentNoteSectionModel(
                id: UUID(),
                anchor: anchor,
                body: NSAttributedString(string: body)
            )
        )
        persist(sections: sections, to: note)
    }

    static func persist(sections: [DocumentNoteSectionModel], to note: ResearchNote) {
        note.richTextData = serializedData(from: sections)
        note.markdown = previewMarkdown(from: sections)
    }

    static func serializedData(from sections: [DocumentNoteSectionModel]) -> Data? {
        encodeStoredSections(sections)
    }

    static func previewMarkdown(from sections: [DocumentNoteSectionModel]) -> String {
        let body = sections
            .map { section in
                "@ref \(section.anchor)\n\(section.body.string)"
            }
            .joined(separator: "\n\n")

        guard body.isEmpty == false else {
            return "\(header)\n"
        }

        return "\(header)\n\n\(body)\n"
    }

    private static func decodeStoredSections(from data: Data) -> [DocumentNoteSectionModel]? {
        guard let payload = try? JSONDecoder().decode(DocumentNotePayload.self, from: data) else {
            return nil
        }

        return payload.sections.map { section in
            DocumentNoteSectionModel(
                id: section.id,
                anchor: section.anchor,
                body: attributedString(fromRTF: section.rtfData) ?? NSAttributedString(string: section.plainTextFallback)
            )
        }
    }

    private static func encodeStoredSections(_ sections: [DocumentNoteSectionModel]) -> Data? {
        let payload = DocumentNotePayload(
            version: 1,
            sections: sections.map { section in
                DocumentNoteStoredSection(
                    id: section.id,
                    anchor: section.anchor,
                    rtfData: section.body.rtfData() ?? Data(),
                    plainTextFallback: section.body.string
                )
            }
        )

        return try? JSONEncoder().encode(payload)
    }

    private static func legacySections(fromMarkdown markdown: String) -> [DocumentNoteSectionModel] {
        var parsedSections: [(anchor: String, body: String)] = []
        var currentAnchor: String?
        var currentLines: [String] = []

        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmedLine == header {
                continue
            }

            if trimmedLine.hasPrefix("@ref ") {
                appendLegacySection(anchor: currentAnchor, lines: currentLines, to: &parsedSections)
                currentAnchor = String(trimmedLine.dropFirst(5))
                currentLines = []
            } else if currentAnchor != nil {
                currentLines.append(line)
            }
        }

        appendLegacySection(anchor: currentAnchor, lines: currentLines, to: &parsedSections)

        return parsedSections.map { section in
            DocumentNoteSectionModel(
                id: UUID(),
                anchor: section.anchor,
                body: NSAttributedString(string: section.body)
            )
        }
    }

    private static func appendLegacySection(
        anchor: String?,
        lines: [String],
        to sections: inout [(anchor: String, body: String)]
    ) {
        guard let anchor else {
            return
        }

        sections.append((anchor: anchor, body: lines.joined(separator: "\n")))
    }

    private static func attributedString(fromRTF data: Data) -> NSAttributedString? {
        try? NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
    }
}

private struct DocumentNotePayload: Codable {
    let version: Int
    let sections: [DocumentNoteStoredSection]
}

private struct DocumentNoteStoredSection: Codable {
    let id: UUID
    let anchor: String
    let rtfData: Data
    let plainTextFallback: String
}

private extension NSAttributedString {
    func rtfData() -> Data? {
        try? data(
            from: NSRange(location: 0, length: length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
    }
}

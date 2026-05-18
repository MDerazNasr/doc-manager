import AppKit
import Foundation

@MainActor
enum DocumentExportService {
    enum ExportFormat: String, CaseIterable, Identifiable {
        case markdown
        case plainText
        case pdfCopy
        case notesRTF

        var id: String { rawValue }

        var title: String {
            switch self {
            case .markdown: "Markdown"
            case .plainText: "Plain Text"
            case .pdfCopy: "PDF Copy"
            case .notesRTF: "Notes RTF"
            }
        }

        var symbolName: String {
            switch self {
            case .markdown: "doc.plaintext"
            case .plainText: "text.alignleft"
            case .pdfCopy: "doc.richtext"
            case .notesRTF: "note.text"
            }
        }

        var fileExtension: String {
            switch self {
            case .markdown: "md"
            case .plainText: "txt"
            case .pdfCopy: "pdf"
            case .notesRTF: "rtf"
            }
        }
    }

    static func export(_ object: KnowledgeObject?, format: ExportFormat, appState: AppState) {
        guard let object else {
            appState.statusMessage = "Select a document before exporting"
            return
        }

        do {
            let panel = NSSavePanel()
            panel.title = "Export \(format.title)"
            panel.prompt = "Export"
            panel.nameFieldStringValue = "\(safeFilename(object.title)).\(format.fileExtension)"

            guard panel.runModal() == .OK, let destinationURL = panel.url else {
                appState.statusMessage = "Export cancelled"
                return
            }

            switch format {
            case .markdown:
                try markdown(for: object).write(to: destinationURL, atomically: true, encoding: .utf8)
            case .plainText:
                try plainText(for: object).write(to: destinationURL, atomically: true, encoding: .utf8)
            case .pdfCopy:
                try exportPDFCopy(for: object, to: destinationURL)
            case .notesRTF:
                try exportNotesRTF(for: object, to: destinationURL)
            }

            appState.statusMessage = "Exported \(object.title) as \(format.title)"
        } catch {
            appState.statusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private static func markdown(for object: KnowledgeObject) -> String {
        var lines: [String] = [
            "# \(object.title)",
            "",
            "- Type: \(object.kind.rawValue)",
            "- Status: \(object.readingStatus.rawValue)",
            "- Detail: \(object.detail)"
        ]

        if let sourceURL = object.sourceURL {
            lines.append("- Source: \(sourceURL.absoluteString)")
        }

        if !object.summary.isEmpty {
            lines += ["", "## Summary", "", object.summary]
        }

        if !object.extractedText.isEmpty {
            lines += ["", "## Extracted Text", "", object.extractedText]
        }

        appendNotesAndAnnotations(to: &lines, for: object)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func plainText(for object: KnowledgeObject) -> String {
        var lines: [String] = [
            object.title,
            "",
            object.summary,
            "",
            object.extractedText
        ]

        lines.removeAll(where: \.isEmpty)

        let notes = object.notes.sorted { $0.updatedAt > $1.updatedAt }
        if !notes.isEmpty {
            lines += ["", "Notes"]
            for note in notes {
                lines += ["", note.title, note.markdown]
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func exportPDFCopy(for object: KnowledgeObject, to destinationURL: URL) throws {
        guard let localFilePath = object.localFilePath else {
            throw NSError(domain: "Marginalia.Export", code: 1, userInfo: [NSLocalizedDescriptionKey: "No local PDF is available for this document"])
        }

        let sourceURL = URL(fileURLWithPath: localFilePath)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
    }

    private static func exportNotesRTF(for object: KnowledgeObject, to destinationURL: URL) throws {
        let string = notesBody(for: object)
        let attributed = NSAttributedString(string: string)
        guard let data = try? attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        ) else {
            throw NSError(domain: "Marginalia.Export", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not build RTF export"])
        }

        try data.write(to: destinationURL)
    }

    private static func notesBody(for object: KnowledgeObject) -> String {
        var lines = ["\(object.title)", ""]
        appendNotesAndAnnotations(to: &lines, for: object)
        return lines.joined(separator: "\n")
    }

    private static func appendNotesAndAnnotations(to lines: inout [String], for object: KnowledgeObject) {
        let sortedAnnotations = object.annotations.sorted { $0.updatedAt > $1.updatedAt }
        if !sortedAnnotations.isEmpty {
            lines += ["", "## Annotations"]

            for annotation in sortedAnnotations {
                lines += ["", "### \(annotation.kind.rawValue) · \(annotation.color.rawValue)"]
                if !annotation.selectedText.isEmpty { lines += ["", annotation.selectedText] }
                if !annotation.comment.isEmpty { lines += ["", annotation.comment] }
            }
        }

        let sortedNotes = object.notes.sorted { $0.updatedAt > $1.updatedAt }
        if !sortedNotes.isEmpty {
            lines += ["", "## Notes"]
            for note in sortedNotes {
                lines += ["", "### \(note.title)", "", note.markdown]
            }
        }
    }

    private static func safeFilename(_ value: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        return value
            .components(separatedBy: invalidCharacters)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

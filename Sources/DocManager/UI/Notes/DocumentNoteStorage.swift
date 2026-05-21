import AppKit
import Foundation

enum DocumentNoteStorage {
    private static let header = "# Document Note"

    static func attributedDocument(from note: ResearchNote) -> NSAttributedString {
        if let richTextData = note.richTextData {
            if let migratedSections = decodeStoredSections(from: richTextData) {
                return normalizedDocumentAppearance(joinedDocument(from: migratedSections))
            }

            if let attributed = attributedString(fromRTF: richTextData) {
                return normalizedDocumentAppearance(attributed)
            }
        }

        return normalizedDocumentAppearance(legacyDocument(fromMarkdown: note.markdown))
    }

    static func appendPlainSection(to note: ResearchNote, anchor: String, body: String) {
        let document = NSMutableAttributedString(attributedString: attributedDocument(from: note))
        if document.length > 0 {
            document.append(NSAttributedString(string: "\n\n"))
        }
        document.append(referenceBlock(anchor: anchor, body: NSAttributedString(string: body)))
        persist(document: document, to: note)
    }

    static func persist(document: NSAttributedString, to note: ResearchNote) {
        note.richTextData = serializedData(from: document)
        note.markdown = previewMarkdown(from: document)
    }

    static func serializedData(from document: NSAttributedString) -> Data? {
        normalizedDocumentAppearance(document).rtfData()
    }

    static func plainText(from note: ResearchNote) -> String {
        attributedDocument(from: note).string
    }

    static func previewMarkdown(from document: NSAttributedString) -> String {
        let visibleText = document.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard visibleText.isEmpty == false else {
            return "\(header)\n"
        }

        return "\(header)\n\n\(visibleText)\n"
    }

    static func anchorURLString(for anchor: String) -> String {
        "marginalia-anchor://\(anchor.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? anchor)"
    }

    static func anchor(fromLink link: Any) -> String? {
        let rawValue: String
        if let string = link as? String {
            rawValue = string
        } else if let url = link as? URL {
            rawValue = url.absoluteString
        } else {
            return nil
        }

        guard rawValue.hasPrefix("marginalia-anchor://") else {
            return nil
        }

        let encoded = String(rawValue.dropFirst("marginalia-anchor://".count))
        return encoded.removingPercentEncoding ?? encoded
    }

    private static func joinedDocument(from sections: [MigratedSection]) -> NSAttributedString {
        let document = NSMutableAttributedString()

        for (index, section) in sections.enumerated() {
            if index > 0 {
                document.append(NSAttributedString(string: "\n\n"))
            }
            document.append(referenceBlock(anchor: section.anchor, body: section.body))
        }

        return document
    }

    private static func legacyDocument(fromMarkdown markdown: String) -> NSAttributedString {
        var sections: [MigratedSection] = []
        var currentAnchor: String?
        var currentLines: [String] = []

        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmedLine == header {
                continue
            }

            if trimmedLine.hasPrefix("@ref ") {
                appendLegacySection(anchor: currentAnchor, lines: currentLines, to: &sections)
                currentAnchor = String(trimmedLine.dropFirst(5))
                currentLines = []
            } else if currentAnchor != nil {
                currentLines.append(line)
            } else if trimmedLine.isEmpty == false {
                currentLines.append(line)
            }
        }

        appendLegacySection(anchor: currentAnchor, lines: currentLines, to: &sections)

        if sections.isEmpty {
            return NSAttributedString(string: markdown
                .replacingOccurrences(of: "\(header)\n\n", with: "")
                .replacingOccurrences(of: "\(header)\n", with: "")
            )
        }

        return joinedDocument(from: sections)
    }

    private static func referenceBlock(anchor: String, body: NSAttributedString) -> NSAttributedString {
        let mutable = NSMutableAttributedString(attributedString: body)
        if containsReferenceLink(in: mutable, anchor: anchor) {
            return mutable
        }

        let reference = NSMutableAttributedString(
            string: referenceLinkTitle(for: anchor),
            attributes: [
                .foregroundColor: NSColor.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .link: anchorURLString(for: anchor)
            ]
        )
        reference.append(NSAttributedString(string: "\n\n"))
        reference.append(mutable)
        return reference
    }

    private static func containsReferenceLink(in text: NSAttributedString, anchor: String) -> Bool {
        var found = false
        text.enumerateAttribute(.link, in: NSRange(location: 0, length: min(text.length, 160)), options: []) { value, _, stop in
            guard let value else {
                return
            }

            if self.anchor(fromLink: value) == anchor {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    private static func referenceLinkTitle(for anchor: String) -> String {
        if anchor.hasPrefix("page:") {
            let pagePart = anchor.split(separator: ";").first.map(String.init) ?? ""
            if let pageNumber = Int(pagePart.replacingOccurrences(of: "page:", with: "")), pageNumber > 0 {
                return "Source: Page \(pageNumber)"
            }
        }

        if anchor.hasPrefix("pages:") {
            let pageText = anchor
                .replacingOccurrences(of: "pages:", with: "")
                .split(separator: ",")
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            if let pageText, let pageNumber = Int(pageText), pageNumber > 0 {
                return "Source: Page \(pageNumber)"
            }
        }

        return "Source Link"
    }

    private static func appendLegacySection(
        anchor: String?,
        lines: [String],
        to sections: inout [MigratedSection]
    ) {
        guard let anchor else {
            if lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
                sections.append(MigratedSection(anchor: "document-note", body: NSAttributedString(string: lines.joined(separator: "\n"))))
            }
            return
        }

        sections.append(MigratedSection(anchor: anchor, body: NSAttributedString(string: lines.joined(separator: "\n"))))
    }

    private static func decodeStoredSections(from data: Data) -> [MigratedSection]? {
        guard let payload = try? JSONDecoder().decode(DocumentNotePayload.self, from: data) else {
            return nil
        }

        return payload.sections.map { section in
            MigratedSection(
                anchor: section.anchor,
                body: attributedString(fromRTF: section.rtfData) ?? NSAttributedString(string: section.plainTextFallback)
            )
        }
    }

    private static func attributedString(fromRTF data: Data) -> NSAttributedString? {
        try? NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
    }

    private static func normalizedDocumentAppearance(_ document: NSAttributedString) -> NSAttributedString {
        let mutable = NSMutableAttributedString(attributedString: document)
        let fullRange = NSRange(location: 0, length: mutable.length)

        mutable.beginEditing()
        mutable.enumerateAttributes(in: fullRange, options: []) { attributes, range, _ in
            if attributes[.foregroundColor] == nil {
                mutable.addAttribute(.foregroundColor, value: NSColor.labelColor, range: range)
            }

            if attributes[.font] == nil {
                mutable.addAttribute(.font, value: NSFont.preferredFont(forTextStyle: .body), range: range)
            }
        }
        mutable.endEditing()

        return mutable
    }
}

private struct MigratedSection {
    let anchor: String
    let body: NSAttributedString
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

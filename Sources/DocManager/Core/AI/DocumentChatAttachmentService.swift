import AppKit
import Foundation
import PDFKit

@MainActor
enum DocumentChatAttachmentService {
    static func pickAttachments(appState: AppState) -> [DocumentChatAttachment] {
        let panel = NSOpenPanel()
        panel.title = "Attach Files"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK else {
            appState.statusMessage = "Attachment selection cancelled"
            return []
        }

        let attachments = panel.urls.map(makeAttachment)
        appState.statusMessage = attachments.isEmpty
            ? "No attachments added"
            : "Attached \(attachments.count) file\(attachments.count == 1 ? "" : "s")"
        return attachments
    }

    static func open(_ attachment: DocumentChatAttachment, appState: AppState) {
        let url = URL(fileURLWithPath: attachment.filePath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            appState.statusMessage = "Attachment is no longer available"
            return
        }

        NSWorkspace.shared.open(url)
    }

    private static func makeAttachment(from url: URL) -> DocumentChatAttachment {
        DocumentChatAttachment(
            id: UUID(),
            displayName: url.lastPathComponent,
            filePath: url.path,
            kindLabel: kindLabel(for: url),
            extractedText: extractedText(for: url)
        )
    }

    private static func kindLabel(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        return switch ext {
        case "pdf":
            "PDF"
        case "txt", "md", "markdown", "csv", "json", "xml", "yaml", "yml":
            "Text"
        case "png", "jpg", "jpeg", "gif", "webp", "heic":
            "Image"
        default:
            ext.isEmpty ? "File" : ext.uppercased()
        }
    }

    private static func extractedText(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()

        if ext == "pdf", let document = PDFDocument(url: url) {
            return trimmed(document.string ?? "", maxCharacters: 12_000)
        }

        if ["txt", "md", "markdown", "csv", "json", "xml", "yaml", "yml"].contains(ext),
           let contents = try? String(contentsOf: url, encoding: .utf8) {
            return trimmed(contents, maxCharacters: 12_000)
        }

        if ["png", "jpg", "jpeg", "gif", "webp", "heic"].contains(ext) {
            return "[Image attachment: \(url.lastPathComponent)]"
        }

        return "[Attached file: \(url.lastPathComponent)]"
    }

    private static func trimmed(_ text: String, maxCharacters: Int) -> String {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.count > maxCharacters else {
            return normalized
        }

        let endIndex = normalized.index(normalized.startIndex, offsetBy: maxCharacters)
        return String(normalized[..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

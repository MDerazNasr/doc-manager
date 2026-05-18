import Foundation
import SwiftData

@MainActor
enum CommandPaletteCommands {
    static func build(
        appState: AppState,
        modelContext: ModelContext,
        knowledgeObjects: [KnowledgeObject]
    ) -> [CommandPaletteCommand] {
        var commands: [CommandPaletteCommand] = []

        commands += WorkspaceSection.allCases.map { section in
            CommandPaletteCommand(
                id: "open-section-\(section.rawValue)",
                title: "Open \(section.title)",
                subtitle: "Navigate to \(section.title)",
                symbolName: section.symbolName,
                keywords: ["navigate", "workspace", section.rawValue]
            ) {
                appState.select(section)
            }
        }

        commands += knowledgeObjects.map { object in
            CommandPaletteCommand(
                id: "open-object-\(object.id.uuidString)",
                title: "Open \(object.title)",
                subtitle: object.detail,
                symbolName: "doc.text",
                keywords: [
                    object.kind.rawValue,
                    "document",
                    "library",
                    object.readingStatus.rawValue
                ]
            ) {
                appState.select(object)
            }
        }

        commands += [
            CommandPaletteCommand(
                id: "toggle-reader-detail",
                title: "Toggle Reader Detail Pane",
                subtitle: "Show or hide notes, chat, and document work tabs",
                symbolName: "sidebar.trailing",
                keywords: ["layout", "panel", "detail", "focus"]
            ) {
                appState.toggleReaderDetailPane()
            },
            CommandPaletteCommand(
                id: "open-settings",
                title: "Open Settings",
                subtitle: "Adjust appearance and library presentation",
                symbolName: "gearshape",
                keywords: ["settings", "theme", "appearance", "dark", "light"]
            ) {
                appState.openSettings()
            },
            CommandPaletteCommand(
                id: "mode-navigation",
                title: "Switch to Navigation Mode",
                subtitle: "Use keyboard navigation shortcuts",
                symbolName: "arrow.up.and.down.and.arrow.left.and.right",
                keywords: ["vim", "normal", "nav"]
            ) {
                appState.setMode(.navigation)
            },
            CommandPaletteCommand(
                id: "mode-selection",
                title: "Switch to Selection Mode",
                subtitle: "Prepare for text and object selection workflows",
                symbolName: "selection.pin.in.out",
                keywords: ["vim", "visual", "select"]
            ) {
                appState.setMode(.selection)
            },
            CommandPaletteCommand(
                id: "mode-annotation",
                title: "Switch to Annotation Mode",
                subtitle: "Prepare highlights, comments, and markup",
                symbolName: "highlighter",
                keywords: ["highlight", "note", "markup"]
            ) {
                appState.setMode(.annotation)
            },
            CommandPaletteCommand(
                id: "mode-insert",
                title: "Switch to Insert Mode",
                subtitle: "Prepare note and text entry workflows",
                symbolName: "text.cursor",
                keywords: ["write", "edit", "note"]
            ) {
                appState.setMode(.insert)
            },
            CommandPaletteCommand(
                id: "import-pdf",
                title: "Import PDF",
                subtitle: "Copy PDFs into local storage and add them to the library",
                symbolName: "doc.badge.plus",
                keywords: ["pdf", "ingest", "file", "add"]
            ) {
                PDFImportService.importPDFs(modelContext: modelContext, appState: appState)
            },
            CommandPaletteCommand(
                id: "import-link",
                title: "Import Link",
                subtitle: "Ingest a PDF, arXiv page, DOI, or article URL",
                symbolName: "link.badge.plus",
                keywords: ["url", "link", "article", "arxiv", "doi", "ingest"]
            ) {
                LinkImportService.importLink(modelContext: modelContext, appState: appState)
            },
            CommandPaletteCommand(
                id: "import-project-spec-pdf",
                title: "Import Project Spec PDF",
                subtitle: "Developer smoke test using the bundled project spec",
                symbolName: "doc.badge.plus",
                keywords: ["debug", "test", "spec", "pdf"]
            ) {
                let url = URL(fileURLWithPath: "/Users/mderaznasr/conductor/workspaces/doc-manager/seattle/Mac App Project Spec.pdf")
                PDFImportService.importPDFs(from: [url], modelContext: modelContext, appState: appState)
            },
            CommandPaletteCommand(
                id: "ask-document",
                title: "Ask Document",
                subtitle: "Open a persistent chat tab for the selected document",
                symbolName: "message",
                keywords: ["ai", "question", "chat", "document"]
            ) {
                guard let selectedObject = knowledgeObjects.first(where: { $0.id == appState.selectedKnowledgeObjectID }) else {
                    appState.statusMessage = "Select a document before opening chat"
                    return
                }

                DocumentChatCoordinator.openTab(
                    for: selectedObject,
                    modelContext: modelContext,
                    appState: appState
                )
            },
            CommandPaletteCommand(
                id: "search-library",
                title: "Search Local Library",
                subtitle: "Open local metadata and extracted text search",
                symbolName: "magnifyingglass",
                keywords: ["find", "metadata", "documents", "papers", "text"]
            ) {
                appState.select(.search)
            },
            CommandPaletteCommand(
                id: "create-linked-note",
                title: "Create Linked Note",
                subtitle: "Open the notes workspace for the selected document",
                symbolName: "note.text.badge.plus",
                keywords: ["markdown", "notes", "linked", "write"]
            ) {
                appState.select(.notes)
            },
            CommandPaletteCommand(
                id: "create-annotation",
                title: "Open Annotation Toolbar",
                subtitle: "Select highlight, underline, comment, and annotation color",
                symbolName: "highlighter",
                keywords: ["highlight", "comment", "markup", "annotation"]
            ) {
                appState.selectAnnotationTool(appState.selectedAnnotationKind)
            },
            CommandPaletteCommand(
                id: "export-selected-markdown",
                title: "Export Selected Object as Markdown",
                subtitle: "Export metadata, summary, and linked notes",
                symbolName: "square.and.arrow.up",
                keywords: ["markdown", "export", "notes", "save"]
            ) {
                let selectedObject = knowledgeObjects.first { $0.id == appState.selectedKnowledgeObjectID }
                DocumentExportService.export(selectedObject, format: .markdown, appState: appState)
            },
            CommandPaletteCommand(
                id: "extract-selected-pdf-text",
                title: "Extract Text From Selected PDF",
                subtitle: "Persist page text for search and future AI workflows",
                symbolName: "text.page.badge.magnifyingglass",
                keywords: ["pdf", "text", "ocr", "search", "ingest"]
            ) {
                guard let selectedObject = knowledgeObjects.first(where: { $0.id == appState.selectedKnowledgeObjectID }) else {
                    appState.statusMessage = "Select a PDF before extracting text"
                    return
                }

                guard selectedObject.hasLocalPDF else {
                    appState.statusMessage = "Selected object is not a local PDF"
                    return
                }

                PDFTextExtractionService.extractText(from: selectedObject, modelContext: modelContext)

                do {
                    try modelContext.save()
                    appState.statusMessage = "Extracted text from \(selectedObject.title)"
                } catch {
                    appState.statusMessage = "Text extracted, but save failed: \(error.localizedDescription)"
                }
            }
        ]

        return commands
    }
}

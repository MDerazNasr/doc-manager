import SwiftUI
import SwiftData

struct WorkspaceCommands: Commands {
    @FocusedObject private var appState: AppState?
    @Environment(\.modelContext) private var modelContext

    var body: some Commands {
        CommandMenu("Workspace") {
            Button("Command Palette") {
                appState?.openCommandPalette()
            }
            .keyboardShortcut("k", modifiers: [.command])

            Divider()

            Button("Import PDF") {
                if let appState {
                    PDFImportService.importPDFs(modelContext: modelContext, appState: appState)
                }
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])

            Button("Import Link") {
                if let appState {
                    LinkImportService.importLink(modelContext: modelContext, appState: appState)
                }
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])

            Divider()

            Button("Open Library") {
                appState?.select(.library)
            }
            .keyboardShortcut("1", modifiers: [.command, .option])

            Button("Toggle Reader Detail Pane") {
                appState?.toggleReaderDetailPane()
            }
            .keyboardShortcut("0", modifiers: [.command, .option])

            Button("Settings") {
                appState?.openSettings()
            }
            .keyboardShortcut(",", modifiers: [.command])
        }

        CommandMenu("Navigate") {
            ForEach(WorkspaceSection.allCases) { section in
                Button(section.title) {
                    appState?.select(section)
                }
                .keyboardShortcut(keyEquivalent(for: section), modifiers: [.command])
            }
        }
    }

    private func keyEquivalent(for section: WorkspaceSection) -> KeyEquivalent {
        switch section {
        case .library:
            "1"
        case .reader:
            "2"
        case .notes:
            "3"
        case .search:
            "4"
        case .imports:
            "5"
        }
    }
}

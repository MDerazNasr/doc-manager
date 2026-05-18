import SwiftData
import SwiftUI

struct AppShellView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

    private var selectedKnowledgeObject: KnowledgeObject? {
        guard let selectedID = appState.selectedKnowledgeObjectID else {
            return nil
        }

        return knowledgeObjects.first { $0.id == selectedID }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                TopCommandBar()

                AppDivider()

                ReaderWorkspaceView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                AppDivider()

                StatusBarView()
            }

            if appState.commandPaletteVisible {
                CommandPaletteView()
            }
        }
        .background(AppColor.appBackground)
        .background {
            KeyboardEventMonitor { event in
                KeyboardShortcutRouter.handle(event, appState: appState, knowledgeObjects: knowledgeObjects)
            }
            .frame(width: 0, height: 0)
        }
        .focusedObject(appState)
        .sheet(isPresented: $appState.settingsPresented) {
            SettingsSheetView()
                .environmentObject(appState)
        }
        .onAppear {
            if knowledgeObjects.isEmpty {
                let seededObjects = LibrarySeeder.seed(in: modelContext)
                appState.selectFirstKnowledgeObjectIfNeeded(from: seededObjects)
            } else {
                appState.selectFirstKnowledgeObjectIfNeeded(from: knowledgeObjects)
            }

            let recoveredCount = LocalDocumentRecoveryService.recoverMissingPDFRecords(
                existingObjects: knowledgeObjects,
                modelContext: modelContext
            )

            let extractionCount = PDFTextExtractionService.extractMissingText(
                in: knowledgeObjects,
                modelContext: modelContext
            )

            appState.statusMessage = "Workspace initialized"
            if recoveredCount > 0 {
                appState.statusMessage = "Recovered \(recoveredCount) local PDFs"
            }
            if extractionCount > 0 {
                appState.statusMessage = "Extracted text for \(extractionCount) existing PDFs"
            }

            appState.syncSelectionWorkItems(for: selectedKnowledgeObject)
        }
        .onChange(of: appState.selectedKnowledgeObjectID) { _, _ in
            appState.syncSelectionWorkItems(for: selectedKnowledgeObject)
        }
    }
}

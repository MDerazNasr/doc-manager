import SwiftUI
import SwiftData

@main
struct MarginaliaApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            AppShellView()
                .environmentObject(appState)
                .frame(minWidth: AppLayout.minWindowWidth, minHeight: AppLayout.minWindowHeight)
                .preferredColorScheme(appState.preferredAppearance.colorScheme)
                .modelContainer(PersistenceController.shared)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            WorkspaceCommands()
        }
    }
}

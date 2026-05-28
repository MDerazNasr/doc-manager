import AppKit
import Foundation

@MainActor
enum KeyboardShortcutRouter {
    static func handle(_ event: KeyboardEvent, appState: AppState, knowledgeObjects: [KnowledgeObject]) -> Bool {
        KeyboardShortcutRouterV2.handle(event, appState: appState, knowledgeObjects: knowledgeObjects)
    }
}

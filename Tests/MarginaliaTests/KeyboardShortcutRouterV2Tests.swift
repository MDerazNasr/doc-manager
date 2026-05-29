import AppKit
import XCTest
@testable import Marginalia

@MainActor
final class KeyboardShortcutRouterV2Tests: XCTestCase {
    func testCtrlAThenKeycodeHFocusesLeftZone() {
        let appState = AppState()
        appState.focusedZone = .top

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test(keyCode: KeyboardKeyCode.a, modifiers: [.control]), appState: appState, knowledgeObjects: []))
        XCTAssertTrue(appState.zoneNavigationArmed)

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test(keyCode: KeyboardKeyCode.h), appState: appState, knowledgeObjects: []))
        XCTAssertEqual(appState.focusedZone, .left)
        XCTAssertFalse(appState.zoneNavigationArmed)
    }

    func testTopZoneConsumesJAndKWithoutChangingZone() {
        let appState = AppState()
        appState.focusZone(.top)

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test("j", keyCode: KeyboardKeyCode.j), appState: appState, knowledgeObjects: []))
        XCTAssertEqual(appState.focusedZone, .top)

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test("k", keyCode: KeyboardKeyCode.k), appState: appState, knowledgeObjects: []))
        XCTAssertEqual(appState.focusedZone, .top)
    }

    func testReaderDocumentUsesJKForScrollOnly() {
        let appState = AppState()
        appState.focusZone(.left)
        appState.leftZoneLayer = .document
        appState.readerDocumentAtTop = true

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test("j", keyCode: KeyboardKeyCode.j), appState: appState, knowledgeObjects: []))
        XCTAssertEqual(appState.pdfReaderCommand, .scrollDown)

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test("k", keyCode: KeyboardKeyCode.k), appState: appState, knowledgeObjects: []))
        XCTAssertEqual(appState.pdfReaderCommand, .scrollUp)
        XCTAssertEqual(appState.leftZoneLayer, .document)
    }

    func testCmdJWorksWhileTypingInDocumentChat() {
        let appState = AppState()
        appState.focusedZone = .right
        appState.zoneTypingContext = .documentChatComposer
        appState.rightZoneLayer = .content
        appState.selectionWorkItems = [
            SelectionWorkItem(kind: .documentChat, title: "Ask Doc", body: "", sourceAnchor: NoteAnchorCodec.askDocumentAnchor, markerNumber: 1)
        ]
        appState.selectedSelectionWorkItemID = appState.selectionWorkItems[0].id

        XCTAssertTrue(KeyboardShortcutRouterV2.handle(.test("j", keyCode: KeyboardKeyCode.j, modifiers: [.command]), appState: appState, knowledgeObjects: []))
        XCTAssertEqual(appState.rightZoneLayer, .tabs)
        XCTAssertNil(appState.zoneTypingContext)
    }

    func testZoneTypingLetsRegularCharactersPassThrough() {
        let appState = AppState()
        appState.zoneTypingContext = .documentNoteEditor

        XCTAssertFalse(KeyboardShortcutRouterV2.handle(.test("h", keyCode: KeyboardKeyCode.h), appState: appState, knowledgeObjects: []))
    }

    func testDocumentEditorOwnsHJKLInNormalMode() {
        let appState = AppState()
        let item = SelectionWorkItem(
            kind: .documentNote,
            title: "Doc",
            body: "",
            sourceAnchor: NoteAnchorCodec.documentNoteAnchor,
            markerNumber: 1
        )
        appState.selectionWorkItems = [item]
        appState.selectedSelectionWorkItemID = item.id
        appState.focusedZone = .right
        appState.rightZoneLayer = .content
        appState.rightDocumentLayer = .editor
        appState.documentEditorMode = .normal

        XCTAssertFalse(KeyboardShortcutRouterV2.handle(.test("h", keyCode: KeyboardKeyCode.h), appState: appState, knowledgeObjects: []))
        XCTAssertFalse(KeyboardShortcutRouterV2.handle(.test("j", keyCode: KeyboardKeyCode.j), appState: appState, knowledgeObjects: []))
    }
}

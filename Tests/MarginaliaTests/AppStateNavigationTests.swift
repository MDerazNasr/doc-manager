import XCTest
@testable import Marginalia

@MainActor
final class AppStateNavigationTests: XCTestCase {
    func testHandleZoneNavigationFocusesRequestedZone() {
        let appState = AppState()

        appState.armZoneNavigation()

        XCTAssertTrue(appState.handleZoneNavigation("k"))
        XCTAssertEqual(appState.focusedZone, .top)
        XCTAssertFalse(appState.zoneNavigationArmed)

        appState.armZoneNavigation()
        XCTAssertTrue(appState.handleZoneNavigation("h"))
        XCTAssertEqual(appState.focusedZone, .left)
    }

    func testHandleZoneNavigationDownReturnsToLastLowerZone() {
        let appState = AppState()

        appState.focusZone(.right)
        appState.armZoneNavigation()

        XCTAssertTrue(appState.handleZoneNavigation("k"))
        XCTAssertEqual(appState.focusedZone, .top)

        appState.armZoneNavigation()
        XCTAssertTrue(appState.handleZoneNavigation("j"))
        XCTAssertEqual(appState.focusedZone, .right)
    }

    func testMoveLeftZoneVerticalLeavesDocumentAtTop() {
        let appState = AppState()
        appState.leftZoneLayer = .document
        appState.readerDocumentAtTop = true
        appState.pdfSelectionContext = nil

        appState.moveLeftZoneVertical(-1)

        XCTAssertEqual(appState.leftZoneLayer, .toolbar)
    }

    func testMoveLeftZoneVerticalStaysInDocumentWhenNotAtTop() {
        let appState = AppState()
        appState.leftZoneLayer = .document
        appState.readerDocumentAtTop = false

        appState.moveLeftZoneVertical(-1)

        XCTAssertEqual(appState.leftZoneLayer, .document)
        XCTAssertEqual(appState.pdfReaderCommand, .scrollUp)
        XCTAssertEqual(appState.pdfReaderCommandSerial, 1)
    }

    func testPerformCommandJumpFromRightContentReturnsToTabs() {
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
        appState.zoneTypingContext = .documentNoteEditor

        appState.performCommandJump()

        XCTAssertEqual(appState.rightZoneLayer, .tabs)
        XCTAssertEqual(appState.rightDocumentLayer, .toolbar)
        XCTAssertNil(appState.zoneTypingContext)
    }

    func testMoveRightZoneVerticalEntersDocumentEditor() {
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
        appState.rightDocumentLayer = .toolbar

        appState.moveRightZoneVertical(1, knowledgeObjects: [])

        XCTAssertEqual(appState.rightDocumentLayer, .editor)
        XCTAssertEqual(appState.documentNoteFocusMode, .normal)
    }
}

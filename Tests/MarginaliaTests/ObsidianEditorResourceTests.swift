import XCTest
@testable import Marginalia

final class ObsidianEditorResourceTests: XCTestCase {
    func testCodeMirrorResourcesExistInBundle() throws {
        let resourceURL = try XCTUnwrap(Bundle.module.resourceURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("codemirror.min.js").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("codemirror.min.css").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("markdown.min.js").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("vim.min.js").path))
    }

    func testGeneratedHTMLUsesLocalAssets() {
        let html = ObsidianDocumentNoteEditorHTMLV2.makeDocument(initialText: "# Test")
        XCTAssertTrue(html.contains("codemirror.min.js"))
        XCTAssertTrue(html.contains("vim.min.js"))
        XCTAssertFalse(html.contains("https://esm.sh"))
    }
}

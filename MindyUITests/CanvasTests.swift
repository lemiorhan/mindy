import XCTest

final class CanvasTests: XCTestCase {
    private static let fixtures = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "MindyCore/Tests/MindyCoreTests/Fixtures")

    @MainActor
    private func open(_ fixture: String) -> XCUIElement {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-MindyLibrary", FileManager.default.temporaryDirectory.appending(path: "no-library.json").path, Self.fixtures.appending(path: fixture).path]
        app.launch()
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    /// The expected count comes from counts.json, which a Python counter wrote from the file.
    @MainActor
    func testOpeningAnXMindFileShowsEveryNodeOnTheCanvas() throws {
        let counts = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.fixtures.appending(path: "counts.json"))) as! [String: [String: Int]]
        let expected = try XCTUnwrap(counts["fixture-01.xmind"]?["nodes"])
        let canvas = open("fixture-01.xmind")
        XCTAssertEqual(canvas.descendants(matching: .layoutItem).count, expected)
    }

    /// A click lands on the node only if the element's frame and the canvas agree on
    /// where the node is.
    @MainActor
    func testClickingANodeSelectsItShiftClickingAddsOneAndClickingEmptySpaceClearsThem() throws {
        let canvas = open("fixture-01.xmind")
        let nodes = canvas.descendants(matching: .layoutItem)
        let first = nodes.element(boundBy: 0)
        let second = nodes.element(boundBy: 1)

        first.click()
        XCTAssertTrue(first.isSelected)
        XCTAssertFalse(second.isSelected)

        XCUIElement.perform(withKeyModifiers: .shift) {
            second.click()
        }
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(second.isSelected)

        XCUIApplication().windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).click()
        XCTAssertFalse(first.isSelected)
        XCTAssertFalse(second.isSelected)
    }
}

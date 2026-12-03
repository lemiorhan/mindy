import XCTest

final class SaveTests: XCTestCase {
    private static let fixtures = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "MindyCore/Tests/MindyCoreTests/Fixtures")

    @MainActor
    private func launch(_ app: XCUIApplication, opening file: URL) -> XCUIElement {
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-MindyLibrary", FileManager.default.temporaryDirectory.appending(path: "no-library.json").path, file.path]
        app.launch()
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    /// The runner is sandboxed and may write only inside its own container, so the
    /// XMind file is copied into the runner's temporary folder. The save panel opens in
    /// the XMind file's folder, so pressing Save writes the new file next to it. The
    /// expected node count comes from counts.json, which a Python counter wrote.
    @MainActor
    func testSavingAMapOpenedFromAnXMindFileWritesANewMindyFileThatOpensAndLeavesTheXMindFileAsItWas() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "save-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let xmind = folder.appending(path: "fixture-01.xmind")
        try FileManager.default.copyItem(at: Self.fixtures.appending(path: "fixture-01.xmind"), to: xmind)
        let original = try Data(contentsOf: xmind)
        let counts = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.fixtures.appending(path: "counts.json"))) as! [String: [String: Int]]
        let expected = try XCTUnwrap(counts["fixture-01.xmind"]?["nodes"])

        let app = XCUIApplication()
        _ = launch(app, opening: xmind)
        XCTAssertEqual(app.windows.firstMatch.title, "fixture-01")
        app.typeKey("s", modifierFlags: .command)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["OKButton"].click()

        let saved = folder.appending(path: "fixture-01.mindy")
        let written = expectation(for: NSPredicate { _, _ in FileManager.default.fileExists(atPath: saved.path) }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["fixture-01.mindy", "fixture-01.xmind"])
        XCTAssertEqual(try Data(contentsOf: xmind), original)
        app.terminate()

        let canvas = launch(app, opening: saved)
        XCTAssertEqual(canvas.descendants(matching: .layoutItem).count, expected)
    }
}

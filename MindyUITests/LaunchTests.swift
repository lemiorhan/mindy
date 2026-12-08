import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchOpensAnUntitledMapWindow() {
        let app = XCUIApplication()
        app.launch(library: FileManager.default.temporaryDirectory.appending(path: "no-library.json"))
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
    }
}

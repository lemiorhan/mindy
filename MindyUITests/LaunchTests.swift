import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchOpensAnUntitledMapWindow() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ApplePersistenceIgnoreState", "YES",
            "-MindyLibrary", FileManager.default.temporaryDirectory.appending(path: "no-library.json").path,
        ]
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
    }
}

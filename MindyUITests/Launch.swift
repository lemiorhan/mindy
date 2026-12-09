import XCTest

extension XCUIApplication {
    /// UI tests open the app through here, so the user's own settings stay out of the test:
    /// windows are not restored, `library` stands in for the user's style library, and the
    /// toolbar has a name of its own whose arrangement is saved only with `savingToolbar`.
    /// `tools/test_ui_launch.py` fails on a UI test that starts the app with `launch()`,
    /// `open(_:)`, `activate()` or launch arguments of its own.
    ///
    /// Scroll bars are always shown. When macOS chooses them, the scroller style changed from
    /// overlay to legacy in the middle of a test (2026-12-08), and the scroll bars then took
    /// part of the canvas the map had been fitted to.
    @MainActor
    func launch(library: URL, opening files: [URL] = [], toolbar: String = "MindyUITests", savingToolbar: Bool = false) {
        launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-MindyLibrary", library.path, "-MindyToolbar", toolbar,
                           "-AppleShowScrollBars", "Always"]
            + (savingToolbar ? [] : ["-MindyToolbarDoesNotSave", "YES"])
            + files.map(\.path)
        launch()
    }
}

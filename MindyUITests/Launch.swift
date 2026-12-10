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
    ///
    /// The app is light unless `dark`, whatever the Mac's appearance.
    ///
    /// `shortcuts` stands in for the user's shortcuts. Without it every launch gets a file
    /// of its own that is not there yet, so it starts with the defaults.
    ///
    /// The terminal panel's placement is kept under `terminalPlacement`, a defaults key of
    /// the tests' own. A test that moves the panel names a key of its own and chooses the
    /// placement it starts from, so no other test finds the panel moved. The panel runs
    /// `terminalScript` with `/bin/sh`, or the user's shell when there is none.
    @MainActor
    func launch(
        library: URL, opening files: [URL] = [], toolbar: String = "MindyUITests", savingToolbar: Bool = false, dark: Bool = false,
        shortcuts: URL? = nil, terminalPlacement: String = "MindyUITestsTerminalPlacement", terminalScript: URL? = nil
    ) {
        let shortcuts = shortcuts ?? FileManager.default.temporaryDirectory.appending(path: "shortcuts-\(UUID().uuidString).json")
        launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-MindyLibrary", library.path, "-MindyToolbar", toolbar,
                           "-AppleShowScrollBars", "Always", "-MindyAppearance", dark ? "Dark" : "Light",
                           "-MindyShortcuts", shortcuts.path, "-MindyTerminalPlacementKey", terminalPlacement]
            + (savingToolbar ? [] : ["-MindyToolbarDoesNotSave", "YES"])
            + (terminalScript.map { ["-MindyTerminalScript", $0.path] } ?? [])
            + files.map(\.path)
        launch()
    }
}

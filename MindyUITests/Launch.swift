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
    /// `terminalScript` with `/bin/sh`, or `terminalShell`, or the user's shell when there
    /// is neither. The user's shell reads the user's startup files.
    ///
    /// The shell starts `claudeCommand` in place of Claude Code. The maps' conversations
    /// are kept in `sessions`; without it every launch gets a file of its own. `mapRules`
    /// stands in for the user's map rules; without it Claude gets none.
    ///
    /// An unsaved map's terminal starts in a folder of the launch's own. With `home`, the
    /// app takes that folder for the user's home folder (`CFFIXED_USER_HOME`) and makes its
    /// own folder for unsaved maps under it, where it would in the user's home.
    @MainActor
    func launch(
        library: URL, opening files: [URL] = [], toolbar: String = "MindyUITests", savingToolbar: Bool = false, dark: Bool = false,
        shortcuts: URL? = nil, terminalPlacement: String = "MindyUITestsTerminalPlacement", terminalScript: URL? = nil,
        terminalShell: String? = nil, claudeCommand: String? = nil, sessions: URL? = nil, mapRules: URL? = nil,
        home: URL? = nil
    ) {
        let shortcuts = shortcuts ?? FileManager.default.temporaryDirectory.appending(path: "shortcuts-\(UUID().uuidString).json")
        let sessions = sessions ?? FileManager.default.temporaryDirectory.appending(path: "sessions-\(UUID().uuidString).json")
        let mapRules = mapRules ?? FileManager.default.temporaryDirectory.appending(path: "rules-\(UUID().uuidString).md")
        let untitledMaps = FileManager.default.temporaryDirectory.appending(path: "untitled-\(UUID().uuidString)")
        launchEnvironment = home.map { ["CFFIXED_USER_HOME": $0.path] } ?? [:]
        launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-MindyLibrary", library.path, "-MindyToolbar", toolbar,
                           "-AppleShowScrollBars", "Always", "-MindyAppearance", dark ? "Dark" : "Light",
                           "-MindyShortcuts", shortcuts.path, "-MindyTerminalPlacementKey", terminalPlacement,
                           "-MindySessions", sessions.path, "-MindyMapRules", mapRules.path]
            + (home == nil ? ["-MindyUntitledMapsFolder", untitledMaps.path] : [])
            + (savingToolbar ? [] : ["-MindyToolbarDoesNotSave", "YES"])
            + (terminalScript.map { ["-MindyTerminalScript", $0.path] } ?? [])
            + (terminalShell.map { ["-MindyTerminalShell", $0] } ?? [])
            + (claudeCommand.map { ["-ClaudeCommand", $0] } ?? [])
            + files.map(\.path)
        launch()
    }
}

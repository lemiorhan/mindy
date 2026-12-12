import XCTest

/// The terminal panel, with a script in place of the user's shell. The script shows the
/// bytes of each key as `cat -v` writes them, so ⌃E is "^E", Tab "^I", Return "^M", Delete
/// "^?" and Esc "^[". When it is hung up it writes a file, so a test sees the shell end.
final class TerminalTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "terminal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

    private var hungUp: URL { folder.appending(path: "hung-up") }

    /// Two free nodes.
    private func map() throws -> URL {
        let map: [String: Any] = ["version": 1, "links": [], "nodes": [
            ["id": 1, "title": "Plan", "position": ["x": 0, "y": 0]],
            ["id": 2, "title": "Goal", "position": ["x": 300, "y": 0]],
        ]]
        try JSONSerialization.data(withJSONObject: map).write(to: folder.appending(path: "map.json"))
        let zip = Process()
        zip.executableURL = URL(filePath: "/usr/bin/zip")
        zip.arguments = ["-q", "-X", "plan.mindy", "map.json"]
        zip.currentDirectoryURL = folder
        try zip.run()
        zip.waitUntilExit()
        return folder.appending(path: "plan.mindy")
    }

    /// Raw mode, so every key reaches `cat` as its own bytes and none is read as a line edit.
    /// `cat` runs in the background so that the hang-up is handled at once; a script without
    /// job control gives a background command /dev/null unless it is given another input.
    ///
    /// READY comes with the end of the folder the shell started in, short enough not to
    /// wrap: the folder's name ends with the last part of a UUID.
    private func script() throws -> URL {
        let url = folder.appending(path: "shell.sh")
        try """
        trap 'echo hung up > "\(hungUp.path)"; kill $! 2>/dev/null; exit' HUP
        stty raw -echo
        printf 'READY %s\\r\\n' "${PWD##*-}"
        exec 3<&0
        cat -uvt <&3 &
        wait
        """.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    @MainActor
    private func launch(
        _ app: XCUIApplication, opening file: URL, shortcuts: URL? = nil, placement: String = "MindyUITestsTerminalPlacement"
    ) throws -> XCUIElement {
        app.launch(library: folder.appending(path: "no-library.json"), opening: [file], shortcuts: shortcuts,
                   terminalPlacement: placement, terminalScript: try script())
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func node(_ title: String, in canvas: XCUIElement) -> XCUIElement {
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    @MainActor
    private func nodeCount(in canvas: XCUIElement) -> Int {
        canvas.descendants(matching: .layoutItem).count
    }

    @MainActor
    private func choose(_ path: String..., in app: XCUIApplication) {
        app.menuBars.menuBarItems[path[0]].click()
        for title in path.dropFirst().dropLast() {
            app.menuBars.menuItems[title].hover()
        }
        let item = app.menuBars.menuItems[path.last!]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "\(path)")
        item.click()
    }

    @MainActor
    private func waitUntil(_ element: XCUIElement, is format: String, _ arguments: Any...) {
        wait(for: [expectation(for: NSPredicate(format: format, argumentArray: arguments), evaluatedWith: element)], timeout: 10)
    }

    /// The terminal, once the script is running in it, in the map's folder.
    @MainActor
    private func openTerminal(_ app: XCUIApplication) -> XCUIElement {
        choose("View", "Show Terminal", in: app)
        let terminal = app.textViews["terminal"]
        XCTAssertTrue(terminal.waitForExistence(timeout: 10))
        let ready = "READY " + folder.lastPathComponent.split(separator: "-").last!
        waitUntil(terminal, is: "value CONTAINS %@", ready)
        return terminal
    }

    @MainActor
    private func waitForHangUp() {
        let deadline = Date().addingTimeInterval(10)
        while !FileManager.default.fileExists(atPath: hungUp.path), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: hungUp.path), "the shell was not hung up")
    }

    /// Redo is given ⌃U, and there is a step to redo; Zoom In is given F5. With the terminal
    /// selected, ⌃U, F5 and the canvas's keys reach the shell, and the map keeps its two
    /// nodes, the selected one too, at their size. ⌥ types its character, not Esc and the
    /// key. Esc itself reaches the shell: Claude Code stops a request on it. ⌃⌘S has ⌘, so
    /// the menu takes it and hides the sidebar. Hidden, the terminal gives the keyboard
    /// back to the canvas.
    ///
    /// The canvas's keys are today's three, named here: `CanvasCommand` is in the app,
    /// where a UI test cannot read it.
    @MainActor
    func testKeysWithoutCommandGoToTheShellAndKeysWithCommandToTheMenu() throws {
        let shortcuts = folder.appending(path: "shortcuts.json")
        try Data(#"{"version": 1, "chosen": {"redo:": {"key": "u", "modifiers": 4}, "zoomIn:": {"key": "", "modifiers": 0}}}"#.utf8)
            .write(to: shortcuts)
        let app = XCUIApplication()
        let canvas = try launch(app, opening: try map(), shortcuts: shortcuts)
        node("Plan", in: canvas).click()
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(nodeCount(in: canvas), 3)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(nodeCount(in: canvas), 2)
        node("Plan", in: canvas).click()

        let terminal = openTerminal(app)
        app.typeKey("u", modifierFlags: .control)
        app.typeKey("e", modifierFlags: .control)
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("q", modifierFlags: .option)
        app.typeKey("e", modifierFlags: .control)
        waitUntil(terminal, is: "value CONTAINS '^U^E^I^M^?'")
        waitUntil(terminal, is: "value MATCHES %@", "(?s).*\\^\\?.+\\^E.*")
        XCTAssertFalse((terminal.value as? String ?? "").contains("^["), terminal.value as? String ?? "")
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey("e", modifierFlags: .control)
        waitUntil(terminal, is: "value CONTAINS '^[^E'")
        let width = node("Plan", in: canvas).frame.width
        app.typeKey(.F5, modifierFlags: [])
        waitUntil(terminal, is: "value CONTAINS '^[[15~'")
        XCTAssertEqual(node("Plan", in: canvas).frame.width, width, accuracy: 0.5)
        XCTAssertEqual(nodeCount(in: canvas), 2)
        XCTAssertTrue(node("Plan", in: canvas).exists)

        let search = app.searchFields["search"]
        XCTAssertTrue(search.exists)
        app.typeKey("s", modifierFlags: [.command, .control])
        waitUntil(search, is: "exists == false")

        choose("View", "Hide Terminal", in: app)
        waitUntil(terminal, is: "exists == false")
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertEqual(nodeCount(in: canvas), 3)
    }

    /// An unsaved map's terminal starts in Mindy's folder for unsaved maps under Application
    /// Support, which the app makes, and not in the home folder (docs/kararlar.md, "Terminal
    /// paneli"). The app is given a home folder of the test's own, so the user's Application
    /// Support stays untouched.
    @MainActor
    func testTheTerminalOfAnUnsavedMapStartsInTheFolderForUnsavedMaps() throws {
        let home = folder.appending(path: "home")
        let pwd = folder.appending(path: "pwd")
        let script = folder.appending(path: "pwd.sh")
        try "pwd -P > '\(pwd.path)'\nexec cat\n".write(to: script, atomically: true, encoding: .utf8)
        let app = XCUIApplication()
        app.launch(library: folder.appending(path: "no-library.json"), terminalScript: script, home: home)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "canvas").firstMatch.waitForExistence(timeout: 10))
        choose("View", "Show Terminal", in: app)
        let deadline = Date().addingTimeInterval(10)
        while !((try? String(contentsOf: pwd, encoding: .utf8))?.hasSuffix("\n") ?? false), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        let shellFolder = try String(contentsOf: pwd, encoding: .utf8).trimmingCharacters(in: .newlines)
        XCTAssertEqual(
            URL(filePath: shellFolder).resolvingSymlinksInPath().path,
            home.appending(path: "Library/Application Support/Mindy/Untitled Maps").resolvingSymlinksInPath().path
        )
    }

    /// Bottom is below the canvas, as wide as it. The placement is there after relaunch.
    /// The test ends on Right, the default, so a later run in which Bottom is not saved
    /// finds Right under its key and fails.
    @MainActor
    func testTheTerminalMovedToTheBottomIsThereAfterRelaunch() throws {
        let placement = "MindyUITestsTerminalPlacementRelaunch"
        let file = try map()
        let app = XCUIApplication()
        _ = try launch(app, opening: file, placement: placement)
        let area = app.scrollViews["canvasArea"]
        choose("View", "Terminal Position", "placeTerminal:#bottom", in: app)
        var terminal = openTerminal(app)
        XCTAssertGreaterThanOrEqual(terminal.frame.minY, area.frame.maxY - 1)
        XCTAssertEqual(terminal.frame.minX, area.frame.minX, accuracy: 1)
        XCTAssertEqual(terminal.frame.width, area.frame.width, accuracy: 1)

        app.terminate()
        _ = try launch(app, opening: file, placement: placement)
        terminal = openTerminal(app)
        XCTAssertGreaterThanOrEqual(terminal.frame.minY, area.frame.maxY - 1)

        choose("View", "Terminal Position", "placeTerminal:#right", in: app)
        XCTAssertGreaterThanOrEqual(terminal.frame.minX, area.frame.maxX - 1)
        XCTAssertEqual(terminal.frame.minY, area.frame.minY, accuracy: 1)
    }

    /// Opening the panel, below the canvas or to its right, leaves the window its size: the
    /// canvas gives up the room. Below the canvas the panel opens 220 points high. When the
    /// window is made smaller, the canvas gives up the room and the panel keeps its size.
    @MainActor
    func testTheTerminalKeepsItsSizeWhenTheWindowIsMadeSmaller() throws {
        let app = XCUIApplication()
        _ = try launch(app, opening: try map(), placement: "MindyUITestsTerminalPlacementResize")
        let area = app.scrollViews["canvasArea"]
        let window = app.windows.firstMatch
        choose("View", "Terminal Position", "placeTerminal:#bottom", in: app)
        var frame = window.frame
        let terminal = openTerminal(app)
        XCTAssertEqual(window.frame, frame)
        XCTAssertEqual(terminal.frame.height, 220, accuracy: 0.5)
        var panel = terminal.frame.height
        var before = window.frame.height
        let bottomEdge = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1))
        bottomEdge.click(forDuration: 0.3, thenDragTo: bottomEdge.withOffset(CGVector(dx: 0, dy: -80)))
        XCTAssertLessThan(window.frame.height, before - 70, "the window did not get smaller")
        XCTAssertEqual(terminal.frame.height, panel, accuracy: 1)
        XCTAssertGreaterThanOrEqual(terminal.frame.minY, area.frame.maxY - 1)

        frame = window.frame
        choose("View", "Terminal Position", "placeTerminal:#right", in: app)
        XCTAssertEqual(window.frame, frame)
        panel = terminal.frame.width
        before = window.frame.width
        let rightEdge = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
        rightEdge.click(forDuration: 0.3, thenDragTo: rightEdge.withOffset(CGVector(dx: -80, dy: 0)))
        XCTAssertLessThan(window.frame.width, before - 70, "the window did not get smaller")
        XCTAssertEqual(terminal.frame.width, panel, accuracy: 1)
        XCTAssertGreaterThanOrEqual(terminal.frame.minX, area.frame.maxX - 1)
        XCTAssertEqual(terminal.frame.maxY, area.frame.maxY, accuracy: 1)
    }

    /// Dragging the divider towards the panel stops at the panel's smallest size, 240 points
    /// wide to the right of the canvas and 120 high below it.
    @MainActor
    func testTheDividerLeavesThePanelItsSmallestSize() throws {
        let app = XCUIApplication()
        _ = try launch(app, opening: try map(), placement: "MindyUITestsTerminalPlacementDivider")
        let area = app.scrollViews["canvasArea"]
        let window = app.windows.firstMatch
        choose("View", "Terminal Position", "placeTerminal:#right", in: app)
        let terminal = openTerminal(app)
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let rightDivider = origin.withOffset(CGVector(dx: area.frame.maxX + 0.5 - window.frame.minX, dy: area.frame.midY - window.frame.minY))
        rightDivider.click(forDuration: 0.3, thenDragTo: rightDivider.withOffset(CGVector(dx: terminal.frame.width, dy: 0)))
        XCTAssertGreaterThanOrEqual(terminal.frame.width, 239)
        XCTAssertLessThan(terminal.frame.width, 250, "the divider did not move")

        choose("View", "Terminal Position", "placeTerminal:#bottom", in: app)
        let bottomDivider = origin.withOffset(CGVector(dx: area.frame.midX - window.frame.minX, dy: area.frame.maxY + 0.5 - window.frame.minY))
        bottomDivider.click(forDuration: 0.3, thenDragTo: bottomDivider.withOffset(CGVector(dx: 0, dy: terminal.frame.height)))
        XCTAssertGreaterThanOrEqual(terminal.frame.height, 119)
        XCTAssertLessThan(terminal.frame.height, 130, "the divider did not move")
    }

    /// In its own window the terminal still undoes the map with ⌘Z. Closing that window
    /// hides the panel and the shell goes on: shown again, it has the same output. Closing
    /// the map's window closes the terminal's and hangs up the shell.
    @MainActor
    func testTheTerminalInItsOwnWindowUndoesTheMapAndEndsWithTheMapsWindow() throws {
        let app = XCUIApplication()
        let canvas = try launch(app, opening: try map(), placement: "MindyUITestsTerminalPlacementWindow")
        choose("View", "Terminal Position", "placeTerminal:#window", in: app)
        node("Plan", in: canvas).click()
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(nodeCount(in: canvas), 3)

        let terminal = openTerminal(app)
        let window = app.windows.matching(NSPredicate(format: "title ENDSWITH %@", " — Terminal")).firstMatch
        XCTAssertTrue(window.exists)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(nodeCount(in: canvas), 2)

        window.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(window, is: "exists == false")
        _ = openTerminal(app)
        XCTAssertEqual((terminal.value as? String ?? "").components(separatedBy: "READY").count, 2)

        app.windows.containing(.layoutArea, identifier: "canvas").firstMatch.buttons[XCUIIdentifierCloseWindow].click()
        waitUntil(canvas, is: "exists == false")
        waitUntil(window, is: "exists == false")
        waitForHangUp()
    }

    @MainActor
    func testQuittingHangsUpTheShell() throws {
        let app = XCUIApplication()
        _ = try launch(app, opening: try map())
        _ = openTerminal(app)
        choose("Mindy", "Quit Mindy", in: app)
        waitForHangUp()
    }
}

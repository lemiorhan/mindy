import XCTest

/// The window's toolbar, and zooming from the View menu, the keyboard and the toolbar.
/// Typed text has no "i" (CLAUDE.md).
final class ToolbarTests: XCTestCase {
    private struct SavedLink: Equatable {
        let source: Int
        let target: Int
        let isStructural: Bool
    }

    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "toolbar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

    @discardableResult
    private func run(_ tool: String, _ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.currentDirectoryURL = folder
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, "\(tool) \(arguments)")
        return data
    }

    /// Free nodes, each at its position.
    private func map(_ places: KeyValuePairs<String, (x: Int, y: Int)> = ["Plan": (0, 0), "Goal": (300, 0)]) throws -> URL {
        let nodes: [[String: Any]] = places.enumerated().map { index, node in
            ["id": index + 1, "title": node.key, "position": ["x": node.value.x, "y": node.value.y]]
        }
        let map: [String: Any] = ["version": 1, "nodes": nodes, "links": []]
        try JSONSerialization.data(withJSONObject: map).write(to: folder.appending(path: "map.json"))
        try run("/usr/bin/zip", ["-q", "-X", "plan.mindy", "map.json"])
        return folder.appending(path: "plan.mindy")
    }

    /// Without a file the app opens an untitled, empty map.
    @MainActor
    private func launch(_ app: XCUIApplication, opening file: URL?) -> XCUIElement {
        app.launch(library: folder.appending(path: "no-library.json"), opening: file.map { [$0] } ?? [])
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func node(_ title: String, in canvas: XCUIElement) -> XCUIElement {
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    /// Opens each submenu on the way, from the menu bar.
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

    /// Saves, then waits until the saved map passes `done`.
    @MainActor
    private func saved(_ file: URL, app: XCUIApplication, where done: @escaping ([String: Any]) -> Bool) -> [String: Any] {
        app.typeKey("s", modifierFlags: .command)
        var found: [String: Any] = [:]
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"]),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  done(json)
            else { return false }
            found = json
            return true
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        return found
    }

    private func nodes(of map: [String: Any]) -> [String: [String: Any]] {
        var byTitle: [String: [String: Any]] = [:]
        for node in map["nodes"] as? [[String: Any]] ?? [] {
            byTitle[node["title"] as? String ?? ""] = node
        }
        return byTitle
    }

    private func links(of map: [String: Any]) -> [SavedLink] {
        (map["links"] as? [[String: Any]] ?? []).map { link in
            SavedLink(source: link["source"] as? Int ?? -1, target: link["target"] as? Int ?? -1, isStructural: link["isStructural"] as? Bool ?? false)
        }
    }

    @MainActor
    private func waitUntil(_ element: XCUIElement, is format: String) {
        wait(for: [expectation(for: NSPredicate(format: format), evaluatedWith: element)], timeout: 10)
    }

    @MainActor
    private func assertWidth(of node: XCUIElement, is expected: CGFloat, line: UInt = #line) {
        XCTAssertEqual(node.frame.width, expected, accuracy: 1, line: line)
    }

    /// The toolbar's height once two readings a second apart agree.
    @MainActor
    private func settledHeight(of toolbar: XCUIElement) -> CGFloat {
        var last: CGFloat = -1
        let settled = expectation(for: NSPredicate { _, _ in
            let height = MainActor.assumeIsolated { toolbar.frame.height }
            defer { last = height }
            return height == last
        }, evaluatedWith: nil)
        wait(for: [settled], timeout: 10)
        return last
    }

    /// "Add Sibling" is clicked while the title of "Step" is still being typed.
    @MainActor
    func testToolbarButtonsAddNodesAndALinkAsTheKeysDo() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let toolbar = app.toolbars.firstMatch

        node("Plan", in: canvas).click()
        toolbar.buttons["Add Node"].click()
        app.typeText("Step")
        toolbar.buttons["Add Sibling"].click()
        app.typeText("Task")
        app.typeKey(.escape, modifierFlags: [])
        toolbar.buttons["Draw Link"].click()
        node("Goal", in: canvas).click()

        let map = saved(file, app: app) { ($0["links"] as? [Any])?.count == 3 }
        let nodes = nodes(of: map)
        let id = { (title: String) in nodes[title]?["id"] as? Int ?? -1 }
        XCTAssertEqual(Set(nodes.keys), ["Plan", "Goal", "Step", "Task"])
        XCTAssertEqual(links(of: map), [
            SavedLink(source: id("Plan"), target: id("Step"), isStructural: true),
            SavedLink(source: id("Plan"), target: id("Task"), isStructural: true),
            SavedLink(source: id("Task"), target: id("Goal"), isStructural: false),
        ])
    }

    /// Each node button is clicked while a note is being typed, so the keyboard is in the
    /// inspector, and each note stays with the node it was typed for.
    @MainActor
    func testWhileANoteIsBeingTypedTheNodeButtonsActOnTheCanvas() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let toolbar = app.toolbars.firstMatch
        let note = app.textViews["note"]

        node("Plan", in: canvas).click()
        note.click()
        note.typeText("Call the team")
        toolbar.buttons["Add Node"].click()
        app.typeText("Step")
        app.typeKey(.escape, modifierFlags: [])
        note.click()
        note.typeText("Due soon")
        toolbar.buttons["Add Sibling"].click()
        app.typeText("Task")
        app.typeKey(.escape, modifierFlags: [])
        note.click()
        note.typeText("Next")
        toolbar.buttons["Draw Link"].click()
        node("Goal", in: canvas).click()

        let map = saved(file, app: app) { ($0["links"] as? [Any])?.count == 3 }
        let nodes = nodes(of: map)
        let id = { (title: String) in nodes[title]?["id"] as? Int ?? -1 }
        XCTAssertEqual(nodes["Plan"]?["note"] as? String, "Call the team")
        XCTAssertEqual(nodes["Step"]?["note"] as? String, "Due soon")
        XCTAssertEqual(nodes["Task"]?["note"] as? String, "Next")
        XCTAssertNil(nodes["Goal"]?["note"])
        XCTAssertEqual(links(of: map), [
            SavedLink(source: id("Plan"), target: id("Step"), isStructural: true),
            SavedLink(source: id("Plan"), target: id("Task"), isStructural: true),
            SavedLink(source: id("Task"), target: id("Goal"), isStructural: false),
        ])
    }

    @MainActor
    func testTheToolbarsNodeButtonsWaitForExactlyOneSelectedNode() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map())
        let buttons = ["Add Node", "Add Sibling", "Draw Link", "Insert Image"].map { app.toolbars.buttons[$0] }
        for button in buttons {
            XCTAssertFalse(button.isEnabled, button.label)
        }

        node("Plan", in: canvas).click()
        for button in buttons {
            waitUntil(button, is: "isEnabled == true")
        }

        XCUIElement.perform(withKeyModifiers: .shift) {
            node("Goal", in: canvas).click()
        }
        for button in buttons {
            waitUntil(button, is: "isEnabled == false")
        }
    }

    @MainActor
    func testTheToolbarsExportWaitsForANode() {
        let app = XCUIApplication()
        _ = launch(app, opening: nil)
        XCTAssertFalse(app.toolbars.buttons["Export"].isEnabled)
    }

    /// The keyboard is in the inspector, as it is right after typing a note.
    @MainActor
    func testAMarkerChosenFromTheToolbarIsSaved() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)

        node("Plan", in: canvas).click()
        app.textViews["note"].click()
        let marker = app.toolbars.menuButtons["Marker"]
        marker.click()
        marker.menuItems["Flag"].hover()
        marker.menuItems["Red Flag"].click()

        let plan = nodes(of: saved(file, app: app) { self.nodes(of: $0)["Plan"]?["markers"] != nil })["Plan"]
        XCTAssertEqual(plan?["markers"] as? [String], ["flag-red"])
    }

    /// Insert Image is clicked while the keyboard is in the note.
    @MainActor
    func testTheToolbarOpensTheExportAndTheImagePanels() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map())
        let sheet = app.sheets.firstMatch

        app.toolbars.buttons["Export"].click()
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        waitUntil(sheet, is: "exists == false")

        node("Plan", in: canvas).click()
        app.textViews["note"].click()
        app.toolbars.buttons["Insert Image"].click()
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
    }

    /// The small map opens at its real size. Each step is written out by hand: 1.25 a step.
    @MainActor
    func testZoomCommandsScaleTheCanvas() throws {
        let app = XCUIApplication()
        let plan = node("Plan", in: launch(app, opening: try map()))
        let width = plan.frame.width

        choose("View", "Zoom In", in: app)
        assertWidth(of: plan, is: width * 1.25)
        choose("View", "Zoom Out", in: app)
        assertWidth(of: plan, is: width)
        app.toolbars.buttons["Zoom In"].click()
        assertWidth(of: plan, is: width * 1.25)
        app.toolbars.buttons["Zoom Out"].click()
        assertWidth(of: plan, is: width)

        choose("View", "Zoom In", in: app)
        choose("View", "Zoom In", in: app)
        assertWidth(of: plan, is: width * 1.5625)
        choose("View", "Actual Size", in: app)
        assertWidth(of: plan, is: width)
        choose("View", "Zoom In", in: app)
        choose("View", "Zoom to Fit", in: app)
        assertWidth(of: plan, is: width)
    }

    /// ⌘+ is left out: on this Mac's Turkish Q layout, `typeKey` with ⌘+ did not zoom while ⌘−
    /// did, and what event it sent was not looked into (docs/plan.md, T14).
    @MainActor
    func testZoomShortcuts() throws {
        let app = XCUIApplication()
        let plan = node("Plan", in: launch(app, opening: try map()))
        let width = plan.frame.width

        app.typeKey("-", modifierFlags: .command)
        assertWidth(of: plan, is: width / 1.25)
        app.typeKey("0", modifierFlags: .command)
        assertWidth(of: plan, is: width)
    }

    @MainActor
    func testTheTitleEditorStaysOnItsNodeWhileZooming() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map())
        let plan = node("Plan", in: canvas)
        let width = plan.frame.width
        plan.doubleClick()
        let editor = canvas.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))

        app.typeKey("-", modifierFlags: .command)
        assertWidth(of: plan, is: width / 1.25)
        assertOnItsNode(editor, plan)
        app.typeKey("-", modifierFlags: .command)
        assertWidth(of: plan, is: width / 1.5625)
        assertOnItsNode(editor, plan)
        app.typeKey("0", modifierFlags: .command)
        assertWidth(of: plan, is: width)
        assertOnItsNode(editor, plan)
        app.toolbars.buttons["Zoom Out"].click()
        assertWidth(of: plan, is: width / 1.25)
        assertOnItsNode(editor, plan)
    }

    @MainActor
    private func assertOnItsNode(_ editor: XCUIElement, _ node: XCUIElement, line: UInt = #line) {
        let middle = CGPoint(x: editor.frame.midX, y: editor.frame.midY)
        XCTAssertTrue(node.frame.contains(middle), "editor \(editor.frame), node \(node.frame)", line: line)
    }

    /// The map is about six times wider and taller than the canvas, so it opens at less than
    /// half its real size. Zooming leaves one point of the canvas where it was, and that point
    /// is the middle of the canvas, give or take a scroll bar.
    @MainActor
    func testOnALargeMapZoomKeepsTheMiddleWhereItIs() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map([
            "West": (-2000, 0), "Core": (0, 0), "East": (2000, 0), "North": (0, -2000), "South": (0, 2000),
        ]))
        let core = node("Core", in: canvas)
        let area = app.descendants(matching: .any).matching(identifier: "canvasArea").firstMatch
        let opening = core.frame.width

        choose("View", "Actual Size", in: app)
        let actual = core.frame.width
        XCTAssertLessThan(opening, actual / 2)
        let before = (x: core.frame.midX, y: core.frame.midY)

        choose("View", "Zoom In", in: app)
        assertWidth(of: core, is: actual * 1.25)
        // after = still + 1.25 * (before - still)
        XCTAssertEqual(5 * before.x - 4 * core.frame.midX, area.frame.midX, accuracy: 20)
        XCTAssertEqual(5 * before.y - 4 * core.frame.midY, area.frame.midY, accuracy: 20)

        choose("View", "Zoom to Fit", in: app)
        assertWidth(of: core, is: opening)
    }

    /// Zoom Out and Zoom In each turn off at their end of the range, in the toolbar and in the
    /// View menu, and the other one stays on.
    @MainActor
    func testZoomStopsAtEachEndOfItsRange() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try map())
        let zoomOut = app.toolbars.buttons["Zoom Out"]
        let zoomIn = app.toolbars.buttons["Zoom In"]
        func assertMenu(zoomIn inOn: Bool, zoomOut outOn: Bool) {
            app.menuBars.menuBarItems["View"].click()
            XCTAssertEqual(app.menuBars.menuItems["Zoom In"].isEnabled, inOn)
            XCTAssertEqual(app.menuBars.menuItems["Zoom Out"].isEnabled, outOn)
            app.typeKey(.escape, modifierFlags: [])
        }

        for _ in 0..<30 where zoomOut.isEnabled { zoomOut.click() }
        XCTAssertFalse(zoomOut.isEnabled)
        XCTAssertTrue(zoomIn.isEnabled)
        assertMenu(zoomIn: true, zoomOut: false)

        for _ in 0..<30 where zoomIn.isEnabled { zoomIn.click() }
        XCTAssertFalse(zoomIn.isEnabled)
        XCTAssertTrue(zoomOut.isEnabled)
        assertMenu(zoomIn: false, zoomOut: true)
    }

    @MainActor
    func testThePanelButtonsHideAndShowTheSidebarAndTheInspector() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try map())
        let search = app.searchFields["search"]
        let note = app.textViews["note"]

        app.toolbars.buttons["Sidebar"].click()
        waitUntil(search, is: "exists == false")
        app.toolbars.buttons["Sidebar"].click()
        waitUntil(search, is: "exists == true")

        app.toolbars.buttons["Inspector"].click()
        waitUntil(note, is: "exists == false")
        app.toolbars.buttons["Inspector"].click()
        waitUntil(note, is: "exists == true")
    }

    /// A map much taller than the canvas opens fitted, its top at the canvas's top edge. The
    /// top node is in sight only if the canvas starts below the toolbar, not behind it. Zoom to
    /// Fit then has nothing left to move.
    @MainActor
    func testATallMapOpensFittedBelowTheToolbar() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map(["Top": (0, -2000), "Bottom": (0, 2000)]))
        let top = node("Top", in: canvas)
        let opening = top.frame
        XCTAssertGreaterThanOrEqual(opening.minY, app.toolbars.firstMatch.frame.maxY)

        choose("View", "Zoom to Fit", in: app)
        XCTAssertEqual(top.frame.minY, opening.minY, accuracy: 1)
        XCTAssertEqual(top.frame.height, opening.height, accuracy: 0.1)
    }

    /// Two nodes far smaller than the canvas open at their real size, in the middle of the
    /// canvas, give or take a scroll bar. The canvas view is then no larger than what is on
    /// screen, so there is nothing to scroll. Zoom to Fit then has nothing left to move.
    @MainActor
    func testASmallMapOpensInTheMiddleOfTheCanvas() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map())
        let area = app.descendants(matching: .any).matching(identifier: "canvasArea").firstMatch
        let plan = node("Plan", in: canvas)
        let goal = node("Goal", in: canvas)
        let opening = plan.frame.union(goal.frame)
        XCTAssertEqual(opening.midX, area.frame.midX, accuracy: 20)
        XCTAssertEqual(opening.midY, area.frame.midY, accuracy: 20)
        XCTAssertEqual(canvas.frame.width, area.frame.width, accuracy: 20)
        XCTAssertEqual(canvas.frame.height, area.frame.height, accuracy: 20)

        choose("View", "Zoom to Fit", in: app)
        XCTAssertEqual(plan.frame.union(goal.frame).midX, opening.midX, accuracy: 1)
        XCTAssertEqual(plan.frame.union(goal.frame).midY, opening.midY, accuracy: 1)
        XCTAssertEqual(canvas.frame.width, area.frame.width, accuracy: 20)
        XCTAssertEqual(canvas.frame.height, area.frame.height, accuracy: 20)
    }

    @MainActor
    func testTheToolbarOffersCustomizing() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try map())
        app.toolbars.firstMatch.rightClick()
        XCTAssertTrue(app.menuItems["Customize Toolbar…"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
    }

    /// The only test that saves its toolbar, under a name of its own. Each step picks the mode
    /// it then checks, so what an earlier run saved does not matter.
    @MainActor
    func testTheChosenDisplayModeIsKeptAcrossLaunches() throws {
        let file = try map()
        let app = XCUIApplication()
        let toolbar = app.toolbars.firstMatch
        func open() {
            app.launch(library: folder.appending(path: "no-library.json"), opening: [file], toolbar: "MindyUITestsSaved", savingToolbar: true)
            XCTAssertTrue(toolbar.waitForExistence(timeout: 10))
        }
        func pick(_ mode: String) {
            toolbar.rightClick()
            let item = app.menuItems[mode]
            XCTAssertTrue(item.waitForExistence(timeout: 5), mode)
            item.click()
        }

        open()
        pick("Icon and Text")
        let tall = settledHeight(of: toolbar)
        app.terminate()
        open()
        XCTAssertEqual(settledHeight(of: toolbar), tall)

        pick("Icon Only")
        let short = settledHeight(of: toolbar)
        XCTAssertLessThan(short, tall)
        app.terminate()
        open()
        XCTAssertEqual(settledHeight(of: toolbar), short)
    }
}

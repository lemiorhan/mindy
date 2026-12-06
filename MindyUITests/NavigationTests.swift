import XCTest

/// The sidebar's search, center list and minimap. "Budget" sits 40000 points from
/// "Plan", farther than the window shows at the smallest zoom, so the window opens
/// showing neither. Typed text has no "i" (CLAUDE.md).
final class NavigationTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "navigation-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

    private func write(nodes: [[String: Any]], links: [[String: Any]] = []) throws -> URL {
        let map: [String: Any] = ["version": 1, "nodes": nodes, "links": links]
        try JSONSerialization.data(withJSONObject: map).write(to: folder.appending(path: "map.json"))
        let zip = Process()
        zip.executableURL = URL(filePath: "/usr/bin/zip")
        zip.arguments = ["-q", "-X", "map.mindy", "map.json"]
        zip.currentDirectoryURL = folder
        try zip.run()
        zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus, 0)
        return folder.appending(path: "map.mindy")
    }

    private func farApart(centers: Bool) throws -> URL {
        try write(nodes: [
            ["id": 1, "title": "Plan", "isCenter": centers, "position": ["x": 0, "y": 0]],
            ["id": 2, "title": "Budget", "isCenter": centers, "position": ["x": 40000, "y": 0]],
        ])
    }

    @MainActor
    private func launch(_ app: XCUIApplication, opening file: URL) -> XCUIElement {
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-MindyLibrary", folder.appending(path: "no-library.json").path, file.path]
        app.launch()
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func node(_ title: String, in canvas: XCUIElement) -> XCUIElement {
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    /// The node's frame lies inside the part of the canvas the window shows.
    @MainActor
    private func waitUntilShown(_ node: XCUIElement, in app: XCUIApplication) {
        let area = app.scrollViews["canvasArea"]
        let shown = expectation(for: NSPredicate { _, _ in area.frame.contains(node.frame) }, evaluatedWith: nil)
        wait(for: [shown], timeout: 5)
    }

    @MainActor
    private func isShown(_ node: XCUIElement, in app: XCUIApplication) -> Bool {
        app.scrollViews["canvasArea"].frame.contains(node.frame)
    }

    @MainActor
    func testANodeFoundBySearchIsSelectedAndScrolledIntoView() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try farApart(centers: false))
        let budget = node("Budget", in: canvas)
        XCTAssertFalse(isShown(budget, in: app))

        app.typeKey("f", modifierFlags: .command)
        app.typeText("budget")
        app.typeKey(.return, modifierFlags: [])

        waitUntilShown(budget, in: app)
        XCTAssertTrue(budget.isSelected)
        XCTAssertFalse(node("Plan", in: canvas).isSelected)
        XCTAssertFalse(isShown(node("Plan", in: canvas), in: app))
    }

    /// The search field comes first in the window, but the keyboard goes to the canvas.
    @MainActor
    func testTypingAsTheWindowOpensDoesNotGoToTheSearchField() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try farApart(centers: false))
        app.typeText("budget")
        XCTAssertNotEqual(app.searchFields["search"].value as? String, "budget")
        XCTAssertEqual(app.tables["sidebarList"].staticTexts.count, 0)
    }

    /// Choosing it unfolds the node that hid it, and undo folds that node again.
    @MainActor
    func testANodeAFoldHidesIsFoundAndChoosingItUnfoldsItAsOneUndoStep() throws {
        let file = try write(
            nodes: [
                ["id": 1, "title": "Plan", "isCenter": true, "position": ["x": 0, "y": 0]],
                ["id": 2, "title": "Costs", "isFolded": true],
                ["id": 3, "title": "Budget"],
            ],
            links: [
                ["id": 4, "source": 1, "target": 2, "isStructural": true],
                ["id": 5, "source": 2, "target": 3, "isStructural": true],
            ]
        )
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let budget = node("Budget", in: canvas)
        XCTAssertFalse(budget.exists)

        let search = app.searchFields["search"]
        search.click()
        search.typeText("budget")
        let row = app.tables["sidebarList"].staticTexts["Budget"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.click()

        XCTAssertTrue(budget.waitForExistence(timeout: 5))
        XCTAssertTrue(budget.isSelected)
        app.typeKey("z", modifierFlags: .command)
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: budget)], timeout: 5)
        XCTAssertTrue(node("Costs", in: canvas).exists)
    }

    @MainActor
    func testTheCenterListShowsTheCentersInTheOrderTheyWereMadeAndClickingOneShowsIt() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try farApart(centers: true))
        let list = app.tables["sidebarList"]
        XCTAssertTrue(list.staticTexts["Budget"].waitForExistence(timeout: 5))
        XCTAssertEqual(list.staticTexts.allElementsBoundByIndex.map { $0.value as? String }, ["Plan", "Budget"])
        let budget = node("Budget", in: canvas)
        XCTAssertFalse(isShown(budget, in: app))

        list.staticTexts["Budget"].click()

        waitUntilShown(budget, in: app)
        XCTAssertTrue(budget.isSelected)
    }

    /// The minimap is the whole map, Plan at its left end and Budget at its right end.
    @MainActor
    func testClickingOrDraggingInTheMinimapScrollsTheCanvasThere() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try farApart(centers: false))
        let budget = node("Budget", in: canvas)
        let plan = node("Plan", in: canvas)
        XCTAssertFalse(isShown(budget, in: app))
        let minimap = app.images["minimap"]
        let right = minimap.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5))

        right.click()
        waitUntilShown(budget, in: app)
        XCTAssertFalse(isShown(plan, in: app))
        XCTAssertFalse(budget.isSelected)

        right.click(forDuration: 0.3, thenDragTo: minimap.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.5)))
        waitUntilShown(plan, in: app)
        XCTAssertFalse(isShown(budget, in: app))
    }

    /// Find opens a hidden sidebar, and ends a title being typed, which keeps what was typed.
    @MainActor
    func testFindOpensAHiddenSidebarAndEndsATitleBeingTyped() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try farApart(centers: false))
        let search = app.searchFields["search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        app.menuBars.menuBarItems["View"].click()
        app.menuBars.menuItems["Hide Sidebar"].click()
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: search)], timeout: 5)

        node("Plan", in: canvas).doubleClick()
        app.typeText("Plan now")
        app.typeKey("f", modifierFlags: .command)

        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.textViews.count, 0)
        XCTAssertTrue(node("Plan now", in: canvas).exists)
        app.typeText("budget")
        app.typeKey(.return, modifierFlags: [])
        waitUntilShown(node("Budget", in: canvas), in: app)
    }
}

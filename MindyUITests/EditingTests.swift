import XCTest

final class EditingTests: XCTestCase {
    private struct SavedLink: Equatable {
        let source: Int
        let target: Int
        let isStructural: Bool
    }

    private func run(_ tool: String, _ arguments: [String], in folder: URL) throws -> Data {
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

    /// The runner is sandboxed and may write only inside its own container, so the map
    /// is made in the runner's temporary folder.
    private func emptyMap() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "edit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try Data(#"{"links":[],"nodes":[],"version":1}"#.utf8).write(to: folder.appending(path: "map.json"))
        _ = try run("/usr/bin/zip", ["-q", "-X", "empty.mindy", "map.json"], in: folder)
        return folder.appending(path: "empty.mindy")
    }

    @MainActor
    private func launch(_ app: XCUIApplication, opening file: URL, dark: Bool = false) -> XCUIElement {
        app.launch(library: FileManager.default.temporaryDirectory.appending(path: "no-library.json"), opening: [file], dark: dark)
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func point(_ x: CGFloat, _ y: CGFloat, on canvas: XCUIElement) -> XCUICoordinate {
        canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x - canvas.frame.minX, dy: y - canvas.frame.minY))
    }

    /// An empty map shows only its theme's white background. Dark mode turns white into a
    /// gray of 0.12 (`DarkMode.darkest`). The minimap's frame of the visible part is drawn
    /// over its background, so most of the minimap, not all of it, is the background.
    @MainActor
    func testTheCanvasAndTheMinimapAreDrawnDarkInADarkAppAndLightInALightOne() throws {
        let file = try emptyMap()
        for (dark, brightness) in [(true, 0.12), (false, 1.0)] {
            let app = XCUIApplication()
            let canvas = launch(app, opening: file, dark: dark)
            let shot = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(canvas.screenshot().image.tiffRepresentation)))
            let corner = try XCTUnwrap(shot.colorAt(x: 10, y: 10)?.usingColorSpace(.sRGB))
            XCTAssertEqual(corner.brightnessComponent, brightness, accuracy: 0.05, "dark: \(dark)")

            let minimap = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(app.images["minimap"].screenshot().image.tiffRepresentation)))
            var pixels = 0
            var background = 0
            for x in stride(from: 0, to: minimap.pixelsWide, by: 4) {
                for y in stride(from: 0, to: minimap.pixelsHigh, by: 4) {
                    pixels += 1
                    if let color = minimap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), abs(color.brightnessComponent - brightness) < 0.05 {
                        background += 1
                    }
                }
            }
            XCTAssertGreaterThan(pixels, 100)
            XCTAssertGreaterThan(Double(background) / Double(pixels), 0.5, "minimap, dark: \(dark)")
            app.terminate()
        }
    }

    /// The editor shows the title in dark mode's colors. Read back as they show, they would
    /// be saved as a color the user never chose.
    @MainActor
    func testATitleTypedInDarkModeIsSavedWithoutAColor() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file, dark: true)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        app.typeText("dark one")
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey("s", modifierFlags: .command)

        let node = try XCTUnwrap(savedNode(titled: "dark one", in: file) { _ in true })
        XCTAssertNil(node["titleRuns"], "\(node)")
    }

    /// A run's own dark gray turns light in dark mode, in the editor as on the canvas. The
    /// editor draws no background of its own, so its light pixels are the text's and the
    /// insertion point's. The insertion point is a point wide, at most two pixels, and as
    /// tall as the editor, so more than three pixel columns of light pixels is the text.
    @MainActor
    func testARunsOwnGrayIsShownTurnedInTheEditorInDarkMode() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "edit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let map = #"""
        {"version":1,"links":[],"nodes":[{"id":1,"title":"Gray words","position":{"x":0,"y":0},
        "titleRuns":[{"text":"Gray words","format":{"color":{"alpha":1,"red":0.2,"green":0.2,"blue":0.2}}}]}]}
        """#
        try Data(map.utf8).write(to: folder.appending(path: "map.json"))
        _ = try run("/usr/bin/zip", ["-q", "-X", "gray.mindy", "map.json"], in: folder)
        let app = XCUIApplication()
        let canvas = launch(app, opening: folder.appending(path: "gray.mindy"), dark: true)
        let node = canvas.descendants(matching: .layoutItem)["Gray words"]
        XCTAssertTrue(node.waitForExistence(timeout: 5))

        node.doubleClick()
        let editor = canvas.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.typeKey(.rightArrow, modifierFlags: [])
        let shot = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(editor.screenshot().image.tiffRepresentation)))
        var light = 0
        for x in 0..<shot.pixelsWide {
            for y in 0..<shot.pixelsHigh {
                if let color = shot.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                   min(color.redComponent, color.greenComponent, color.blueComponent) > 0.6 {
                    light += 1
                }
            }
        }
        XCTAssertGreaterThan(light, 3 * shot.pixelsHigh)
    }

    @MainActor
    func testAClickThatDragsNothingOnOneOfSeveralSelectedNodesSelectsOnlyThatNode() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        for (title, x, y) in [("one", 0.3, 0.3), ("two", 0.5, 0.5)] {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).doubleClick()
            app.typeText(title)
            app.typeKey(.escape, modifierFlags: [])
        }
        let nodes = canvas.descendants(matching: .layoutItem)
        let (one, two) = (nodes["one"], nodes["two"])
        XCTAssertTrue(two.waitForExistence(timeout: 5))
        one.click()
        XCUIElement.perform(withKeyModifiers: .shift) {
            two.click()
        }
        XCTAssertTrue(one.isSelected)
        XCTAssertTrue(two.isSelected)

        two.click()
        XCTAssertFalse(one.isSelected)
        XCTAssertTrue(two.isSelected)
    }

    /// Free nodes have no links, so the rectangles start on empty canvas.
    @MainActor
    func testARectangleDraggedOnEmptyCanvasSelectsTheNodesItTouchesAndWithShiftAddsThem() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        for (title, x, y) in [("one", 0.3, 0.3), ("two", 0.5, 0.3), ("three", 0.7, 0.7)] {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).doubleClick()
            app.typeText(title)
            app.typeKey(.escape, modifierFlags: [])
        }
        let nodes = canvas.descendants(matching: .layoutItem)
        let (one, two, three) = (nodes["one"], nodes["two"], nodes["three"])
        XCTAssertTrue(three.waitForExistence(timeout: 5))

        let both = one.frame.union(two.frame)
        point(both.minX - 20, both.minY - 20, on: canvas)
            .click(forDuration: 0.1, thenDragTo: point(both.maxX + 5, both.maxY + 5, on: canvas))
        XCTAssertTrue(one.isSelected)
        XCTAssertTrue(two.isSelected)
        XCTAssertFalse(three.isSelected)

        XCUIElement.perform(withKeyModifiers: .shift) {
            self.point(three.frame.minX - 20, three.frame.minY - 20, on: canvas)
                .click(forDuration: 0.1, thenDragTo: self.point(three.frame.midX, three.frame.midY, on: canvas))
        }
        XCTAssertTrue(one.isSelected)
        XCTAssertTrue(two.isSelected)
        XCTAssertTrue(three.isSelected)

        point(both.minX - 20, both.minY - 20, on: canvas).click()
        XCTAssertFalse(one.isSelected)
        XCTAssertFalse(three.isSelected)
    }

    @MainActor
    func testDraggingOneOfTwoSelectedNodesMovesBothAndOneUndoPutsBothBack() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        for (title, x, y) in [("one", 0.3, 0.3), ("two", 0.5, 0.5)] {
            canvas.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).doubleClick()
            app.typeText(title)
            app.typeKey(.escape, modifierFlags: [])
        }
        let nodes = canvas.descendants(matching: .layoutItem)
        let (one, two) = (nodes["one"], nodes["two"])
        XCTAssertTrue(two.waitForExistence(timeout: 5))
        one.click()
        XCUIElement.perform(withKeyModifiers: .shift) {
            two.click()
        }
        let (oneBefore, twoBefore) = (one.frame, two.frame)

        point(oneBefore.midX, oneBefore.midY, on: canvas)
            .click(forDuration: 0.1, thenDragTo: point(oneBefore.midX + 120, oneBefore.midY + 60, on: canvas))
        XCTAssertEqual(one.frame.minX, oneBefore.minX + 120, accuracy: 2)
        XCTAssertEqual(one.frame.minY, oneBefore.minY + 60, accuracy: 2)
        XCTAssertEqual(two.frame.minX, twoBefore.minX + 120, accuracy: 2)
        XCTAssertEqual(two.frame.minY, twoBefore.minY + 60, accuracy: 2)
        XCTAssertTrue(one.isSelected)
        XCTAssertTrue(two.isSelected)

        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(one.frame, oneBefore)
        XCTAssertEqual(two.frame, twoBefore)
    }

    /// The saved file is read with macOS's own unzip, not with Mindy's reader, and its
    /// expected nodes and links are written here by hand. The typed text has no "i",
    /// since `typeText` drops every "i" on the Mac these tests run on (CLAUDE.md).
    @MainActor
    func testTypingTabAndEnterOnAnEmptyMapSavesThreeNodesAndTheLastTwoReceiveStructuralLinksFromTheFirst() throws {
        let file = try emptyMap()
        let folder = file.deletingLastPathComponent()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)

        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        app.typeText("alpha one")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("beta two")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("gamma three")
        app.typeKey("s", modifierFlags: .command)

        var saved: [String: Any] = [:]
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"], in: folder),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (json["nodes"] as? [Any])?.count == 3
            else { return false }
            saved = json
            return true
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)

        let nodes = try XCTUnwrap(saved["nodes"] as? [[String: Any]])
        var ids: [String: Int] = [:]
        for node in nodes {
            ids[try XCTUnwrap(node["title"] as? String)] = try XCTUnwrap(node["id"] as? Int)
        }
        XCTAssertEqual(Set(ids.keys), ["alpha one", "beta two", "gamma three"])
        let first = try XCTUnwrap(ids["alpha one"])
        let child = try XCTUnwrap(ids["beta two"])
        let sibling = try XCTUnwrap(ids["gamma three"])
        let links = try XCTUnwrap(saved["links"] as? [[String: Any]]).map { link in
            SavedLink(source: link["source"] as? Int ?? -1, target: link["target"] as? Int ?? -1, isStructural: link["isStructural"] as? Bool ?? false)
        }
        XCTAssertEqual(links, [
            SavedLink(source: first, target: child, isStructural: true),
            SavedLink(source: first, target: sibling, isStructural: true),
        ])
        app.terminate()

        let reopened = launch(app, opening: file)
        let labels = reopened.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(labels.sorted(), ["alpha one", "beta two", "gamma three"])
    }

    /// A relationship link's text is drawn where the link is, so clicking it selects the link.
    @MainActor
    func testALinkTextTypedInTheInspectorIsDrawnSavedAndShownAgainAfterReopening() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("top")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("under")
        app.typeKey(.escape, modifierFlags: [])
        choose("Draw Link", in: app)
        canvas.descendants(matching: .layoutItem)["top"].click()

        let field = app.textFields["linkText"]
        field.click()
        field.typeText("feeds back")
        field.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(canvas.staticTexts["feeds back"].waitForExistence(timeout: 5))
        app.typeKey("s", modifierFlags: .command)
        XCTAssertEqual(savedLinkTexts(of: file), ["feeds back"])
        app.terminate()

        let reopened = launch(app, opening: file)
        let text = reopened.staticTexts["feeds back"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        text.click()
        XCTAssertEqual(app.textFields["linkText"].value as? String, "feeds back")
    }

    /// Saving does not wait for the field to lose the keyboard.
    @MainActor
    func testALinkTextStillBeingTypedIsSaved() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("top")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("under")
        app.typeKey(.escape, modifierFlags: [])
        choose("Draw Link", in: app)
        canvas.descendants(matching: .layoutItem)["top"].click()

        let field = app.textFields["linkText"]
        field.click()
        field.typeText("feeds back")
        app.typeKey("s", modifierFlags: .command)
        XCTAssertEqual(savedLinkTexts(of: file), ["feeds back"])
    }

    /// Waits until a saved link has text, since saving takes a moment.
    private func savedLinkTexts(of file: URL) -> [String] {
        var texts: [String] = []
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"], in: file.deletingLastPathComponent()),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let links = json["links"] as? [[String: Any]]
            else { return false }
            texts = links.compactMap { $0["text"] as? String }
            return !texts.isEmpty
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        return texts
    }

    /// Waits until the saved file has `count` links, since saving takes a moment.
    private func savedLinks(of file: URL, count: Int) throws -> [SavedLink] {
        var saved: [[String: Any]] = []
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"], in: file.deletingLastPathComponent()),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let links = json["links"] as? [[String: Any]], links.count == count
            else { return false }
            saved = links
            return true
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        return saved.map { link in
            SavedLink(source: link["source"] as? Int ?? -1, target: link["target"] as? Int ?? -1, isStructural: link["isStructural"] as? Bool ?? false)
        }
    }

    private func savedNode(titled title: String, in file: URL) throws -> [String: Any] {
        let data = try run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"], in: file.deletingLastPathComponent())
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap((json["nodes"] as? [[String: Any]])?.first { $0["title"] as? String == title })
    }

    private func id(of title: String, in file: URL) throws -> Int {
        try XCTUnwrap(savedNode(titled: title, in: file)["id"] as? Int)
    }

    @MainActor
    private func choose(_ item: String, in app: XCUIApplication) {
        app.menuBars.menuBarItems["Map"].click()
        app.menuBars.menuItems[item].click()
    }

    /// A link drawn from a node back to its source is born a relationship link. Making
    /// it structural would loop the structure, so the app refuses and says why, and the
    /// link stays a relationship link, still selected, so Delete removes it.
    @MainActor
    func testALinkThatWouldLoopTheStructureIsRefusedWithItsReason() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("top")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("under")
        app.typeKey(.escape, modifierFlags: [])

        choose("Draw Link", in: app)
        canvas.descendants(matching: .layoutItem)["top"].click()
        choose("Structural Link", in: app)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["This link can't join the structure, because the structure would loop back on itself."].exists)
        sheet.buttons["OK"].click()

        app.typeKey("s", modifierFlags: .command)
        let links = try savedLinks(of: file, count: 2)
        let top = try id(of: "top", in: file)
        let under = try id(of: "under", in: file)
        XCTAssertEqual(links, [
            SavedLink(source: top, target: under, isStructural: true),
            SavedLink(source: under, target: top, isStructural: false),
        ])

        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("s", modifierFlags: .command)
        XCTAssertEqual(try savedLinks(of: file, count: 1), [SavedLink(source: top, target: under, isStructural: true)])
        XCTAssertEqual(canvas.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label).sorted(), ["top", "under"])
    }

    /// Folding hides what only the folded node leads to. Marking a node central turns
    /// the structural link it receives into a relationship link.
    @MainActor
    func testFoldAndCentralNodeCommandsChangeTheMap() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let labels = { canvas.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label).sorted() }
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("root")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("one")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("deep")
        app.typeKey(.escape, modifierFlags: [])

        canvas.descendants(matching: .layoutItem)["one"].click()
        choose("Fold", in: app)
        XCTAssertEqual(labels(), ["one", "root"])
        choose("Fold", in: app)
        XCTAssertEqual(labels(), ["deep", "one", "root"])

        choose("Central Node", in: app)
        app.typeKey("s", modifierFlags: .command)
        let links = try savedLinks(of: file, count: 2)
        let root = try id(of: "root", in: file)
        let one = try id(of: "one", in: file)
        let deep = try id(of: "deep", in: file)
        XCTAssertEqual(Set(links.map { "\($0.source)>\($0.target) \($0.isStructural)" }), ["\(root)>\(one) false", "\(one)>\(deep) true"])
    }

    /// The badge sits 4 points right of a folded main node on the right, and is 16
    /// points wide, so at zoom 1 its middle is 12 points past the node's right edge.
    @MainActor
    func testClickingAFoldBadgeUnfoldsItsNode() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let labels = { canvas.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label).sorted() }
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("root")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("one")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("deep")
        app.typeKey(.escape, modifierFlags: [])
        let one = canvas.descendants(matching: .layoutItem)["one"]
        one.click()
        choose("Fold", in: app)
        XCTAssertEqual(labels(), ["one", "root"])

        one.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: 12, dy: 0)).click()
        XCTAssertEqual(labels(), ["deep", "one", "root"])
    }

    /// Dropped just above its sibling, a node goes before it in its source's order.
    /// Dropped away from its siblings, it stays where it was dropped, until Unpin hands
    /// it back to the layout.
    @MainActor
    func testDraggingReordersAmongSiblingsAndPinsElsewhereUntilUnpinned() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("root")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("one")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("two")
        app.typeKey(.escape, modifierFlags: [])
        let one = canvas.descendants(matching: .layoutItem)["one"]
        let two = canvas.descendants(matching: .layoutItem)["two"]
        XCTAssertLessThan(one.frame.midY, two.frame.midY)

        two.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.3, thenDragTo: one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.2)))
        XCTAssertLessThan(two.frame.midY, one.frame.midY, "two did not move above one")
        let stacked = (one: one.frame, two: two.frame)
        app.typeKey("s", modifierFlags: .command)
        let order = try savedLinks(of: file, count: 2).map(\.target)
        XCTAssertEqual(order, [try id(of: "two", in: file), try id(of: "one", in: file)])
        XCTAssertNil(try savedNode(titled: "two", in: file)["position"], "two was pinned instead of reordered")

        one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.3, thenDragTo: one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 250, dy: 120)))
        XCTAssertEqual(one.frame.midX, stacked.one.midX + 250, accuracy: 2)
        XCTAssertEqual(one.frame.midY, stacked.one.midY + 120, accuracy: 2)

        choose("Unpin", in: app)
        XCTAssertEqual(one.frame.midX, stacked.one.midX, accuracy: 1)
        XCTAssertEqual(one.frame.midY, stacked.one.midY, accuracy: 1)
        XCTAssertEqual(two.frame.midY, stacked.two.midY, accuracy: 1)
    }

    /// The saved node titled `title`, once a save has written one that passes `check`.
    private func savedNode(titled title: String, in file: URL, when check: @escaping ([String: Any]) -> Bool) -> [String: Any]? {
        var found: [String: Any]?
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"], in: file.deletingLastPathComponent()),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let node = (json["nodes"] as? [[String: Any]])?.first(where: { $0["title"] as? String == title }),
                  check(node)
            else { return false }
            found = node
            return true
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        return found
    }

    /// Marked central, root is a balanced map with one and two on its right and three on
    /// its left. Dropped above three, one crosses to the left, which leaves the map
    /// unbalanced with only two on its right. Balanced Map deals the three out again.
    @MainActor
    func testDraggingAcrossAMapMakesItUnbalancedAndBalancedMapUndoesThat() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let node = { (title: String) in canvas.descendants(matching: .layoutItem)[title] }
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        app.typeText("root")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("one")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("two")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("three")
        app.typeKey(.escape, modifierFlags: [])
        node("root").click()
        choose("Central Node", in: app)
        XCTAssertGreaterThan(node("one").frame.midX, node("root").frame.midX)
        XCTAssertLessThan(node("three").frame.midX, node("root").frame.midX)

        node("one").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.3, thenDragTo: node("three").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -0.2)))
        XCTAssertLessThan(node("one").frame.midX, node("root").frame.midX, "one did not cross to the left")
        XCTAssertLessThan(node("one").frame.midY, node("three").frame.midY, "one is not above three")
        app.typeKey("s", modifierFlags: .command)
        let unbalanced = savedNode(titled: "root", in: file) { $0["rightCount"] != nil }
        XCTAssertEqual(unbalanced?["ownLayout"] as? String, "map")
        XCTAssertEqual(unbalanced?["rightCount"] as? Int, 1)

        node("root").click()
        choose("Balanced Map", in: app)
        XCTAssertGreaterThan(node("three").frame.midX, node("root").frame.midX, "three did not go back to the right")
        app.typeKey("s", modifierFlags: .command)
        let balanced = savedNode(titled: "root", in: file) { $0["rightCount"] == nil }
        XCTAssertEqual(balanced?["ownLayout"] as? String, "map")
    }

    @MainActor
    func testBalancedMapIsOffWhileABalancedMapIsFolded() throws {
        let file = try emptyMap()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        let node = { (title: String) in canvas.descendants(matching: .layoutItem)[title] }
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        app.typeText("root")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("one")
        app.typeKey(.escape, modifierFlags: [])
        node("root").click()
        choose("Central Node", in: app)
        let balancedMap = app.menuBars.menuItems["Balanced Map"]

        choose("Fold", in: app)
        app.menuBars.menuBarItems["Map"].click()
        XCTAssertFalse(balancedMap.isEnabled, "Balanced Map is on for a folded map")
        app.typeKey(.escape, modifierFlags: [])

        choose("Fold", in: app)
        app.menuBars.menuBarItems["Map"].click()
        XCTAssertTrue(balancedMap.isEnabled, "Balanced Map is off for an unfolded map")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// A title typed key by key is one undo step. Once every step is undone there is
    /// nothing to save, so closing the window does not ask.
    @MainActor
    func testUndoAndRedoStepThroughANewNodeItsTypedTitleAndItsDeletion() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        let labels = { canvas.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label) }

        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        app.typeText("alpha")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(labels(), ["alpha"])
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertEqual(labels(), [])

        let undo: XCUIElement.KeyModifierFlags = .command
        let redo: XCUIElement.KeyModifierFlags = [.command, .shift]
        let steps: [(XCUIElement.KeyModifierFlags, [String])] = [
            (undo, ["alpha"]), (undo, [""]), (undo, []),
            (redo, [""]), (redo, ["alpha"]), (redo, []),
            (undo, ["alpha"]), (undo, [""]), (undo, []),
        ]
        for (index, (modifiers, expected)) in steps.enumerated() {
            app.typeKey("z", modifierFlags: modifiers)
            XCTAssertEqual(labels(), expected, "step \(index)")
        }

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(canvas.waitForNonExistence(timeout: 5), "closing asked to save")
    }

    /// Of 101 edits only the last 100 are undone. The first one stays, so the map is still
    /// unsaved and closing asks.
    @MainActor
    func testUndoGoesBackAHundredStepsAndNoFurther() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        let labels = { canvas.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label) }

        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        for _ in 1...100 {
            app.typeKey(.return, modifierFlags: [])
        }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(labels().count, 101)

        for _ in 1...101 {
            app.typeKey("z", modifierFlags: .command)
        }
        XCTAssertEqual(labels(), [""])

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.sheets.firstMatch.waitForExistence(timeout: 5), "closing did not ask to save")
    }

    /// A node nudged and dropped back into its own gap among its siblings changes nothing,
    /// so the saved map stays saved and closing does not ask.
    @MainActor
    func testDroppingANodeBackIntoItsOwnPlaceLeavesTheMapSaved() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).doubleClick()
        app.typeText("root")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("one")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("two")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("ten")
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey("s", modifierFlags: .command)

        let two = canvas.descendants(matching: .layoutItem)["two"]
        let before = two.frame
        let middle = two.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.click(forDuration: 0.3, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 6)))
        XCTAssertEqual(two.frame, before)

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(canvas.waitForNonExistence(timeout: 5), "closing asked to save")
    }

    /// Text typed after a save, in the same editor, is a step of its own, so undoing it
    /// goes back to what was saved and closing then does not ask.
    @MainActor
    func testUndoAfterSavingWhileTypingGoesBackToWhatWasSaved() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try emptyMap())
        let labels = { canvas.descendants(matching: .layoutItem).allElementsBoundByIndex.map(\.label) }

        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleClick()
        app.typeText("ab")
        app.typeKey("s", modifierFlags: .command)
        app.typeText("c")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(labels(), ["abc"])

        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(labels(), ["ab"])
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(canvas.waitForNonExistence(timeout: 5), "closing asked to save")
    }
}

import XCTest

/// Settings, where every command's shortcut can be changed. Only keys `typeKey` sends on
/// this Mac are pressed (CLAUDE.md), and typed text has no "i".
final class ShortcutTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "shortcuts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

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

    @MainActor
    private func launch(_ app: XCUIApplication, opening file: URL, shortcuts: URL? = nil) -> XCUIElement {
        app.launch(library: folder.appending(path: "no-library.json"), opening: [file], shortcuts: shortcuts)
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func node(_ title: String, in canvas: XCUIElement) -> XCUIElement {
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    @MainActor
    private func openSettings(_ app: XCUIApplication) -> XCUIElement {
        app.menuBars.menuBarItems["Mindy"].click()
        app.menuBars.menuItems["Settings…"].click()
        let settings = app.windows["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        return settings
    }

    /// Searches for `title`, then records the keys on its shortcut. Keys go to the app, not
    /// to an element, which XCUITest may click first and so stop the recording.
    @MainActor
    private func record(
        _ key: String, _ modifiers: XCUIElement.KeyModifierFlags, for title: String, id: String, in app: XCUIApplication
    ) -> XCUIElement {
        let settings = app.windows["Settings"]
        let search = settings.searchFields["shortcutSearch"]
        search.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])
        app.typeText(title)
        let recorder = settings.buttons[id]
        XCTAssertTrue(recorder.waitForExistence(timeout: 5), id)
        recorder.click()
        app.typeKey(key, modifierFlags: modifiers)
        return recorder
    }

    @MainActor
    private func close(_ settings: XCUIElement) {
        settings.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(settings.waitForNonExistence(timeout: 5))
    }

    /// The items macOS adds to the menu when the app starts, by the identifier accessibility
    /// gives them, read on 2026-12-09. They are not commands.
    private static let addedByMacOS: Set = [
        "NSAlternateQuitMenuItem", "_openRecentDocument:", "clearRecentDocuments:", "closeAll:",
        "_handleInsertFromContactsCommand:", "_handleInsertFromPasswordsCommand:", "_handleInsertFromCreditCardsCommand:",
        "startDictation:", "orderFrontCharacterPalette:", "toggleTabBar:", "toggleTabOverview:", "toggleFullScreen:",
    ]

    /// The menu bar is read by accessibility, apart from the app. Accessibility names an item
    /// by its identifier, or by its action when it has none, so an item `ShortcutSettings`
    /// missed would still be counted here, and items sharing an action would share a name.
    @MainActor
    func testEveryItemMindyPutInTheMenuIsACommandInSettings() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try map())
        var ids: [String] = []
        var unnamed: [String] = []
        func walk(_ element: XCUIElementSnapshot) {
            if element.elementType == .menuItem, !element.title.isEmpty, !element.children.contains(where: { $0.elementType == .menu }) {
                if element.identifier.isEmpty {
                    unnamed.append(element.title)
                } else if !Self.addedByMacOS.contains(element.identifier) {
                    ids.append(element.identifier)
                }
            }
            element.children.forEach(walk)
        }
        for item in try app.menuBars.firstMatch.snapshot().children where item.title != "Apple" {
            walk(item)
        }

        XCTAssertEqual(unnamed, [])
        XCTAssertEqual(Set(ids).count, ids.count, "\(ids)")
        for id in ["showSettings:", "saveDocument:", "zoomOut:", "addFontTrait:#2", "chooseLayout:#3", "chooseMarker:#priority-1"] {
            XCTAssertTrue(ids.contains(id), id)
        }

        let settings = openSettings(app)
        let table = settings.tables["shortcuts"]
        XCTAssertEqual(table.tableRows.count, ids.count + 3)
        for (id, title) in [("canvas.addNode", "Canvas"), ("canvas.addSiblingNode", "Canvas"), ("canvas.deleteNode", "Canvas"), ("saveDocument:", "Save")] {
            let search = settings.searchFields["shortcutSearch"]
            search.click()
            app.typeKey("a", modifierFlags: .command)
            app.typeKey(.delete, modifierFlags: [])
            app.typeText(title)
            XCTAssertTrue(settings.buttons[id].waitForExistence(timeout: 5), id)
        }
    }

    @MainActor
    func testAShortcutGivenInSettingsReplacesTheOldOneAndIsThereAfterRelaunch() throws {
        let file = try map()
        let shortcuts = folder.appending(path: "shortcuts.json")
        let app = XCUIApplication()
        var plan = node("Plan", in: launch(app, opening: file, shortcuts: shortcuts))
        let width = plan.frame.width

        let settings = openSettings(app)
        let recorder = record("j", [.command, .control], for: "Zoom Out", id: "zoomOut:", in: app)
        XCTAssertEqual(recorder.title, "⌃⌘J")
        recorder.click()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertEqual(settings.staticTexts["shortcutMessage"].value as? String, "⌘W is already used by File › Close.")
        XCTAssertTrue(settings.exists)
        XCTAssertEqual(recorder.title, "⌃⌘J")
        close(settings)

        app.typeKey("-", modifierFlags: .command)
        XCTAssertEqual(plan.frame.width, width, accuracy: 1)
        app.typeKey("j", modifierFlags: [.command, .control])
        XCTAssertEqual(plan.frame.width, width / 1.25, accuracy: 1)

        app.terminate()
        plan = node("Plan", in: launch(app, opening: file, shortcuts: shortcuts))
        XCTAssertEqual(plan.frame.width, width, accuracy: 1)
        app.typeKey("j", modifierFlags: [.command, .control])
        XCTAssertEqual(plan.frame.width, width / 1.25, accuracy: 1)

        let reopened = openSettings(app)
        reopened.searchFields["shortcutSearch"].click()
        app.typeText("Zoom Out")
        reopened.buttons["zoomOut:"].click()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(reopened.buttons["zoomOut:"].title, "⌃⌘J")
        reopened.buttons["Restore Default"].click()
        XCTAssertEqual(reopened.buttons["zoomOut:"].title, "⌘-")
    }

    @MainActor
    func testAddNodeGivenAnotherShortcutTakesItOnTheCanvasAndInTheEditorAndTabNoLongerAdds() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map())
        let nodes = canvas.descendants(matching: .layoutItem)
        let settings = openSettings(app)
        XCTAssertEqual(record("k", [.command, .control], for: "Canvas", id: "canvas.addNode", in: app).title, "⌃⌘K")
        close(settings)

        node("Plan", in: canvas).click()
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertEqual(nodes.count, 2)
        app.typeKey("k", modifierFlags: [.command, .control])
        XCTAssertTrue(canvas.textViews.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(nodes.count, 3)

        app.typeText("Step")
        app.typeKey("k", modifierFlags: [.command, .control])
        let added = NSPredicate { _, _ in nodes.count == 4 }
        wait(for: [expectation(for: added, evaluatedWith: nil)], timeout: 5)
        XCTAssertTrue(node("Step", in: canvas).exists)
    }

    /// AppKit's key bindings read keypad Enter and ⇧↩ as Return, and ⌃H as Delete. Plan is
    /// a free node, so the first node is added with Tab, under it.
    @MainActor
    func testKeysMacOSReadsAsReturnOrDeleteDoWhatTheirCommandDoesUntilItHasAnotherKey() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try map())
        let nodes = canvas.descendants(matching: .layoutItem)
        let editor = canvas.textViews.firstMatch

        node("Plan", in: canvas).click()
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.typeText("Step")
        app.typeKey(.enter, modifierFlags: [])
        XCTAssertTrue(node("Step", in: canvas).waitForExistence(timeout: 5))
        app.typeText("Next")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(node("Next", in: canvas).waitForExistence(timeout: 5))
        XCTAssertEqual(nodes.count, 4)

        node("Step", in: canvas).click()
        app.typeKey(.enter, modifierFlags: [])
        app.typeText("More")
        app.typeKey(.escape, modifierFlags: [])
        node("Step", in: canvas).click()
        app.typeKey(.return, modifierFlags: .shift)
        app.typeText("Last")
        app.typeKey(.return, modifierFlags: .shift)
        XCTAssertTrue(editor.exists)
        XCTAssertEqual(nodes.count, 6)
        app.typeText("Row")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(node("More", in: canvas).waitForExistence(timeout: 5))
        XCTAssertTrue(nodes.matching(NSPredicate(format: "label BEGINSWITH %@", "Last")).firstMatch.waitForExistence(timeout: 5))

        node("More", in: canvas).click()
        app.typeKey("h", modifierFlags: .control)
        XCTAssertTrue(node("More", in: canvas).waitForNonExistence(timeout: 5))
        XCTAssertEqual(nodes.count, 5)

        let settings = openSettings(app)
        XCTAssertEqual(record("j", [.command, .control], for: "Canvas", id: "canvas.addSiblingNode", in: app).title, "⌃⌘J")
        XCTAssertEqual(record("k", [.command, .control], for: "Canvas", id: "canvas.deleteNode", in: app).title, "⌃⌘K")
        close(settings)
        node("Step", in: canvas).click()
        app.typeKey(.enter, modifierFlags: [])
        app.typeKey(.return, modifierFlags: .shift)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertFalse(editor.exists)
        XCTAssertEqual(nodes.count, 5)

        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        app.typeText("Sub")
        app.typeKey(.enter, modifierFlags: [])
        XCTAssertTrue(editor.exists)
        XCTAssertEqual(nodes.count, 6)
        app.typeKey(.escape, modifierFlags: [])

        let sub = node("Sub", in: canvas)
        sub.click()
        app.typeKey("h", modifierFlags: .control)
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(sub.exists)
        XCTAssertEqual(nodes.count, 6)
        app.typeKey("k", modifierFlags: [.command, .control])
        XCTAssertTrue(sub.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testRemoveShortcutTakesAShortcutAwayAndRestoreAllDefaultsBringsItBack() throws {
        let app = XCUIApplication()
        let plan = node("Plan", in: launch(app, opening: try map()))
        let width = plan.frame.width

        let settings = openSettings(app)
        let recorder = record("j", [.command, .control], for: "Zoom Out", id: "zoomOut:", in: app)
        XCTAssertEqual(recorder.title, "⌃⌘J")
        settings.buttons["Remove Shortcut"].click()
        XCTAssertEqual(recorder.title, "")
        close(settings)
        app.typeKey("-", modifierFlags: .command)
        app.typeKey("j", modifierFlags: [.command, .control])
        XCTAssertEqual(plan.frame.width, width, accuracy: 1)

        let reopened = openSettings(app)
        reopened.buttons["Restore All Defaults"].click()
        let search = reopened.searchFields["shortcutSearch"]
        search.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])
        app.typeText("Zoom Out")
        XCTAssertEqual(reopened.buttons["zoomOut:"].title, "⌘-")
        close(reopened)
        app.typeKey("-", modifierFlags: .command)
        XCTAssertEqual(plan.frame.width, width / 1.25, accuracy: 1)
    }

    /// Close All is an item macOS adds to the File menu, with ⌥⌘W.
    @MainActor
    func testAShortcutOfAnItemMacOSAddedCannotBeGivenToACommand() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try map())
        let settings = openSettings(app)
        let recorder = record("w", [.command, .option], for: "Zoom Out", id: "zoomOut:", in: app)
        XCTAssertEqual(settings.staticTexts["shortcutMessage"].value as? String, "⌥⌘W is already used by File › Close All.")
        XCTAssertEqual(recorder.title, "⌘-")
    }

    /// The file is the user's even when Mindy cannot read it, so a change made after that
    /// is not saved over it.
    @MainActor
    func testAShortcutsFileMindyCannotReadIsLeftAsItWas() throws {
        let shortcuts = folder.appending(path: "shortcuts.json")
        let unreadable = Data("not shortcuts".utf8)
        try unreadable.write(to: shortcuts)
        let app = XCUIApplication()
        app.launch(library: folder.appending(path: "no-library.json"), opening: [try map()], shortcuts: shortcuts)
        let message = "Mindy couldn't read its shortcuts."
        XCTAssertTrue(app.staticTexts[message].waitForExistence(timeout: 10))
        app.dialogs.containing(.staticText, identifier: message).firstMatch.buttons["OK"].click()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "canvas").firstMatch.waitForExistence(timeout: 10))

        let settings = openSettings(app)
        XCTAssertEqual(record("j", [.command, .control], for: "Zoom Out", id: "zoomOut:", in: app).title, "⌃⌘J")
        close(settings)
        app.terminate()
        XCTAssertEqual(try Data(contentsOf: shortcuts), unreadable)
    }

    /// The shortcuts file is missing, so Mindy starts from the defaults, but its folder takes
    /// no new files. Saying so once is enough: the next change is not written.
    @MainActor
    func testAShortcutsFileThatCannotBeWrittenSaysSoOnce() throws {
        let locked = folder.appending(path: "locked")
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        addTeardownBlock { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        let shortcuts = locked.appending(path: "shortcuts.json")
        let app = XCUIApplication()
        _ = launch(app, opening: try map(), shortcuts: shortcuts)
        let text = "Mindy couldn't save its shortcuts."
        let message = app.staticTexts[text]

        _ = openSettings(app)
        XCTAssertEqual(record("j", [.command, .control], for: "Zoom Out", id: "zoomOut:", in: app).title, "⌃⌘J")
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        app.dialogs.containing(.staticText, identifier: text).firstMatch.buttons["OK"].click()
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: message)], timeout: 10)
        XCTAssertEqual(record("k", [.command, .control], for: "Zoom Out", id: "zoomOut:", in: app).title, "⌃⌘K")
        XCTAssertFalse(message.waitForExistence(timeout: 3))
        XCTAssertFalse(FileManager.default.fileExists(atPath: shortcuts.path))
    }
}

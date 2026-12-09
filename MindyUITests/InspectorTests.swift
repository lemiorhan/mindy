import XCTest

/// Each test writes its map and its style library by hand into the runner's temporary
/// folder, since the runner is sandboxed (CLAUDE.md). The map's one theme is the .mindy
/// contract fixture's, renamed, with a main fill of its own. Colors expected on screen
/// and in the saved file are written here by hand.
final class InspectorTests: XCTestCase {
    private static let contract = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "MindyCore/Tests/MindyCoreTests/Fixtures/mindy-contract/map.json")

    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "inspector-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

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

    private func color(_ red: Int, _ green: Int, _ blue: Int) -> [String: Any] {
        ["red": Double(red) / 255, "green": Double(green) / 255, "blue": Double(blue) / 255, "alpha": 1]
    }

    private func theme(mainFill: [String: Any]) throws -> [String: Any] {
        let contract = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: Self.contract)) as? [String: Any])
        var theme = try XCTUnwrap((contract["themes"] as? [[String: Any]])?.first)
        theme["id"] = "kept"
        theme["name"] = "Kept"
        var main = try XCTUnwrap(theme["main"] as? [String: Any])
        main["fill"] = ["kind": "color", "color": mainFill]
        theme["main"] = main
        return theme
    }

    /// A center, "Plan", gives a structural link to one main node, "Task".
    private func map(mainFill: [String: Any]) throws -> URL {
        let map: [String: Any] = [
            "version": 1,
            "defaultTheme": "kept",
            "themes": [try theme(mainFill: mainFill)],
            "nodes": [
                ["id": 1, "title": "Plan", "isCenter": true, "position": ["x": 0, "y": 0]],
                ["id": 2, "title": "Task"],
            ],
            "links": [["id": 3, "source": 1, "target": 2, "isStructural": true]],
        ]
        try JSONSerialization.data(withJSONObject: map).write(to: folder.appending(path: "map.json"))
        _ = try run("/usr/bin/zip", ["-q", "-X", "kept.mindy", "map.json"])
        return folder.appending(path: "kept.mindy")
    }

    private func library(themes: [[String: Any]]) throws -> URL {
        let url = folder.appending(path: "Library.json")
        try JSONSerialization.data(withJSONObject: ["version": 1, "themes": themes, "palettes": []]).write(to: url)
        return url
    }

    @MainActor
    private func launch(_ app: XCUIApplication, opening file: URL, library: URL) -> XCUIElement {
        app.launch(library: library, opening: [file])
        let canvas = app.descendants(matching: .any).matching(identifier: "canvas").firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        return canvas
    }

    @MainActor
    private func select(_ title: String, in canvas: XCUIElement) {
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", title)).firstMatch.click()
    }

    private func savedMap(of file: URL, where done: @escaping ([String: Any]) -> Bool) -> [String: Any] {
        var saved: [String: Any] = [:]
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"]),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  done(json)
            else { return false }
            saved = json
            return true
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        return saved
    }

    private func assertColor(_ value: Any?, _ red: Int, _ green: Int, _ blue: Int, file: StaticString = #filePath, line: UInt = #line) {
        guard let color = value as? [String: Double] else {
            return XCTFail("not a color: \(String(describing: value))", file: file, line: line)
        }
        for (key, expected) in [("red", red), ("green", green), ("blue", blue)] {
            XCTAssertEqual(color[key] ?? -1, Double(expected) / 255, accuracy: 0.002, key, file: file, line: line)
        }
    }

    /// The contract's theme has a palette whose first color is #0066CC, and a main level
    /// whose color is the gray (0.3, 0.3, 0.3).
    @MainActor
    func testTurningOffPaletteColorsGivesMainNodesTheThemesColorIsSavedAndUndone() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let app = XCUIApplication()
        let canvas = launch(app, opening: file, library: try library(themes: []))
        select("Task", in: canvas)
        let checkbox = app.checkBoxes["mainNodesUsePalette"]
        XCTAssertEqual(checkbox.value as? Int, 1)
        XCTAssertEqual(app.textFields["colorHex"].value as? String, "#0066CC")

        checkbox.click()
        XCTAssertEqual(checkbox.value as? Int, 0)
        XCTAssertEqual(app.textFields["colorHex"].value as? String, "#4D4D4D")
        app.typeKey("s", modifierFlags: .command)
        let saved = savedMap(of: file) { $0["mainNodesUsePalette"] != nil }
        XCTAssertEqual(saved["mainNodesUsePalette"] as? Bool, false)

        app.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(checkbox.value as? Int, 1)
        XCTAssertEqual(app.textFields["colorHex"].value as? String, "#0066CC")
    }

    /// The acceptance test of T10 (`docs/plan.md`).
    @MainActor
    func testAMapWhoseThemeIsNotInTheLibraryOpensInItsOwnCopysColors() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let app = XCUIApplication()
        let canvas = launch(app, opening: file, library: try library(themes: []))
        XCTAssertFalse(app.sheets.firstMatch.waitForExistence(timeout: 2))

        select("Task", in: canvas)
        XCTAssertEqual(app.textFields["fillHex"].value as? String, "#12AB34")
        XCTAssertEqual(app.popUpButtons["mapTheme"].value as? String, "Kept")
    }

    @MainActor
    func testAMapWhoseThemeChangedInTheLibraryOffersTheNewCopyAndTakingItIsSaved() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let app = XCUIApplication()
        let canvas = launch(app, opening: file, library: try library(themes: [theme(mainFill: color(0xAB, 0x12, 0x34))]))
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["Update"].click()

        select("Task", in: canvas)
        XCTAssertEqual(app.textFields["fillHex"].value as? String, "#AB1234")
        app.typeKey("s", modifierFlags: .command)
        let saved = savedMap(of: file) { json in
            let main = ((json["themes"] as? [[String: Any]])?.first?["main"] as? [String: Any])?["fill"] as? [String: Any]
            return ((main?["color"] as? [String: Double])?["red"]).map { $0 > 0.5 } ?? false
        }
        let main = try XCTUnwrap((saved["themes"] as? [[String: Any]])?.first?["main"] as? [String: Any])
        assertColor((main["fill"] as? [String: Any])?["color"], 0xAB, 0x12, 0x34)
    }

    /// The library holds "Other", whose main fill differs from the map's own theme.
    /// Choosing it for the map drops the map's old theme, which no node uses any more.
    /// Mindy's own theme, named "Mindy", is chosen for the center.
    @MainActor
    func testThemesChosenFromTheLibraryAreCopiedIntoTheSavedMap() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        var other = try theme(mainFill: color(0x56, 0x78, 0x9A))
        other["id"] = "other"
        other["name"] = "Other"
        let app = XCUIApplication()
        let canvas = launch(app, opening: file, library: try library(themes: [other]))

        let mapTheme = app.popUpButtons["mapTheme"]
        mapTheme.click()
        mapTheme.menuItems["Other"].click()
        select("Task", in: canvas)
        XCTAssertEqual(app.textFields["fillHex"].value as? String, "#56789A")
        select("Plan", in: canvas)
        let nodeTheme = app.popUpButtons["nodeTheme"]
        nodeTheme.click()
        nodeTheme.menuItems["Mindy"].click()
        app.typeKey("s", modifierFlags: .command)

        let saved = savedMap(of: file) { json in json["defaultTheme"] as? String == "other" && (json["themes"] as? [Any])?.count == 2 }
        let themes = try XCTUnwrap(saved["themes"] as? [[String: Any]])
        XCTAssertEqual(themes.compactMap { $0["id"] as? String }.sorted(), ["mindy", "other"])
        let main = try XCTUnwrap(themes.first { $0["id"] as? String == "other" }?["main"] as? [String: Any])
        assertColor((main["fill"] as? [String: Any])?["color"], 0x56, 0x78, 0x9A)
        let plan = try XCTUnwrap((saved["nodes"] as? [[String: Any]])?.first { $0["id"] as? Int == 1 })
        XCTAssertEqual(plan["ownTheme"] as? String, "mindy")
    }

    /// The library file does not exist when the app opens, and opening it writes nothing.
    @MainActor
    func testTheMapsThemeIsSavedToTheLibraryFileAndRemovedFromIt() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let library = folder.appending(path: "Library.json")
        let app = XCUIApplication()
        _ = launch(app, opening: file, library: library)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.path))

        func libraryThemes() -> [[String: Any]]? {
            (try? JSONSerialization.jsonObject(with: Data(contentsOf: library)) as? [String: Any])?["themes"] as? [[String: Any]]
        }
        func waitForLibrary(_ ids: [String]) {
            let written = expectation(for: NSPredicate { _, _ in
                libraryThemes()?.compactMap { $0["id"] as? String }.sorted() == ids
            }, evaluatedWith: nil)
            wait(for: [written], timeout: 10)
        }
        app.buttons["saveTheme"].click()
        waitForLibrary(["kept", "mindy"])
        let main = try XCTUnwrap(libraryThemes()?.first { $0["id"] as? String == "kept" }?["main"] as? [String: Any])
        assertColor((main["fill"] as? [String: Any])?["color"], 0x12, 0xAB, 0x34)

        app.buttons["removeTheme"].click()
        waitForLibrary(["mindy"])
    }

    /// The library is the user's own file: one Mindy cannot read is left as it is. The
    /// library changes before Remove from Library is enabled, so the file would be
    /// written by then.
    @MainActor
    func testALibraryMindyCannotReadIsNotOverwritten() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let library = folder.appending(path: "Library.json")
        let unreadable = Data("not a library".utf8)
        try unreadable.write(to: library)
        let app = XCUIApplication()
        _ = launch(app, opening: file, library: library)
        let text = "Mindy uses its own theme until the library is fixed, and won't save changes to it."
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 10))
        let reason = NSPredicate(format: "value BEGINSWITH %@ OR label BEGINSWITH %@", "The style library can't be read", "The style library can't be read")
        XCTAssertTrue(app.dialogs.staticTexts.matching(reason).firstMatch.exists)
        app.dialogs.containing(.staticText, identifier: text).firstMatch.buttons["OK"].click()

        app.buttons["saveTheme"].click()
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: app.buttons["removeTheme"])], timeout: 10)
        XCTAssertEqual(try Data(contentsOf: library), unreadable)
    }

    /// A library Mindy has no permission to read is the user's file all the same. Its
    /// content is a library Mindy could read, so only the permission keeps it from being used.
    @MainActor
    func testALibraryMindyMayNotReadIsNotOverwritten() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let library = try library(themes: [])
        let original = try Data(contentsOf: library)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: library.path)
        addTeardownBlock { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: library.path) }
        let app = XCUIApplication()
        _ = launch(app, opening: file, library: library)
        let text = "Mindy uses its own theme until the library is fixed, and won't save changes to it."
        // Without the warning the file must still be compared: losing it is the failure that matters.
        let warned = app.staticTexts[text].waitForExistence(timeout: 10)
        if warned {
            app.dialogs.containing(.staticText, identifier: text).firstMatch.buttons["OK"].click()
        }

        app.buttons["saveTheme"].click()
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: app.buttons["removeTheme"])], timeout: 10)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: library.path)
        XCTAssertEqual(try Data(contentsOf: library), original)
        XCTAssertTrue(warned)
    }

    /// The library file is missing, so Mindy starts from its default library, but its
    /// folder takes no new files. Saying so once is enough: the next change is not written.
    @MainActor
    func testALibraryThatCannotBeWrittenSaysSoOnce() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let locked = folder.appending(path: "locked")
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        addTeardownBlock { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        let app = XCUIApplication()
        _ = launch(app, opening: file, library: locked.appending(path: "Library.json"))
        let message = app.staticTexts["Mindy couldn't save the library."]

        app.buttons["saveTheme"].click()
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        app.dialogs.containing(.staticText, identifier: "Mindy couldn't save the library.").firstMatch.buttons["OK"].click()
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: message)], timeout: 10)
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: app.buttons["removeTheme"])], timeout: 10)
        app.buttons["removeTheme"].click()
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: app.buttons["removeTheme"])], timeout: 10)
        XCTAssertFalse(message.waitForExistence(timeout: 3))
    }

    /// The hex is typed in lower case and without "#".
    @MainActor
    func testAFillTypedAsHexIsTheSelectedNodesOwnFillInTheSavedFile() throws {
        let file = try map(mainFill: color(0x12, 0xAB, 0x34))
        let app = XCUIApplication()
        let canvas = launch(app, opening: file, library: try library(themes: []))

        select("Task", in: canvas)
        let hex = app.textFields["fillHex"]
        hex.click()
        hex.typeKey("a", modifierFlags: .command)
        hex.typeText("c0ffee")
        hex.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(hex.value as? String, "#C0FFEE")
        app.typeKey("s", modifierFlags: .command)

        let saved = savedMap(of: file) { json in
            (json["nodes"] as? [[String: Any]])?.contains { ($0["style"] as? [String: Any])?["fill"] != nil && $0["id"] as? Int == 2 } ?? false
        }
        let task = try XCTUnwrap((saved["nodes"] as? [[String: Any]])?.first { $0["id"] as? Int == 2 })
        assertColor((task["style"] as? [String: Any])?["fill"], 0xC0, 0xFF, 0xEE)
    }
}

import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Markers, images, web addresses, notes and formatted titles, edited in the app and
/// read back from the saved file with macOS's own unzip. Typed text has no "i", since
/// `typeText` drops every "i" on the Mac these tests run on (CLAUDE.md).
final class ContentTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "content-\(UUID().uuidString)")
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

    private func png() throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A free node titled "Plan", with an image when `image` is true.
    private func map(image: Bool = false, webAddress: String? = nil) throws -> URL {
        var plan: [String: Any] = ["id": 1, "title": "Plan", "position": ["x": 0, "y": 0]]
        plan["webAddress"] = webAddress
        var files = ["map.json"]
        if image {
            try FileManager.default.createDirectory(at: folder.appending(path: "images"), withIntermediateDirectories: true)
            try png().write(to: folder.appending(path: "images/red"))
            plan["image"] = ["file": "images/red", "width": 40, "height": 40]
            files.append("images/red")
        }
        let map: [String: Any] = ["version": 1, "nodes": [plan], "links": []]
        try JSONSerialization.data(withJSONObject: map).write(to: folder.appending(path: "map.json"))
        try run("/usr/bin/zip", ["-q", "-X", "plan.mindy"] + files)
        return folder.appending(path: "plan.mindy")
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

    /// Saves, then waits until the saved node titled `title` passes `done`.
    @MainActor
    private func saved(_ title: String, in file: URL, app: XCUIApplication, where done: @escaping ([String: Any]) -> Bool) -> [String: Any]? {
        app.typeKey("s", modifierFlags: .command)
        return written(title, in: file, where: done)
    }

    /// Waits until the saved node titled `title` passes `done`.
    private func written(_ title: String, in file: URL, where done: @escaping ([String: Any]) -> Bool) -> [String: Any]? {
        var found: [String: Any]?
        let written = expectation(for: NSPredicate { _, _ in
            guard let data = try? self.run("/usr/bin/unzip", ["-p", file.lastPathComponent, "map.json"]),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let node = (json["nodes"] as? [[String: Any]])?.first(where: { ($0["title"] as? String) == title }),
                  done(node)
            else { return false }
            found = node
            return true
        }, evaluatedWith: nil)
        wait(for: [written], timeout: 10)
        return found
    }

    @MainActor
    func testAMarkerChosenFromTheMapMenuIsSavedAndChoosingItAgainRemovesIt() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).click()

        choose("Map", "Marker", "Flag", "Red Flag", in: app)
        XCTAssertEqual(saved("Plan", in: file, app: app) { $0["markers"] != nil }?["markers"] as? [String], ["flag-red"])

        choose("Map", "Marker", "Flag", "Red Flag", in: app)
        XCTAssertNotNil(saved("Plan", in: file, app: app) { $0["markers"] == nil })
    }

    @MainActor
    func testRemoveImageTakesTheImageOutOfTheSavedNode() throws {
        let file = try map(image: true)
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).click()

        choose("Map", "Remove Image", in: app)
        XCTAssertNotNil(saved("Plan", in: file, app: app) { $0["image"] == nil })
    }

    /// A map's web address comes from whoever wrote the map. One that is not a web page
    /// or a mail address is shown in full and opened only when asked to. No app opens
    /// this scheme, so nothing opens even if the question is missing.
    @MainActor
    func testAWebAddressThatIsNotAWebPageIsOpenedOnlyAfterAsking() throws {
        let file = try map(webAddress: "mindy-nothing:here")
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).click()

        choose("Map", "Open Web Address", in: app)
        let text = "This address is not a web page. Open it anyway?"
        let question = app.staticTexts[text]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        let alert = app.dialogs.containing(.staticText, identifier: text).firstMatch
        XCTAssertTrue(alert.staticTexts["mindy-nothing:here"].exists)
        alert.buttons["Cancel"].click()
        wait(for: [expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: question)], timeout: 5)
    }

    /// The inspector writes to the selected node. Clicking another node ends the typing
    /// before the selection moves, so the note goes to the node it was typed for.
    @MainActor
    func testAWebAddressAndANoteTypedInTheInspectorAreSavedOnTheirNode() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).doubleClick()
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("Task")
        app.typeKey(.escape, modifierFlags: [])
        node("Plan", in: canvas).click()

        let address = app.textFields["webAddress"]
        address.click()
        address.typeText("https://example.com")
        address.typeKey(.return, modifierFlags: [])
        let note = app.textViews["note"]
        note.click()
        note.typeText("Call the team")
        node("Task", in: canvas).click()

        let plan = saved("Plan", in: file, app: app) { $0["note"] != nil }
        XCTAssertEqual(plan?["webAddress"] as? String, "https://example.com")
        XCTAssertEqual(plan?["note"] as? String, "Call the team")
        XCTAssertNotNil(saved("Task", in: file, app: app) { $0["note"] == nil && $0["webAddress"] == nil && $0["titleRuns"] == nil })
    }

    /// Saving does not wait for the field to lose the keyboard.
    @MainActor
    func testAWebAddressOrANoteStillBeingTypedIsSaved() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).click()

        let address = app.textFields["webAddress"]
        address.click()
        address.typeText("https://example.com")
        XCTAssertEqual(saved("Plan", in: file, app: app) { $0["webAddress"] != nil }?["webAddress"] as? String, "https://example.com")

        let note = app.textViews["note"]
        note.click()
        note.typeText("Call the team")
        XCTAssertEqual(saved("Plan", in: file, app: app) { $0["note"] != nil }?["note"] as? String, "Call the team")
    }

    @MainActor
    func testClosingTheWindowWhileANoteIsBeingTypedAsksToSaveIt() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).click()
        let note = app.textViews["note"]
        note.click()
        note.typeText("Call the team")

        app.typeKey("w", modifierFlags: .command)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["Save"].click()
        XCTAssertEqual(written("Plan", in: file) { $0["note"] != nil }?["note"] as? String, "Call the team")
    }

    /// A free node's font in the default theme is the system font at weight 400, so Bold
    /// is weight 700 and nothing else. The second edit opens the title with its formats,
    /// and what is typed at its end takes the format of the text before it.
    @MainActor
    func testFormatsChosenWhileEditingATitleAreSavedAsRunsAndKeptByTheNextEdit() throws {
        let file = try map()
        let app = XCUIApplication()
        let canvas = launch(app, opening: file)
        node("Plan", in: canvas).doubleClick()
        app.typeText("Plan now")
        app.typeKey("a", modifierFlags: .command)
        choose("Format", "Bold", in: app)
        for _ in 0..<3 {
            app.typeKey(.rightArrow, modifierFlags: [])
        }
        app.typeKey(.leftArrow, modifierFlags: [.shift])
        app.typeKey(.leftArrow, modifierFlags: [.shift])
        app.typeKey(.leftArrow, modifierFlags: [.shift])
        choose("Format", "Strikethrough", in: app)
        app.typeKey(.escape, modifierFlags: [])

        let runs = { (node: [String: Any]) in (node["titleRuns"] as? [[String: Any]]) ?? [] }
        let bold = saved("Plan now", in: file, app: app) { runs($0).count == 2 }
        XCTAssertEqual(bold.map(runs)?.map { $0["text"] as? String }, ["Plan ", "now"])
        XCTAssertEqual(bold.map(runs)?.map { ($0["format"] as? [String: Any])?["fontWeight"] as? Int }, [700, 700])
        XCTAssertEqual(bold.map(runs)?.map { ($0["format"] as? [String: Any])?["strikethrough"] as? Bool }, [nil, true])
        XCTAssertEqual(bold.map(runs)?.map { Set((($0["format"] as? [String: Any]) ?? [:]).keys) }, [["fontWeight"], ["fontWeight", "strikethrough"]])

        node("Plan now", in: canvas).doubleClick()
        app.typeKey(.rightArrow, modifierFlags: [])
        app.typeText("s")
        app.typeKey(.escape, modifierFlags: [])
        let edited = saved("Plan nows", in: file, app: app) { runs($0).count == 2 }
        XCTAssertEqual(edited.map(runs)?.map { $0["text"] as? String }, ["Plan ", "nows"])
        XCTAssertEqual(edited.map(runs)?.map { ($0["format"] as? [String: Any])?["strikethrough"] as? Bool }, [nil, true])
    }

    /// The report is a sheet on the window, before anything else is asked.
    @MainActor
    func testAnXMindFileWithWhatMindyDoesNotReadOpensWithAReportOfIt() throws {
        let content: [[String: Any]] = [[
            "id": "sheet", "class": "sheet", "title": "Sheet",
            "rootTopic": ["id": "root", "class": "topic", "title": "Root", "labels": ["one", "two"]],
        ]]
        try JSONSerialization.data(withJSONObject: content).write(to: folder.appending(path: "content.json"))
        try run("/usr/bin/zip", ["-q", "-X", "labelled.xmind", "content.json"])
        let app = XCUIApplication()
        _ = launch(app, opening: folder.appending(path: "labelled.xmind"))

        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertTrue(sheet.staticTexts["Some of this file was not imported."].exists)
        XCTAssertTrue(sheet.staticTexts["Labels: 1"].exists)
        sheet.buttons["OK"].click()
        XCTAssertFalse(sheet.waitForExistence(timeout: 2))
    }
}

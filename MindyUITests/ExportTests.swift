import PDFKit
import XCTest

/// File > Export…. The panel opens in the map's folder with the map's name, so pressing
/// Save writes the export next to the map.
final class ExportTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { [folder] in try? FileManager.default.removeItem(at: folder!) }
    }

    /// Zips `content` alone, as `name`, and leaves only the zip in the folder.
    private func zip(_ content: Any, as entry: String, into name: String) throws -> URL {
        try JSONSerialization.data(withJSONObject: content).write(to: folder.appending(path: entry))
        let zip = Process()
        zip.executableURL = URL(filePath: "/usr/bin/zip")
        zip.arguments = ["-q", "-X", name, entry]
        zip.currentDirectoryURL = folder
        try zip.run()
        zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus, 0)
        try FileManager.default.removeItem(at: folder.appending(path: entry))
        return folder.appending(path: name)
    }

    private func write(nodes: [[String: Any]], links: [[String: Any]] = []) throws -> URL {
        try zip(["version": 1, "nodes": nodes, "links": links], as: "map.json", into: "map.mindy")
    }

    /// "Plan" gives "Budget", which gives "Rent". "Loose" is a free node.
    private func budgetMap() throws -> URL {
        try write(
            nodes: [
                ["id": 1, "title": "Plan", "isCenter": true, "position": ["x": 0, "y": 0]],
                ["id": 2, "title": "Budget"],
                ["id": 3, "title": "Rent"],
                ["id": 4, "title": "Loose", "position": ["x": 0, "y": 300]],
            ],
            links: [
                ["id": 5, "source": 1, "target": 2, "isStructural": true],
                ["id": 6, "source": 2, "target": 3, "isStructural": true],
            ]
        )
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
    private func openExportPanel(in app: XCUIApplication) -> XCUIElement {
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Export…"].click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        return sheet
    }

    @MainActor
    private func choose(_ format: String, in sheet: XCUIElement) {
        let popUp = sheet.popUpButtons["exportFormat"]
        popUp.click()
        popUp.menuItems[format].click()
    }

    /// Waits for the file, and for whoever writes it to finish.
    private func written(_ name: String) throws -> Data {
        let url = folder.appending(path: name)
        let exists = expectation(for: NSPredicate { _, _ in
            (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { $0 > 0 } ?? false
        }, evaluatedWith: nil)
        wait(for: [exists], timeout: 10)
        return try Data(contentsOf: url)
    }

    private func text(ofPDF data: Data) throws -> String {
        XCTAssertEqual(data.prefix(5), Data("%PDF-".utf8))
        return try XCTUnwrap(PDFDocument(data: data)?.string)
    }

    @MainActor
    func testExportingTheMapAsAPDFWritesEveryNodesTitleAsText() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try budgetMap())

        let sheet = openExportPanel(in: app)
        choose("PDF", in: sheet)
        sheet.buttons["OKButton"].click()

        let text = try text(ofPDF: try written("map.pdf"))
        for title in ["Plan", "Budget", "Rent", "Loose"] {
            XCTAssertTrue(text.contains(title), title)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["map.mindy", "map.pdf"])
    }

    /// An imported map has no file of its own until it is saved.
    @MainActor
    func testAMapImportedFromXMindIsExportedNextToTheXMindFile() throws {
        let content: [[String: Any]] = [["id": "sheet", "title": "Sheet", "rootTopic": ["id": "root", "title": "Plan"]]]
        let app = XCUIApplication()
        _ = launch(app, opening: try zip(content, as: "content.json", into: "plan.xmind"))

        let sheet = openExportPanel(in: app)
        choose("PDF", in: sheet)
        sheet.buttons["OKButton"].click()

        XCTAssertTrue(try text(ofPDF: try written("plan.pdf")).contains("Plan"))
    }

    @MainActor
    func testExportingOnlyTheSelectionWritesTheSelectedNodeAndTheNodesUnderIt() throws {
        let app = XCUIApplication()
        let canvas = launch(app, opening: try budgetMap())
        canvas.descendants(matching: .layoutItem).matching(NSPredicate(format: "label == %@", "Budget")).firstMatch.click()

        let sheet = openExportPanel(in: app)
        let selectionOnly = sheet.checkBoxes["exportSelectionOnly"]
        XCTAssertTrue(selectionOnly.isEnabled)
        XCTAssertEqual(selectionOnly.value as? Int, 0)
        selectionOnly.click()
        choose("PDF", in: sheet)
        sheet.buttons["OKButton"].click()

        let text = try text(ofPDF: try written("map.pdf"))
        XCTAssertTrue(text.contains("Budget"))
        XCTAssertTrue(text.contains("Rent"))
        XCTAssertFalse(text.contains("Plan"))
        XCTAssertFalse(text.contains("Loose"))
    }

    /// PNG is what the panel starts with.
    @MainActor
    func testAPNGHasTwoPixelsForEachPointOfThePDFsPage() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try budgetMap())

        openExportPanel(in: app).buttons["OKButton"].click()
        let png = try written("map.png")
        let sheet = openExportPanel(in: app)
        choose("PDF", in: sheet)
        sheet.buttons["OKButton"].click()
        let pdf = try written("map.pdf")

        XCTAssertEqual(png.prefix(8), Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        let image = try XCTUnwrap(NSBitmapImageRep(data: png))
        let page = try XCTUnwrap(PDFDocument(data: pdf)?.page(at: 0)).bounds(for: .mediaBox)
        XCTAssertEqual(Double(image.pixelsWide), (page.width * 2).rounded(.up), accuracy: 1)
        XCTAssertEqual(Double(image.pixelsHigh), (page.height * 2).rounded(.up), accuracy: 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["map.mindy", "map.pdf", "map.png"])
    }

    @MainActor
    func testWithoutASelectionOnlyTheWholeMapCanBeExported() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try budgetMap())

        let sheet = openExportPanel(in: app)

        XCTAssertFalse(sheet.checkBoxes["exportSelectionOnly"].isEnabled)
    }

    @MainActor
    func testAMapWithNoNodesCannotBeExported() throws {
        let app = XCUIApplication()
        _ = launch(app, opening: try write(nodes: []))

        app.menuBars.menuBarItems["File"].click()

        XCTAssertFalse(app.menuBars.menuItems["Export…"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }
}

import Foundation
import Testing
import ZIPFoundation
@testable import MindyCore

private func fixtures() throws -> URL {
    try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
}

/// The contract's one image, named by the SHA-256 that `shasum -a 256` gave for it.
private let contractImageName = "images/d5f988fdb666d0608066d2ac14b6188c1bb850dc9e36854c47a3abc6fc73cddd"

private func contractImage() throws -> URL {
    try fixtures().appending(path: "mindy-contract/\(contractImageName)")
}

/// The JSON the contract map is written as, typed out by hand in the writer's layout.
private func contractJSON() throws -> String {
    let text = try String(contentsOf: fixtures().appending(path: "mindy-contract/map.json"), encoding: .utf8)
    return text.hasSuffix("\n") ? String(text.dropLast()) : text
}

/// The theme of contractJSON(), typed out by hand as Swift values. Its levels between
/// them use every kind of paint, text color, shape and link shape.
private func oceanTheme() -> Theme {
    let gray = RGBAColor(red: 0.3, green: 0.3, blue: 0.3)
    let brown = RGBAColor(red: 0.5, green: 0.4, blue: 0.3)
    return Theme(
        id: ThemeID("ocean"),
        name: "Ocean",
        background: RGBAColor(red: 0.9, green: 0.95, blue: 1),
        palette: Palette(id: PaletteID("waves"), name: "Waves", colors: [
            RGBAColor(red: 0, green: 0.4, blue: 0.8), RGBAColor(red: 0, green: 0.6, blue: 0.6),
        ]),
        center: LevelStyle(
            color: RGBAColor(red: 0.05, green: 0.2, blue: 0.4), colorFlows: false, fill: .nodeColor, text: .contrasting,
            border: .none, borderWidth: 0, shape: .ellipse, font: TextFont(size: 24, weight: 700), alignment: .center,
            padding: CGSize(width: 20, height: 12), linkShape: .curve, linkWidth: 3, gapToTargets: 50, gapBetweenTargets: 35
        ),
        main: LevelStyle(
            color: gray, colorFlows: false, fill: .nodeColorTint, text: .contrastingWithNodeColor, border: .nodeColor,
            borderWidth: 1.5, shape: .capsule, font: TextFont(family: "Avenir Next", size: 18), alignment: .left,
            padding: CGSize(width: 18, height: 10), linkShape: .elbow, linkWidth: 2, gapToTargets: 26, gapBetweenTargets: 6
        ),
        sub: LevelStyle(
            color: gray, colorFlows: true, fill: .none, text: .color(RGBAColor(red: 0.1, green: 0.1, blue: 0.1)),
            border: .nodeColor, borderWidth: 1, shape: .underline, font: TextFont(size: 14, italic: true), alignment: .left,
            padding: CGSize(width: 6, height: 6), linkShape: .roundedElbow, linkWidth: 1, gapToTargets: 26, gapBetweenTargets: 8
        ),
        free: LevelStyle(
            color: brown, colorFlows: false, fill: .color(RGBAColor(red: 1, green: 1, blue: 1)),
            text: .color(RGBAColor(red: 0, green: 0, blue: 0)), border: .color(brown), borderWidth: 1, shape: .rect,
            font: TextFont(size: 16), alignment: .center, padding: CGSize(width: 11, height: 11), linkShape: .straight,
            linkWidth: 1, gapToTargets: 26, gapBetweenTargets: 8
        ),
        relationship: RelationshipStyle(
            color: RGBAColor(red: 0.5, green: 0, blue: 0.5), width: 2, pattern: .dash, sourceArrow: .dot, targetArrow: .triangle
        ),
        taperedMainLinks: true
    )
}

/// The same map as contractJSON(), typed out by hand as Swift values. The center's
/// structural links are in the order 4, 2, which is not their id order.
private func contractMap() -> MindMap {
    var center = Node(id: NodeID(value: 1), position: CGPoint(x: 0, y: 0))
    center.title = "Mindy"
    center.isCenter = true
    center.centerTitle = "Plan"
    center.ownTheme = ThemeID("ocean")
    center.ownLayout = .map(.unbalanced(rightCount: 1))
    center.style = NodeStyle(fill: RGBAColor(red: 0.2, green: 0.3, blue: 0.4), text: RGBAColor(red: 1, green: 1, blue: 1))
    var folded = Node(id: NodeID(value: 2), position: nil)
    folded.title = "Çiçek ğüşı İÖ"
    folded.isFolded = true
    folded.ownLayout = .logicRight
    var twoLines = Node(id: NodeID(value: 4), position: nil)
    twoLines.title = "two\nlines"
    twoLines.ownLayout = .logicLeft
    twoLines.color = RGBAColor(red: 0.1, green: 0.6, blue: 0.3)
    twoLines.style = NodeStyle(
        border: RGBAColor(red: 0.5, green: 0.25, blue: 0.125, alpha: 0.75), borderWidth: 2, shape: .capsule,
        fontFamily: "Avenir Next", fontSize: 15, fontWeight: 600, italic: true, alignment: .right, linkShape: .elbow,
        linkWidth: 2.5
    )
    var pinned = Node(id: NodeID(value: 6), position: CGPoint(x: 240.5, y: -80.25))
    pinned.ownLayout = .orgChart
    var free = Node(id: NodeID(value: 8), position: CGPoint(x: -300, y: 120))
    free.title = "Free / later"
    free.titleRuns = [
        TitleRun(text: "Free / "),
        TitleRun(text: "later", format: TextFormat(
            fontFamily: "Courier", fontSize: 20, fontWeight: 700, italic: true, color: RGBAColor(red: 0.8, green: 0.1, blue: 0.2),
            underline: true, strikethrough: true
        )),
    ]
    var shared = Node(id: NodeID(value: 9), position: CGPoint(x: 10, y: 400))
    shared.title = "Shared"
    shared.image = NodeImage(data: try! Data(contentsOf: contractImage()), size: CGSize(width: 24, height: 12.5))
    shared.markers = ["priority-2", "task-half", "flag-dark-blue"].map { Marker(id: $0)! }
    shared.note = "Ask Ayşe\nthen ship"
    shared.webAddress = "https://example.com/a/b?c=d"

    func link(_ id: Int, _ source: Int, _ target: Int, structural: Bool = true) -> Link {
        Link(id: LinkID(value: id), source: NodeID(value: source), target: NodeID(value: target), isStructural: structural)
    }
    var colored = link(10, 4, 9)
    colored.style = LinkStyle(color: RGBAColor(red: 0.9, green: 0.1, blue: 0.1))
    var curved = link(12, 6, 8, structural: false)
    curved.style = LinkStyle(color: RGBAColor(red: 0, green: 0.5, blue: 1, alpha: 0.5), width: 2, pattern: .dot, sourceArrow: .dot, targetArrow: ArrowShape.none)
    curved.sourceControlPoint = .offset(CGPoint(x: 30, y: -12.5))
    curved.targetControlPoint = .polar(amount: 0.5, angle: -0.25)
    var titled = link(13, 9, 1, structural: false)
    titled.text = "feeds\nback"

    var map = MindMap(
        nodes: [center, folded, twoLines, pinned, free, shared],
        links: [link(5, 1, 4), link(3, 1, 2), link(7, 2, 6), colored, link(11, 8, 9), curved, titled]
    )
    map.themes = [ThemeID("ocean"): oceanTheme()]
    map.defaultTheme = ThemeID("ocean")
    map.background = RGBAColor(red: 0.95, green: 0.96, blue: 0.9)
    map.mainNodesUsePalette = false
    return map
}

private func scratchFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "mindy-format-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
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
    try #require(process.terminationStatus == 0, "\(tool) \(arguments) exited with \(process.terminationStatus)")
    return data
}

/// Zipped by ZIPFoundation in the test, for files the reader should turn down.
private func zipped(_ entries: [String: String]) throws -> Data {
    let archive = try Archive(accessMode: .create)
    for (path, text) in entries {
        let data = Data(text.utf8)
        try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { position, size in
            data.subdata(in: Int(position)..<Int(position) + size)
        }
    }
    return try #require(archive.data)
}

private func sameMap(_ read: MindMap, _ written: MindMap, _ comment: Comment? = nil) {
    #expect(read.nodes == written.nodes, comment)
    #expect(read.links == written.links, comment)
    #expect(read.themes == written.themes, comment)
    #expect(read.defaultTheme == written.defaultTheme, comment)
    #expect(read.background == written.background, comment)
    #expect(read.mainNodesUsePalette == written.mainNodesUsePalette, comment)
}

@Suite("Mindy format contract")
struct MindyFormatContractTests {
    /// The file is zipped by macOS's zip tool, so the reader is checked against a zip it did not write.
    @Test func aMindyFileZippedByHandReadsAsTheHandWrittenMap() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try contractJSON().write(to: folder.appending(path: "map.json"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: folder.appending(path: "images"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: contractImage(), to: folder.appending(path: contractImageName))
        _ = try run("/usr/bin/zip", ["-q", "-X", "contract.mindy", "map.json", contractImageName], in: folder)
        let map = try MindMap(mindy: Data(contentsOf: folder.appending(path: "contract.mindy")))
        sameMap(map, contractMap())
        #expect(map.structuralTargets(of: NodeID(value: 1)) == [NodeID(value: 4), NodeID(value: 2)])
    }

    /// The file is unzipped by macOS's unzip tool, so other tools can open what Mindy writes.
    @Test func theHandWrittenMapIsWrittenAsTheHandWrittenJSONInAZipOfItsOwn() throws {
        let folder = try scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try contractMap().mindyData().write(to: folder.appending(path: "contract.mindy"))
        let entries = try run("/usr/bin/unzip", ["-Z1", "contract.mindy"], in: folder)
        #expect(String(decoding: entries, as: UTF8.self) == "map.json\n\(contractImageName)\n")
        let json = try run("/usr/bin/unzip", ["-p", "contract.mindy", "map.json"], in: folder)
        #expect(String(decoding: json, as: UTF8.self) == (try contractJSON()))
        let image = try run("/usr/bin/unzip", ["-p", "contract.mindy", contractImageName], in: folder)
        #expect(image == (try Data(contentsOf: contractImage())))
    }

    @Test func idsMadeAfterAReadAreNotUsedInTheMap() throws {
        var map = try MindMap(mindy: contractMap().mindyData())
        let used = Set(map.nodes.keys.map(\.value) + map.links.map(\.id.value))
        let node = map.addFreeNode(at: .zero)
        let link = try map.drawLink(from: node, to: NodeID(value: 1))
        #expect(!used.contains(node.value))
        #expect(!used.contains(link.value))
        #expect(node.value != link.value)
    }

    @Test func anEmptyMapIsWrittenAndReadBack() throws {
        let map = try MindMap(mindy: MindMap().mindyData())
        #expect(map.nodes.isEmpty)
        #expect(map.links.isEmpty)
    }

    @Test func aFileWithoutThemesIsInMindysOwnTheme() throws {
        let map = try MindMap(mindy: zipped(["map.json": #"{"version": 1, "nodes": [{"id": 1, \#(placed)}], "links": []}"#]))
        #expect(map.themes == [ThemeID("mindy"): .mindy])
        #expect(map.defaultTheme == ThemeID("mindy"))
        #expect(map.background == nil)
        #expect(map.mainNodesUsePalette == nil)
    }

    /// The map carries a copy only of the themes it uses.
    @Test func aThemeNoNodeUsesIsNotKept() throws {
        let themes = ["used", "unused"].map(themeJSON).joined(separator: ", ")
        let json = #"{"version": 1, "defaultTheme": "used", "themes": [\#(themes)], "nodes": [{"id": 1, \#(placed)}], "links": []}"#
        let map = try MindMap(mindy: zipped(["map.json": json]))
        #expect(Array(map.themes.keys) == [ThemeID("used")])
        #expect(map.themes[ThemeID("used")]?.center.shape == .rect)
    }
}

struct BrokenMap: Sendable, CustomTestStringConvertible {
    let nodes: String
    let links: String
    /// Fields before the nodes, each followed by a comma.
    var themes = ""
    let reason: String

    var json: String {
        #"{"version": 1, \#(themes)"nodes": [\#(nodes)], "links": [\#(links)]}"#
    }

    var testDescription: String { reason }
}

private let placed = #""title": "", "position": {"x": 0, "y": 0}"#

/// A theme whose levels are all alike.
private func themeJSON(_ id: String) -> String {
    let level = #"{"color": {"red": 0, "green": 0, "blue": 0, "alpha": 1}, "colorFlows": false, "fill": {"kind": "none"}, "text": {"kind": "contrasting"}, "border": {"kind": "none"}, "borderWidth": 0, "shape": "rect", "font": {"size": 12, "weight": 400, "italic": false}, "alignment": "left", "padding": {"width": 1, "height": 1}, "linkShape": "curve", "linkWidth": 1, "gapToTargets": 1, "gapBetweenTargets": 1}"#
    return #"{"id": "\#(id)", "name": "", "background": {"red": 1, "green": 1, "blue": 1, "alpha": 1}, "center": \#(level), "main": \#(level), "sub": \#(level), "free": \#(level), "relationship": {"color": {"red": 0, "green": 0, "blue": 0, "alpha": 1}, "width": 1, "pattern": "solid", "sourceArrow": "none", "targetArrow": "none"}, "taperedMainLinks": false}"#
}

@Suite("Mindy format rejections")
struct MindyFormatRejectionTests {
    @Test func aFileThatIsNotAZipIsTurnedDown() {
        #expect(throws: MindyReadError.notAZip) { try MindMap(mindy: Data("not a zip".utf8)) }
    }

    @Test func aZipWithoutMapJSONIsTurnedDown() throws {
        let data = try zipped(["content.json": "[]"])
        #expect(throws: MindyReadError.noMap) { try MindMap(mindy: data) }
    }

    /// The rest of the file is not in the shape version 1 reads, so the version must be read first.
    @Test func aNewerVersionIsTurnedDownBeforeTheRestIsRead() throws {
        let data = try zipped(["map.json": #"{"version": 2, "nodes": "a later shape"}"#])
        #expect(throws: MindyReadError.newerVersion(2)) { try MindMap(mindy: data) }
    }

    @Test func aMapWithoutAVersionIsTurnedDown() throws {
        let data = try zipped(["map.json": #"{"nodes": [], "links": []}"#])
        #expect(throws: MindyReadError.unreadableMap("the field \"version\" is missing.")) { try MindMap(mindy: data) }
    }

    @Test(arguments: [
        "not JSON",
        #"{"version": 1, "nodes": [{"id": 1, \#(placed), "ownLayout": "radial"}], "links": []}"#,
        #"{"version": 1, "nodes": [{"id": 1, "position": {"x": 0, "y": 0}}], "links": []}"#,
        #"{"version": 1, "nodes": [{"id": 1, \#(placed)}, {"id": 2, \#(placed)}], "links": [{"id": 3, "source": 1, "target": 2, "isStructural": false, "sourceControlPoint": {"amount": 1}}]}"#,
    ])
    func aMapJSONInAnotherShapeIsTurnedDown(json: String) throws {
        let data = try zipped(["map.json": json])
        let error = #expect(throws: MindyReadError.self) { try MindMap(mindy: data) }
        guard case .unreadableMap = error else {
            Issue.record("expected unreadableMap, got \(String(describing: error))")
            return
        }
    }

    @Test(arguments: [
        (#""ownLayout": "logicRight", "rightCount": 1"#, "node 1 has a rightCount but not the map layout."),
        (#""rightCount": 1"#, "node 1 has a rightCount but not the map layout."),
        (#""ownLayout": "map", "rightCount": -1"#, "node 1 has a negative rightCount."),
    ])
    func aRightCountOutsideAnUnbalancedMapIsTurnedDown(fields: String, reason: String) throws {
        let data = try zipped(["map.json": #"{"version": 1, "nodes": [{"id": 1, \#(placed), \#(fields)}], "links": []}"#])
        #expect(throws: MindyReadError.unreadableMap(reason)) { try MindMap(mindy: data) }
    }

    /// The node's title is empty.
    @Test(arguments: [
        (#""titleRuns": [{"text": "a"}, {"text": "b", "format": {"italic": true}}]"#, "the titleRuns of node 1 don't spell its title."),
        (#""image": {"file": "images/x", "width": 0, "height": 10}"#, "the image of node 1 has no area."),
        (#""image": {"file": "images/x", "width": 10, "height": -1}"#, "the image of node 1 has no area."),
        (#""markers": ["priority-1", "smiley-laugh"]"#, "node 1 has the marker smiley-laugh, which Mindy doesn't know."),
    ])
    func contentThatDoesNotFitItsNodeIsTurnedDown(fields: String, reason: String) throws {
        let data = try zipped(["map.json": #"{"version": 1, "nodes": [{"id": 1, \#(placed), \#(fields)}], "links": []}"#, "images/x": "x"])
        #expect(throws: MindyReadError.unreadableMap(reason)) { try MindMap(mindy: data) }
    }

    @Test func anImageMissingFromTheFileIsTurnedDown() throws {
        let image = #""image": {"file": "images/gone", "width": 10, "height": 10}"#
        let data = try zipped(["map.json": #"{"version": 1, "nodes": [{"id": 1, \#(placed), \#(image)}], "links": []}"#])
        #expect(throws: MindyReadError.brokenMap("the image images/gone isn't in the file.")) { try MindMap(mindy: data) }
    }

    /// Two nodes show the same picture. Its name is the SHA-256 `shasum -a 256` gave for "picture".
    @Test func anImageTwoNodesShowIsWrittenOnce() throws {
        var map = MindMap()
        let picture = NodeImage(data: Data("picture".utf8), size: CGSize(width: 10, height: 10))
        for x in [0.0, 100] {
            map.setImage(picture, of: map.addFreeNode(at: CGPoint(x: x, y: 0)))
        }
        let archive = try Archive(data: map.mindyData(), accessMode: .read)
        #expect(Array(archive).map(\.path).sorted() == [
            "images/2cea274d0bedc39ec4ab6ba9e59ec889e3ed6fb56a1cf088a64d9b383378dc97", "map.json",
        ])
    }

    @Test func aMapWithARightCountIsUnbalancedAndOneWithoutIsBalanced() throws {
        let unbalanced = try MindMap(mindy: zipped(["map.json": #"{"version": 1, "nodes": [{"id": 1, \#(placed), "ownLayout": "map", "rightCount": 0}], "links": []}"#]))
        #expect(unbalanced.nodes[NodeID(value: 1)]?.ownLayout == .map(.unbalanced(rightCount: 0)))
        let balanced = try MindMap(mindy: zipped(["map.json": #"{"version": 1, "nodes": [{"id": 1, \#(placed), "ownLayout": "map"}], "links": []}"#]))
        #expect(balanced.nodes[NodeID(value: 1)]?.ownLayout == .map(.balanced))
    }

    @Test(arguments: [
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 1, \(placed)}", links: "",
                  reason: "two nodes have the id 1."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \(placed)}",
                  links: #"{"id": 3, "source": 1, "target": 2, "isStructural": false}, {"id": 3, "source": 2, "target": 1, "isStructural": false}"#,
                  reason: "two links have the id 3."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}", links: #"{"id": 3, "source": 1, "target": 7, "isStructural": false}"#,
                  reason: "link 3 has an end that isn't in the map."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}", links: #"{"id": 3, "source": 1, "target": 1, "isStructural": false}"#,
                  reason: "link 3 goes from a node to itself."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \(placed)}",
                  links: #"{"id": 3, "source": 1, "target": 2, "isStructural": true}, {"id": 4, "source": 1, "target": 2, "isStructural": true}"#,
                  reason: "two structural links go from node 1 to node 2."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \(placed)}",
                  links: #"{"id": 3, "source": 1, "target": 2, "isStructural": true, "text": "uses"}"#,
                  reason: "structural link 3 has text."),
        BrokenMap(nodes: "{\"id\": 1, \(placed), \"isCenter\": true}, {\"id\": 2, \(placed)}",
                  links: #"{"id": 3, "source": 2, "target": 1, "isStructural": true}"#,
                  reason: "center node 1 receives a structural link."),
        BrokenMap(nodes: #"{"id": 1, "title": ""}"#, links: "",
                  reason: "node 1 receives no structural link but has no position."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \(placed)}, {\"id\": 3, \"title\": \"\"}",
                  links: #"{"id": 4, "source": 1, "target": 3, "isStructural": true}, {"id": 5, "source": 2, "target": 3, "isStructural": true}"#,
                  reason: "node 3 receives several structural links but has no position."),
        BrokenMap(nodes: "{\"id\": 1, \(placed), \"centerTitle\": \"Plan\"}", links: "",
                  reason: "node 1 isn't a center but has a center title."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \"title\": \"\", \"ownTheme\": \"ocean\"}",
                  links: #"{"id": 3, "source": 1, "target": 2, "isStructural": true}"#,
                  reason: "node 2 receives a structural link but has its own theme."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \"title\": \"\"}, {\"id\": 3, \"title\": \"\"}",
                  links: #"{"id": 4, "source": 2, "target": 3, "isStructural": true}, {"id": 5, "source": 3, "target": 2, "isStructural": true}"#,
                  reason: "the structural links form a cycle."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}, {\"id\": 2, \(placed)}, {\"id\": 3, \"title\": \"\"}",
                  links: #"{"id": 4, "source": 1, "target": 2, "isStructural": true}, {"id": 5, "source": 2, "target": 3, "isStructural": true}, {"id": 6, "source": 3, "target": 2, "isStructural": true}"#,
                  reason: "the structural links form a cycle."),
        BrokenMap(nodes: "{\"id\": 1, \(placed), \"isCenter\": true, \"ownTheme\": \"ocean\"}", links: "",
                  reason: "node 1 uses theme ocean, which isn't in the map."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}", links: "", themes: #""defaultTheme": "ocean", "#,
                  reason: "the map's theme ocean isn't in the map."),
        BrokenMap(nodes: "{\"id\": 1, \(placed)}", links: "", themes: #""themes": [\#(themeJSON("mindy")), \#(themeJSON("mindy"))], "#,
                  reason: "two themes have the id mindy."),
    ])
    func aMapThatBreaksARuleIsTurnedDownWithTheRuleItBreaks(_ broken: BrokenMap) throws {
        let data = try zipped(["map.json": broken.json])
        #expect(throws: MindyReadError.brokenMap(broken.reason)) { try MindMap(mindy: data) }
    }
}

/// What the round trip saw, so a run that never wrote a field proves nothing about it.
private struct Seen {
    var counts: [String: Int] = [:]

    mutating func note(_ map: MindMap) {
        if map.background != nil { counts["background", default: 0] += 1 }
        if let setting = map.mainNodesUsePalette { counts["mainNodesUsePalette \(setting)", default: 0] += 1 }
        if map.themes.count > 1 { counts["ownThemeCopy", default: 0] += 1 }
        var sources: [NodeID: Int] = [:]
        for link in map.links where link.isStructural {
            sources[link.target, default: 0] += 1
        }
        for node in map.nodes.values {
            let flags: [(String, Bool)] = [
                ("center", node.isCenter), ("centerTitle", node.centerTitle != nil), ("ownTheme", node.ownTheme != nil),
                ("folded", node.isFolded), ("fill", node.style.fill != nil), ("text", node.style.text != nil),
                ("color", node.color != nil), ("shape", node.style.shape != nil), ("font", node.style.fontFamily != nil),
                ("border", node.style.border != nil), ("emptyTitle", node.title.isEmpty),
                ("nonASCIITitle", node.title.unicodeScalars.contains { !$0.isASCII }),
                ("pinned", sources[node.id, default: 0] > 0 && node.position != nil),
                ("shared", sources[node.id, default: 0] > 1),
                ("fractionalPosition", node.position.map { $0.x.rounded() != $0.x } ?? false),
                ("titleRuns", !node.titleRuns.isEmpty), ("image", node.image != nil), ("webAddress", node.webAddress != nil),
                ("note", node.note != nil), ("markers", !node.markers.isEmpty),
            ]
            for (name, isSet) in flags where isSet { counts[name, default: 0] += 1 }
            switch node.ownLayout {
            case .map(.balanced)?: counts["balancedMap", default: 0] += 1
            case .map(.unbalanced)?: counts["unbalancedMap", default: 0] += 1
            case let layout?: counts["\(layout)", default: 0] += 1
            case nil: break
            }
        }
        for link in map.links {
            if !link.isStructural { counts["relationship", default: 0] += 1 }
            if link.style.color != nil { counts["linkColor", default: 0] += 1 }
            if link.style.pattern != nil { counts["linkPattern", default: 0] += 1 }
            for point in [link.sourceControlPoint, link.targetControlPoint].compactMap(\.self) {
                if case .offset = point { counts["offset", default: 0] += 1 } else { counts["polar", default: 0] += 1 }
            }
        }
    }
}

private func color(_ rng: inout SplitMix64) -> RGBAColor {
    RGBAColor(red: Double(rng.below(1000)) / 999, green: Double(rng.below(1000)) / 999, blue: Double(rng.below(1000)) / 999, alpha: Double(rng.below(1000)) / 999)
}

private func controlPoint(_ rng: inout SplitMix64) -> ControlPoint? {
    switch rng.below(3) {
    case 0: nil
    case 1: .offset(CGPoint(x: Double(rng.below(2000)) / 7 - 100, y: Double(rng.below(2000)) / 3 - 300))
    default: .polar(amount: Double(rng.below(100)) / 37, angle: Double(rng.below(628)) / 100 - 3.14)
    }
}

/// Sets the fields the editing commands of this version can't set yet.
private func decorate(_ map: inout MindMap, _ rng: inout SplitMix64) {
    let titles = ["", "Çiçek ğüşı", "two\nlines", "quote \" and slash /", "🌳 tree", "plain"]
    for id in map.nodes.keys.sorted(by: { $0.value < $1.value }) {
        map.nodes[id]!.title = rng.pick(titles)!
        if rng.below(2) == 0 {
            map.nodes[id]!.style = NodeStyle(fill: color(&rng), text: rng.below(2) == 0 ? color(&rng) : nil, border: color(&rng))
        }
        if rng.below(3) == 0 {
            map.nodes[id]!.color = color(&rng)
        }
        if rng.below(3) == 0 {
            map.nodes[id]!.style.borderWidth = Double(rng.below(40)) / 8
            map.nodes[id]!.style.shape = rng.pick(NodeShape.allCases)
            map.nodes[id]!.style.fontFamily = rng.pick(["Avenir Next", "Ğ font"])
            map.nodes[id]!.style.fontSize = Double(8 + rng.below(30))
            map.nodes[id]!.style.fontWeight = 100 * (1 + rng.below(9))
            map.nodes[id]!.style.italic = rng.below(2) == 0
            map.nodes[id]!.style.alignment = rng.pick(TextAlignment.allCases)
            map.nodes[id]!.style.linkShape = rng.pick(LinkShape.allCases)
            map.nodes[id]!.style.linkWidth = Double(rng.below(40)) / 8
        }
        map.nodes[id]!.ownLayout = rng.pick([nil, Layout.map(.balanced), .map(.unbalanced(rightCount: Int(rng.below(4)))), .logicRight, .logicLeft, .orgChart])!
        if rng.below(4) == 0 {
            map.setTitle([
                TitleRun(text: "bold "), TitleRun(text: "Çiçek", format: TextFormat(fontWeight: 700, color: color(&rng))),
                TitleRun(text: " /\n🌳", format: TextFormat(fontSize: Double(8 + rng.below(30)), underline: true)),
            ], of: id)
        }
        if rng.below(4) == 0 {
            let images = [Data([0x89, 0x50, 0x4E, 0x47]), Data("not really a picture, ğ".utf8)]
            map.setImage(NodeImage(data: rng.pick(images)!, size: CGSize(width: 1 + Double(rng.below(300)) / 3, height: 40)), of: id)
        }
        if rng.below(4) == 0 {
            map.setWebAddress(rng.pick(["https://example.com/ğ?a=1&b=\"2\"", "mailto:someone@example.com"]), of: id)
        }
        if rng.below(4) == 0 {
            map.setNote(rng.pick(["one line", "two\nlines ğüş", "quote \" and slash /"]), of: id)
        }
        for _ in 0..<rng.below(3) {
            map.toggleMarker(rng.pick(Marker.all)!, of: id)
        }
        if let position = map.nodes[id]!.position {
            map.nodes[id]!.position = CGPoint(x: position.x + 0.1, y: position.y - 1.0 / 3)
        }
    }
    if rng.below(2) == 0 {
        map.background = color(&rng)
    }
    map.mainNodesUsePalette = [nil, true, false][rng.below(3)]
    for index in map.links.indices {
        if rng.below(2) == 0 { map.links[index].style = LinkStyle(color: color(&rng)) }
        if rng.below(3) == 0 {
            map.links[index].style.width = Double(rng.below(40)) / 8
            map.links[index].style.pattern = rng.pick(LinePattern.allCases)
            map.links[index].style.sourceArrow = rng.pick(ArrowShape.allCases)
            map.links[index].style.targetArrow = rng.pick(ArrowShape.allCases)
        }
        guard !map.links[index].isStructural else { continue }
        map.links[index].sourceControlPoint = controlPoint(&rng)
        map.links[index].targetControlPoint = controlPoint(&rng)
    }
}

@Suite("Mindy format round trip")
struct MindyFormatRoundTripTests {
    @Test func everyMapTheEditingCommandsMakeIsReadBackAsItWasWritten() throws {
        var events = Events()
        var seen = Seen()
        for seed in UInt64(1)...100 {
            var rng = SplitMix64(seed: seed)
            var map = MindMap()
            for _ in 0..<150 {
                try? randomEdit(&map, &rng, &events)
            }
            decorate(&map, &rng)
            try #require(brokenInvariants(map) == [], "seed \(seed)")
            seen.note(map)
            sameMap(try MindMap(mindy: map.mindyData()), map, "seed \(seed)")
        }
        #expect(Set(seen.counts.keys) == [
            "center", "centerTitle", "ownTheme", "folded", "fill", "text", "border", "emptyTitle", "nonASCIITitle",
            "pinned", "shared", "fractionalPosition", "balancedMap", "unbalancedMap", "logicRight", "logicLeft", "orgChart",
            "relationship", "linkColor", "offset", "polar", "color", "shape", "font", "linkPattern", "background",
            "ownThemeCopy", "titleRuns", "image", "webAddress", "note", "markers",
            "mainNodesUsePalette true", "mainNodesUsePalette false",
        ])
    }

    @Test func everyFixtureIsReadBackAsItWasWritten() throws {
        let folder = try fixtures()
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".xmind") }
        #expect(!files.isEmpty)
        for name in files.sorted() {
            let map = try MindMap(xmind: Data(contentsOf: folder.appending(path: name)))
            sameMap(try MindMap(mindy: map.mindyData()), map, "\(name)")
        }
    }
}

@Suite("Mindy format over the XMind archive")
struct MindyArchiveRoundTripTests {
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func everyFileInTheArchiveIsReadBackAsItWasWritten() throws {
        let archive = URL(filePath: try #require(archivePath), directoryHint: .isDirectory)
        let paths = try xmindFiles(in: archive)
        #expect(!paths.isEmpty)
        for path in paths.sorted() {
            let map = try MindMap(xmind: Data(contentsOf: archive.appending(path: path)))
            sameMap(try MindMap(mindy: map.mindyData()), map, "\(path)")
        }
    }
}

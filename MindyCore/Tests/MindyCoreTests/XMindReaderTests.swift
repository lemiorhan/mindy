import Foundation
import Testing
import ZIPFoundation
@testable import MindyCore

private func xmind(_ entries: [(path: String, text: String)]) throws -> Data {
    let archive = try Archive(accessMode: .create)
    for entry in entries {
        let data = Data(entry.text.utf8)
        try archive.addEntry(
            with: entry.path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate
        ) { position, size in
            data.subdata(in: Int(position)..<Int(position) + size)
        }
    }
    return try #require(archive.data)
}

private func xmind(content: String) throws -> Data {
    try xmind([(path: "content.json", text: content)])
}

private func node(_ title: String, in map: MindMap) throws -> NodeID {
    let matches = map.nodes.values.filter { $0.title == title }
    try #require(matches.count == 1, "\(matches.count) nodes are titled \"\(title)\"")
    return matches[0].id
}

private func titles(_ ids: [NodeID], in map: MindMap) -> [String] {
    ids.map { map.nodes[$0]!.title }
}

/// Payments gives structural links to Risk, Ledger and an untitled topic, in that order.
/// Risk -> Fraud -> Chargeback. Notes is detached, with Idea under it. A relationship runs
/// from Fraud to Ledger. The second sheet keeps XMind's default sheet name.
private let twoSheets = """
    [
      {
        "id": "s1", "title": "Plan",
        "rootTopic": {
          "id": "pay", "title": "Payments", "structureClass": "org.xmind.ui.logic.right",
          "children": {
            "attached": [
              {"id": "risk", "title": "Risk", "structureClass": "org.xmind.ui.logic.left",
               "children": {"attached": [
                 {"id": "fraud", "title": "Fraud", "children": {"attached": [{"id": "cb", "title": "Chargeback"}]}}
               ]}},
              {"id": "ledger", "title": "Ledger"},
              {"id": "untitled"}
            ],
            "detached": [
              {"id": "notes", "title": "Notes", "position": {"x": -40.5, "y": 260},
               "children": {"attached": [{"id": "idea", "title": "Idea"}]}}
            ]
          }
        },
        "relationships": [{"id": "r1", "end1Id": "fraud", "end2Id": "ledger"}]
      },
      {
        "id": "s2", "title": "Sheet 2",
        "rootTopic": {"id": "bill", "title": "Billing", "children": {"attached": [{"id": "ops", "title": "Operations"}]}}
      }
    ]
    """

/// What tools/xmind_count.py counts in a file. An image or a marker the reader leaves
/// out counts when the import report names it, so nothing goes missing without a trace.
/// A skipped relationship does not count. The archive has none of the relationships the
/// reader skips by design: none ends on a summary, a callout or something missing from
/// the file, and none goes from a node to itself. So a relationship the reader skips there
/// is a reader defect. A file that has one fails here by design, and its relationships
/// need counting apart.
struct Counts: Decodable, Equatable, CustomStringConvertible {
    let nodes: Int
    let relationships: Int
    let relationshipTexts: Int
    let freeNodes: Int
    let folded: Int
    let hidden: Int
    let images: Int
    let webAddresses: Int
    let notes: Int
    let markers: Int

    init(_ result: XMindImport) {
        let map = result.map
        let nodes = map.nodes.values
        self.nodes = nodes.count
        relationships = map.links.count { !$0.isStructural }
        relationshipTexts = map.links.count { !$0.isStructural && $0.text != nil }
        freeNodes = map.nodes.keys.count { map.isFree($0) }
        folded = nodes.count(where: \.isFolded)
        hidden = map.hiddenNodes().count
        let reportedImages = ["Images from the web", "Images missing from the file", "Images that can't be read"]
        images = nodes.count { $0.image != nil } + reportedImages.reduce(0) { $0 + result.skipped[$1, default: 0] }
        webAddresses = nodes.count { $0.webAddress != nil }
        notes = nodes.count { $0.note != nil }
        markers = nodes.reduce(0) { $0 + $1.markers.count }
            + result.skipped.filter { $0.key.hasPrefix("Marker ") && $0.key != "Marker legend" }.values.reduce(0, +)
    }

    var description: String {
        "\(nodes) nodes, \(relationships) relationships, \(relationshipTexts) with text, \(freeNodes) free, \(folded) folded, \(hidden) hidden, "
            + "\(images) images, \(webAddresses) web addresses, \(notes) notes, \(markers) markers"
    }
}

@Suite("XMind reader")
struct XMindReaderTests {
    @Test func eachSheetBecomesACenterNodeWhoseCenterTitleIsTheSheetName() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        let centers = map.nodes.values.filter(\.isCenter)
        #expect(Set(centers.map(\.title)) == ["Payments", "Billing"])
        #expect(map.nodes[try node("Payments", in: map)]!.centerTitle == "Plan")
        #expect(map.nodes[try node("Billing", in: map)]!.centerTitle == "Sheet 2")
        #expect(map.structuralSources(of: try node("Payments", in: map)).isEmpty)
    }

    @Test func attachedTopicsReceiveStructuralLinksInTheirXMindOrder() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        #expect(titles(map.structuralTargets(of: try node("Payments", in: map)), in: map) == ["Risk", "Ledger", ""])
        #expect(titles(map.structuralTargets(of: try node("Risk", in: map)), in: map) == ["Fraud"])
        #expect(titles(map.structuralTargets(of: try node("Fraud", in: map)), in: map) == ["Chargeback"])
        #expect(titles(map.structuralTargets(of: try node("Billing", in: map)), in: map) == ["Operations"])
        #expect(map.links.count { $0.isStructural } == 7)
    }

    @Test func aDetachedTopicBecomesAFreeNodeThatKeepsItsOwnChildren() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        let notes = try node("Notes", in: map)
        #expect(map.isFree(notes))
        #expect(!map.nodes[notes]!.isCenter)
        #expect(titles(map.structuralTargets(of: notes), in: map) == ["Idea"])
        #expect(map.nodes.keys.filter { map.isFree($0) } == [notes])
    }

    @Test func aRelationshipBecomesARelationshipLinkFromItsFirstEndToItsSecond() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        let relationships = map.links.filter { !$0.isStructural }
        try #require(relationships.count == 1)
        #expect(relationships[0].source == (try node("Fraud", in: map)))
        #expect(relationships[0].target == (try node("Ledger", in: map)))
    }

    @Test func aTopicWithoutATitleGetsAnEmptyTitle() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        let untitled = try node("", in: map)
        #expect(map.structuralSources(of: untitled) == [try node("Payments", in: map)])
    }

    @Test func anImportedMapKeepsTheRulesThatEditingKeeps() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        #expect(brokenInvariants(map) == [])
    }

    @Test func everyTopicBecomesOneNode() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        #expect(map.nodes.count == 10)
    }

    @Test func aTopicsStructureClassBecomesItsLayout() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        #expect(map.nodes[try node("Payments", in: map)]!.ownLayout == .logicRight)
        #expect(map.nodes[try node("Risk", in: map)]!.ownLayout == .logicLeft)
        #expect(map.nodes[try node("Billing", in: map)]!.ownLayout == nil)
        #expect(map.nodes[try node("Fraud", in: map)]!.ownLayout == nil)
    }

    @Test(arguments: [
        ("org.xmind.ui.map", Layout.map(.balanced)),
        ("org.xmind.ui.map.clockwise", .map(.balanced)),
        ("org.xmind.ui.map.anticlockwise", .map(.balanced)),
        ("org.xmind.ui.map.unbalanced", .map(.balanced)),
        ("org.xmind.ui.map.unbalanced.symmetric", .map(.balanced)),
        ("org.xmind.ui.map.floating", .map(.balanced)),
        ("org.xmind.ui.map.floating.clockwise", .map(.balanced)),
        ("org.xmind.ui.logic.right", .logicRight),
        ("org.xmind.ui.logic.left", .logicLeft),
        ("org.xmind.ui.org-chart.down", .orgChart),
        ("org.xmind.ui.tree.right", .logicRight),
        ("org.xmind.ui.tree.right.btt", .logicRight),
        ("org.xmind.ui.tree.branch-aligned.right", .logicRight),
        ("org.xmind.ui.tree.branch-aligned.right.btt", .logicRight),
        ("org.xmind.ui.spreadsheet", .logicRight),
        ("org.xmind.ui.spreadsheet.column", .logicRight),
        ("org.xmind.ui.treetable", .logicRight),
        ("org.xmind.ui.treetable.toptitle", .logicRight),
    ])
    func eachKnownStructureClassBecomesItsLayout(structureClass: String, layout: Layout) throws {
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "Root", "structureClass": "\(structureClass)"}}]
            """
        let map = try MindMap(xmind: xmind(content: content))
        #expect(map.nodes[try node("Root", in: map)]!.ownLayout == layout)
    }

    /// The extensions are in the shape the archive's files have them in. XMind keeps a
    /// right-number when the map is made balanced again, and other providers give their
    /// content as an object or a list.
    @Test(arguments: [
        ("org.xmind.ui.map.unbalanced", #"[{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "3"}]}]"#,
         Layout.map(.unbalanced(rightCount: 3))),
        ("org.xmind.ui.map.unbalanced.symmetric", #"[{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "0"}]}]"#,
         .map(.unbalanced(rightCount: 0))),
        ("org.xmind.ui.map.unbalanced", #"[{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "-1"}]}]"#,
         .map(.balanced)),
        ("org.xmind.ui.map.unbalanced", #"[{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "many"}]}]"#,
         .map(.balanced)),
        ("org.xmind.ui.map.clockwise", #"[{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "3"}]}]"#,
         .map(.balanced)),
        ("org.xmind.ui.map.unbalanced", #"[{"provider": "org.xmind.ui.other", "content": {"a": 1}}, {"provider": "org.xmind.ui.list", "content": [1, 2]}, "text", {"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "2"}]}]"#,
         .map(.unbalanced(rightCount: 2))),
        ("org.xmind.ui.map.unbalanced", #"{"provider": "org.xmind.ui.map.unbalanced"}"#,
         .map(.balanced)),
    ])
    func anUnbalancedMapTakesItsRightNumberAndOtherExtensionsAreSkipped(structureClass: String, extensions: String, layout: Layout) throws {
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "Root", "structureClass": "\(structureClass)", "extensions": \(extensions)}}]
            """
        let map = try MindMap(xmind: xmind(content: content))
        #expect(map.nodes[try node("Root", in: map)]!.ownLayout == layout)
    }

    @Test func aStructureClassMindyDoesNotKnowLeavesTheLayoutUnset() throws {
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "Root", "structureClass": "org.xmind.ui.made-up"}}]
            """
        let map = try MindMap(xmind: xmind(content: content))
        #expect(map.nodes[try node("Root", in: map)]!.ownLayout == nil)
    }

    @Test func contentJSONIsReadWhenTheFileAlsoHasContentXML() throws {
        let data = try xmind([
            (path: "content.xml", text: "<xmap-content/>"),
            (path: "content.json", text: twoSheets),
        ])
        let map = try MindMap(xmind: data)
        #expect(map.nodes.count == 10)
    }

    @Test func aFileThatIsNotAZipIsRejectedWithItsReason() {
        #expect(throws: XMindReadError.notAZip) { try MindMap(xmind: Data("plain text".utf8)) }
        #expect(XMindReadError.notAZip.message.contains("zip"))
    }

    @Test func aZipWithoutContentIsRejectedWithItsReason() throws {
        let data = try xmind([(path: "metadata.json", text: "{}")])
        #expect(throws: XMindReadError.noContent) { try MindMap(xmind: data) }
        #expect(XMindReadError.noContent.message.contains("content.json"))
    }

    @Test func contentThatIsNotJSONIsRejectedWithItsReason() throws {
        let error = #expect(throws: XMindReadError.self) { try MindMap(xmind: xmind(content: "[{")) }
        guard case .unreadableContent? = error else {
            Issue.record("Expected unreadableContent, got \(String(describing: error))")
            return
        }
    }

    @Test func aSheetWithoutARootTopicIsRejectedNamingTheMissingField() throws {
        let error = #expect(throws: XMindReadError.self) {
            try MindMap(xmind: xmind(content: #"[{"id": "s", "title": "S"}]"#))
        }
        guard case .unreadableContent(let reason)? = error else {
            Issue.record("Expected unreadableContent, got \(String(describing: error))")
            return
        }
        #expect(reason.contains("rootTopic"))
        #expect(error!.message.contains("rootTopic"))
    }

    /// Every detached topic in the archive has a position: a missing one means a file Mindy does not understand.
    @Test func aDetachedTopicWithoutAPositionIsRejectedNamingTheMissingField() throws {
        let content = #"[{"id": "s", "rootTopic": {"id": "r", "children": {"detached": [{"id": "d", "title": "D"}]}}}]"#
        let error = #expect(throws: XMindReadError.self) {
            try MindMap(xmind: xmind(content: content))
        }
        guard case .unreadableContent(let reason)? = error else {
            Issue.record("Expected unreadableContent, got \(String(describing: error))")
            return
        }
        #expect(reason.contains("position"))
    }

    /// One ends on a summary, which Mindy makes no node of, and one on a topic the file does not have.
    @Test func aRelationshipToATopicThatIsNotImportedIsSkippedAndReported() throws {
        let content = """
            [{"id": "s", "title": "S",
              "rootTopic": {"id": "r", "title": "Root", "children": {
                "attached": [{"id": "a", "title": "A"}],
                "summary": [{"id": "sum", "title": "Summary"}]}},
              "relationships": [
                {"id": "x", "end1Id": "a", "end2Id": "sum"},
                {"id": "y", "end1Id": "r", "end2Id": "gone"},
                {"id": "z", "end1Id": "r", "end2Id": "a"}]}]
            """
        let result = try XMindImport(data: xmind(content: content))

        #expect(result.map.links.count { !$0.isStructural } == 1)
        #expect(result.skipped["Relationships to nodes that aren't imported"] == 2)
    }

    @Test func aRelationshipFromATopicToItselfIsSkippedAndReported() throws {
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "Root"},
              "relationships": [{"id": "x", "end1Id": "r", "end2Id": "r"}]}]
            """
        let result = try XMindImport(data: xmind(content: content))

        #expect(result.map.links.isEmpty)
        #expect(result.skipped["Relationships from a node to itself"] == 1)
    }

    /// The four relationships run from the root to A, B, C and D. Their control points
    /// are the shapes found in the archive: the two forms mixed in one relationship, both
    /// forms in one point, an empty set, and no set at all.
    @Test func eachEndOfARelationshipKeepsItsControlPointInTheFormXMindWroteIt() throws {
        let content = """
            [{"id": "s", "title": "S",
              "rootTopic": {"id": "r", "title": "Root", "children": {"attached": [
                {"id": "a", "title": "A"}, {"id": "b", "title": "B"}, {"id": "c", "title": "C"}, {"id": "d", "title": "D"}]}},
              "relationships": [
                {"id": "1", "end1Id": "r", "end2Id": "a",
                 "controlPoints": {"0": {"x": 77.5, "y": -0.25}, "1": {"amount": 0.4, "angle": -0.5}}},
                {"id": "2", "end1Id": "r", "end2Id": "b",
                 "controlPoints": {"0": {"amount": 0.3, "angle": 0.2, "x": 12, "y": 34}, "1": {"x": -8, "y": 9}}},
                {"id": "3", "end1Id": "r", "end2Id": "c", "controlPoints": {}},
                {"id": "4", "end1Id": "r", "end2Id": "d"}]}]
            """
        let map = try MindMap(xmind: xmind(content: content))
        let to = { (title: String) in try #require(map.links.first { !$0.isStructural && map.nodes[$0.target]!.title == title }) }

        #expect(try to("A").sourceControlPoint == .offset(CGPoint(x: 77.5, y: -0.25)))
        #expect(try to("A").targetControlPoint == .polar(amount: 0.4, angle: -0.5))
        #expect(try to("B").sourceControlPoint == .offset(CGPoint(x: 12, y: 34)))
        #expect(try to("B").targetControlPoint == .offset(CGPoint(x: -8, y: 9)))
        for title in ["C", "D"] {
            #expect(try to(title).sourceControlPoint == nil)
            #expect(try to(title).targetControlPoint == nil)
        }
    }

    @Test func aControlPointInNeitherFormIsRejectedWithItsReason() throws {
        let content = """
            [{"id": "s", "title": "S",
              "rootTopic": {"id": "r", "title": "Root", "children": {"attached": [{"id": "a", "title": "A"}]}},
              "relationships": [{"id": "1", "end1Id": "r", "end2Id": "a", "controlPoints": {"1": {"x": 3}}}]}]
            """
        let error = #expect(throws: XMindReadError.self) {
            try MindMap(xmind: xmind(content: content))
        }
        guard case .unreadableContent(let reason)? = error else {
            Issue.record("Expected unreadableContent, got \(String(describing: error))")
            return
        }
        #expect(reason.contains("control point"))
    }
}

/// Every title starts with "s<sheet index> t<topic number>", so a test can tell which
/// sheet a node came from. Returns the XMind position of each detached topic by title.
private func randomSheets(_ count: Int, _ rng: inout SplitMix64) throws -> (content: String, positions: [String: CGPoint]) {
    var topics = 0
    var positions: [String: CGPoint] = [:]
    func topic(sheet: Int, depth: Int, _ rng: inout SplitMix64) -> [String: Any] {
        topics += 1
        let words = (0..<rng.below(14)).map { _ in String(repeating: "w", count: 1 + rng.below(9)) }
        var made: [String: Any] = ["id": "t\(topics)", "title": (["s\(sheet)", "t\(topics)"] + words).joined(separator: " ")]
        let children = depth < 3 ? rng.below(5) : 0
        if children > 0 {
            made["children"] = ["attached": (0..<children).map { _ in topic(sheet: sheet, depth: depth + 1, &rng) }]
            if rng.below(4) == 0 {
                made["branch"] = "folded"
            }
        }
        return made
    }
    var sheets: [[String: Any]] = []
    for sheet in 0..<count {
        var root = topic(sheet: sheet, depth: 0, &rng)
        if let structureClass = rng.pick(["org.xmind.ui.map.clockwise", "org.xmind.ui.logic.right", nil]) ?? nil {
            root["structureClass"] = structureClass
        }
        let detached = (0..<rng.below(3)).map { _ in
            var free = topic(sheet: sheet, depth: 2, &rng)
            let position = CGPoint(x: Double(rng.below(1600)) - 800, y: Double(rng.below(1600)) - 800)
            free["position"] = ["x": position.x, "y": position.y]
            positions[free["title"] as! String] = position
            return free
        }
        if !detached.isEmpty {
            var children = root["children"] as? [String: Any] ?? [:]
            children["detached"] = detached
            root["children"] = children
        }
        let title = (["Sheet \(sheet)"] + (0..<rng.below(30)).map { _ in "wwwww" }).joined(separator: " ")
        sheets.append(["id": "sheet\(sheet)", "title": title, "rootTopic": root])
    }
    let content = try JSONSerialization.data(withJSONObject: sheets)
    return (String(decoding: content, as: UTF8.self), positions)
}

private func sheetIndex(of node: Node) -> Int {
    Int(node.title.prefix { $0 != " " }.dropFirst())!
}

@Suite("XMind import arrangement")
struct XMindArrangementTests {
    @Test func aFreeNodeKeepsItsXMindPositionRelativeToItsCenter() throws {
        let map = try MindMap(xmind: xmind(content: twoSheets))
        let center = try #require(map.nodes[try node("Payments", in: map)]?.position)
        let free = try #require(map.nodes[try node("Notes", in: map)]?.position)
        #expect(free.x - center.x == -40.5)
        #expect(free.y - center.y == 260)
    }

    /// Sheet i sits right of sheet i - 1 in its row, and every row sits below the row
    /// before it, at least 120 apart. A sheet is everything the canvas draws for it:
    /// boxes, its free nodes, its center title and its fold badges.
    @Test func importedSheetsStandInARowByRowGridAboutAsWideAsItIsTallWithoutOverlapping() throws {
        let gap: CGFloat = 120
        var runsWithSeveralRows = 0
        var runsWithSeveralSheetsInARow = 0
        var freeNodesChecked = 0
        var titlesReachingPastTheirSheetsBoxes = 0
        var badgesReachingPastTheirSheetsBoxes = 0
        for seed in UInt64(1)...30 {
            var rng = SplitMix64(seed: seed)
            let count = 1 + rng.below(10)
            let (content, positions) = try randomSheets(count, &rng)
            let map = try MindMap(xmind: xmind(content: content))
            #expect(brokenInvariants(map) == [], "seed \(seed)")
            var measurer = NodeMeasurer()
            let canvas = Canvas(map: map, measurer: &measurer)
            var boxes = Array(repeating: CGRect.null, count: count)
            var centers: [Int: CGPoint] = [:]
            for (id, box) in canvas.boxes {
                let node = map.nodes[id]!
                boxes[sheetIndex(of: node)] = boxes[sheetIndex(of: node)].union(box)
                if node.isCenter {
                    centers[sheetIndex(of: node)] = node.position
                }
            }
            var sheets = boxes
            for (id, title) in canvas.centerTitles {
                let sheet = sheetIndex(of: map.nodes[id]!)
                if !boxes[sheet].contains(title) { titlesReachingPastTheirSheetsBoxes += 1 }
                sheets[sheet] = sheets[sheet].union(title)
            }
            for (id, badge) in canvas.foldBadges {
                let sheet = sheetIndex(of: map.nodes[id]!)
                if !boxes[sheet].contains(badge.frame) { badgesReachingPastTheirSheetsBoxes += 1 }
                sheets[sheet] = sheets[sheet].union(badge.frame)
            }
            var columns = 1
            while columns * columns < count {
                columns += 1
            }
            let rows = stride(from: 0, to: count, by: columns).map { Array(sheets[$0..<min($0 + columns, count)]) }
            for row in rows {
                for (left, right) in zip(row, row.dropFirst()) {
                    #expect(right.minX - left.maxX >= gap - 1e-6, "seed \(seed): a sheet is not right of the sheet before it")
                }
                if row.count > 1 { runsWithSeveralSheetsInARow += 1 }
            }
            for (upper, lower) in zip(rows, rows.dropFirst()) {
                #expect(
                    lower.map(\.minY).min()! - upper.map(\.maxY).max()! >= gap - 1e-6,
                    "seed \(seed): a row is not below the row before it"
                )
            }
            if rows.count > 1 { runsWithSeveralRows += 1 }
            for node in map.nodes.values where map.isFree(node.id) {
                let expected = try #require(positions[node.title])
                let center = try #require(centers[sheetIndex(of: node)])
                #expect(abs(node.position!.x - center.x - expected.x) < 1e-6, "seed \(seed)")
                #expect(abs(node.position!.y - center.y - expected.y) < 1e-6, "seed \(seed)")
                freeNodesChecked += 1
            }
        }
        #expect(runsWithSeveralRows > 0)
        #expect(runsWithSeveralSheetsInARow > 0)
        #expect(freeNodesChecked > 0)
        #expect(titlesReachingPastTheirSheetsBoxes > 0)
        #expect(badgesReachingPastTheirSheetsBoxes > 0)
    }
}

private func fixtures() throws -> URL {
    try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
}

@Suite("XMind fixtures")
struct XMindFixtureTests {
    /// No fixture has an image or a marker the reader leaves out, so this file has both.
    @Test func imagesAndMarkersTheReaderLeavesOutStillHaveTheCountsOfTheIndependentCounter() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "mindy-counts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "R", "children": {"attached": [
              {"id": "a", "title": "A", "image": {"src": "xap:resources/gone.png"}, "markers": [{"markerId": "priority-1"}, {"markerId": "smiley-laugh"}]},
              {"id": "b", "title": "B", "image": {"src": "https://example.com/b.png"}}]}}}]
            """
        let data = try archive(["content.json": Data(content.utf8)])
        try data.write(to: folder.appending(path: "left-out.xmind"))
        let expected = try #require(try runCounter(on: folder)["left-out.xmind"])
        let counts = Counts(try XMindImport(data: data))
        #expect(counts == expected)
        #expect((counts.images, counts.markers) == (2, 2))
    }

    /// The expected reports were read from the fixtures' content by hand, not from the
    /// reader. In fixture-05, two topics set `notesDisplay` and ten carry the numbering
    /// extension. fixture-06 is XMind 8, and none of its 21 relationships has a title.
    @Test func aFixturesImportReportNamesWhatWasLeftOutAndHowOften() throws {
        let folder = try fixtures()
        let report = { (name: String) in try XMindImport(data: Data(contentsOf: folder.appending(path: name))).skipped }
        #expect(try report("fixture-05.xmind") == ["Notes shown in the node": 2, "Numbering": 10])
        #expect(try report("fixture-06.xmind") == [:])
    }

    @Test func everyFixtureHasTheCountsTheIndependentCounterWroteForIt() throws {
        let folder = try fixtures()
        let expected = try JSONDecoder().decode(
            [String: Counts].self, from: Data(contentsOf: folder.appending(path: "counts.json"))
        )
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".xmind") }
        #expect(!files.isEmpty)
        #expect(Set(files) == Set(expected.keys))
        #expect(expected.values.contains { $0.relationshipTexts > 0 })
        for (name, counts) in expected.sorted(by: { $0.key < $1.key }) {
            let result = try XMindImport(data: Data(contentsOf: folder.appending(path: name)))
            #expect(Counts(result) == counts, "\(name)")
            #expect(brokenInvariants(result.map) == [], "\(name)")
        }
    }

    @Test func nothingTheCanvasDrawsForAFixtureOverlaps() throws {
        let folder = try fixtures()
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".xmind") }
        var mapsWithSeveralCenters = 0
        var mapsWithAFreeNodeDrawnAwayFromItsPosition = 0
        for name in files.sorted() {
            let map = try MindMap(xmind: Data(contentsOf: folder.appending(path: name)))
            var measurer = NodeMeasurer()
            let canvas = Canvas(map: map, measurer: &measurer)
            #expect(overlapsOnTheCanvas(canvas) == [], "\(name)")
            if map.nodes.values.filter(\.isCenter).count > 1 { mapsWithSeveralCenters += 1 }
            if map.nodes.values.contains(where: { map.isFree($0.id) && canvas.places[$0.id] != $0.position }) {
                mapsWithAFreeNodeDrawnAwayFromItsPosition += 1
            }
        }
        #expect(mapsWithSeveralCenters > 0)
        #expect(mapsWithAFreeNodeDrawnAwayFromItsPosition > 0)
    }

    /// The expected order was read from the fixture's content.json with Python, not with this reader.
    @Test func childrenKeepTheOrderTheyHaveInTheFixture() throws {
        let map = try MindMap(xmind: Data(contentsOf: fixtures().appending(path: "fixture-02.xmind")))
        #expect(titles(map.structuralTargets(of: try node("Rjyshbcf", in: map)), in: map) == [
            "Rtnrecze ldx avyfj azvvdy",
            "Wjepn cek vzlgbm xzoghank",
            "Jqbz lr dtlnnxn",
            "Dfci nh qhgfwfww",
        ])
    }
}

let archivePath = ProcessInfo.processInfo.environment["MINDY_XMIND_ARCHIVE"]

private let repositoryRoot = URL(filePath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()

/// Paths relative to `directory`, in one Unicode form so Python's and Swift's lists compare equal.
private func relativePath(of url: URL, in directory: URL) -> String {
    url.resolvingSymlinksInPath().pathComponents
        .dropFirst(directory.resolvingSymlinksInPath().pathComponents.count)
        .joined(separator: "/")
        .precomposedStringWithCanonicalMapping
}

private func runCounter(on directory: URL) throws -> [String: Counts] {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/env")
    process.arguments = ["python3", "-I", repositoryRoot.appending(path: "tools/xmind_count.py").path, directory.path]
    let output = Pipe()
    process.standardOutput = output
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try #require(process.terminationStatus == 0, "tools/xmind_count.py exited with \(process.terminationStatus)")
    let counts = try JSONDecoder().decode([String: Counts].self, from: data)
    return Dictionary(uniqueKeysWithValues: counts.map { ($0.key.precomposedStringWithCanonicalMapping, $0.value) })
}

func newFormatFiles(in directory: URL) throws -> Set<String> {
    try xmindFiles(in: directory) { $0["content.json"] != nil }
}

/// Lists the files the counter should list, without asking the counter: those with a
/// content.json and the XMind 8 files, which have only a content.xml.
func xmindFiles(in directory: URL) throws -> Set<String> {
    try xmindFiles(in: directory) { $0["content.json"] != nil || $0["content.xml"] != nil }
}

private func xmindFiles(in directory: URL, where holds: (Archive) -> Bool) throws -> Set<String> {
    let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
    var paths: Set<String> = []
    for case let url as URL in enumerator
    where url.pathExtension == "xmind" && !url.lastPathComponent.contains("conflicted copy") {
        guard let archive = try? Archive(url: url, accessMode: .read), holds(archive) else { continue }
        paths.insert(relativePath(of: url, in: directory))
    }
    return paths
}

@Suite("XMind archive contract")
struct XMindArchiveContractTests {
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func everyFileInTheArchiveHasTheCountsOfTheIndependentCounter() throws {
        let archive = URL(filePath: try #require(archivePath), directoryHint: .isDirectory)
        let expected = try runCounter(on: archive)
        let listed = try xmindFiles(in: archive)
        #expect(!expected.isEmpty)
        #expect(!listed.subtracting(try newFormatFiles(in: archive)).isEmpty, "no XMind 8 file is listed")
        #expect(Set(expected.keys) == listed, """
            only the counter lists: \(Set(expected.keys).subtracting(listed).sorted())
            only Swift lists: \(listed.subtracting(expected.keys).sorted())
            """)
        var read = 0
        var textedLinks = 0
        var layoutEvents = LayoutEvents()
        for (path, counts) in expected.sorted(by: { $0.key < $1.key }) {
            do {
                let result = try XMindImport(data: Data(contentsOf: archive.appending(path: path)))
                let map = result.map
                #expect(Counts(result) == counts, "\(path)")
                #expect(brokenInvariants(map) == [], "\(path)")
                #expect(map.links.allSatisfy { $0.text?.isEmpty != true }, "\(path)")
                textedLinks += map.links.count { $0.text != nil }
                var measurer = NodeMeasurer()
                let sizes = measurer.sizes(of: map)
                #expect(brokenLayoutRules(map, sizes: sizes, centerTitleSizes: measurer.centerTitleSizes(of: map), &layoutEvents) == [], "\(path)")
                #expect(overlapsOnTheCanvas(Canvas(map: map, measurer: &measurer)) == [], "\(path)")
                read += 1
            } catch let error as XMindReadError {
                Issue.record("\(path): \(error.message)")
            }
        }
        #expect(read == expected.count)
        #expect(textedLinks > 0)
        #expect(layoutEvents.unbalancedMapsUsingBothSides > 0)
        #expect(layoutEvents.balancedMapsNotSplitInHalf > 0)
        #expect(layoutEvents.treesMovedUp + layoutEvents.treesMovedDown > 0)
    }
}

private func hex(_ text: String) -> RGBAColor {
    RGBAColor(hex: text)!
}

private func structuralLink(from source: NodeID, to target: NodeID, in map: MindMap) throws -> LinkID {
    try #require(map.links.first { $0.isStructural && $0.source == source && $0.target == target }).id
}

/// A sheet in one of XMind's color themes, with its colors and widths: a navy center,
/// a palette of four, and fills, text and lines left to XMind.
private func colorThemeSheet(
    id: String, palette: String = "#F9423A #F6A04D #F3D321 #00BC7B", topics: String, relationships: String = "[]",
    style: String = "null"
) -> String {
    """
    {"id": "\(id)", "title": "\(id)", "rootTopic": \(topics), "relationships": \(relationships), "style": \(style),
     "theme": {"colorThemeId": "smart",
       "centralTopic": {"properties": {"svg:fill": "#000229", "fo:color": "inherited", "line-color": "#000229",
                                       "line-width": "3pt", "border-line-color": "inherited", "border-line-width": "0pt"}},
       "mainTopic": {"properties": {"svg:fill": "inherited", "fo:color": "inherited", "line-color": "inherited",
                                    "line-width": "2pt", "border-line-color": "inherited", "border-line-width": "0pt"}},
       "subTopic": {"properties": {"svg:fill": "inherited", "fo:color": "inherited", "line-color": "inherited",
                                   "border-line-color": "inherited", "border-line-width": "0pt",
                                   "shape-class": "org.xmind.topicShape.roundedRect"}},
       "floatingTopic": {"properties": {"svg:fill": "#EEEBEE", "fo:color": "inherited", "line-color": "inherited",
                                        "line-width": "2pt", "border-line-width": "0pt"}},
       "map": {"properties": {"svg:fill": "#ffffff", "multi-line-colors": "\(palette)"}}}}
    """
}

@Suite("XMind themes")
struct XMindThemeTests {
    /// The expected looks are read off the fixture's JSON by hand: a node's own style
    /// first, then its sheet's theme, then XMind's fallbacks. The thumbnail XMind drew
    /// for the original map shows the center's fill #EBBAB5, the main node's #F3EDCD and
    /// the sub nodes' underline #558ED5.
    @Test func aNodeLooksAsItsOwnStyleThenItsSheetsThemeThenXMindsFallbacksSay() throws {
        let map = try MindMap(xmind: Data(contentsOf: fixtures().appendingPathComponent("fixture-01.xmind")))
        let looks = map.looks()
        func text(_ size: Double, _ alignment: TextAlignment, _ padding: CGSize) -> NodeMeasurer.TextStyle {
            NodeMeasurer.TextStyle(font: TextFont(family: "Open Sans", size: size), alignment: alignment, padding: padding)
        }
        let center = try node("Omqpbt\nNfiaijqci\nHrvh", in: map)
        let main = try node("sr Wdldianiwfq", in: map)
        let otherMain = try node("Zzdq Tklyvnar", in: map)
        let subWithItsOwnLine = try node("Kdfcvyb xutnredm", in: map)
        let subWithTheThemesLine = try node("y qfelg pjgbosx", in: map)
        let free = try node("Jvguu\nNdtPu pw \nByj Ggflxsf", in: map)

        #expect(looks.nodes[center] == NodeLook(
            color: hex("#000000"), fill: hex("#EBBAB5"), text: hex("#000000"), border: hex("#463556"), borderWidth: 4,
            shape: .roundedRect, textStyle: text(24, .center, CGSize(width: 29, height: 15))
        ))
        #expect(looks.nodes[main] == NodeLook(
            color: hex("#000000"), fill: hex("#F3EDCD"), text: hex("#000000"), border: hex("#E98279"), borderWidth: 2,
            shape: .roundedRect, textStyle: text(16, .left, CGSize(width: 18, height: 10))
        ))
        #expect(looks.nodes[subWithItsOwnLine] == NodeLook(
            color: hex("#000000"), fill: nil, text: hex("#000000"), border: hex("#558ED5"), borderWidth: 3,
            shape: .underline, textStyle: text(14, .left, CGSize(width: 6, height: 6))
        ))
        #expect(looks.nodes[subWithTheThemesLine] == NodeLook(
            color: hex("#558ED5"), fill: nil, text: hex("#0A0E16"), border: hex("#558ED5"), borderWidth: 3,
            shape: .underline, textStyle: text(14, .left, CGSize(width: 6, height: 6))
        ))
        #expect(looks.nodes[free] == NodeLook(
            color: hex("#000000"), fill: hex("#EBBAB5"), text: hex("#000000"), border: hex("#463556"), borderWidth: 4,
            shape: .roundedRect, textStyle: text(24, .center, CGSize(width: 11, height: 11))
        ))
        #expect(try looks.links[structuralLink(from: center, to: main, in: map)] == LinkLook(
            color: hex("#000000"), width: 1, shape: .curve, pattern: .solid, sourceArrow: .none, targetArrow: .none, tapered: false
        ))
        #expect(try looks.links[structuralLink(from: otherMain, to: subWithTheThemesLine, in: map)] == LinkLook(
            color: hex("#558ED5"), width: 1, shape: .curve, pattern: .solid, sourceArrow: .none, targetArrow: .none, tapered: false
        ))
        let relationship = try #require(map.links.first { !$0.isStructural })
        #expect(looks.links[relationship.id] == LinkLook(
            color: hex("#745BAC"), width: 2, shape: .curve, pattern: .dash, sourceArrow: .dot, targetArrow: .dot, tapered: false
        ))
        #expect(looks.background == hex("#FFFFFF"))
    }

    /// The colors come from a map in this theme whose thumbnail XMind drew: white text on
    /// the red main node and on the navy center, black on the green one, and on a sub node
    /// a tint of its branch's red, #FED9D8, with text in that red darkened, which the
    /// thumbnail shows as #620703.
    @Test func aThemeWithAColorThemeIdLeavesFillsAndTextToTheNodeColorAndTheContrastRule() throws {
        let map = try MindMap(xmind: xmind(content: "[" + colorThemeSheet(id: "s", topics: """
            {"id": "c", "title": "C", "children": {"attached": [
                {"id": "red", "title": "Red", "children": {"attached": [{"id": "sub", "title": "Sub"}]}},
                {"id": "orange", "title": "Orange"}, {"id": "yellow", "title": "Yellow"}, {"id": "green", "title": "Green"}]}}
            """, relationships: #"[{"id": "r", "end1Id": "orange", "end2Id": "yellow"}]"#) + "]"))
        let looks = map.looks()
        func colors(_ title: String) throws -> [String?] {
            let look = try #require(looks.nodes[node(title, in: map)])
            return [look.color.hex, look.fill?.hex, look.text.hex, look.border?.hex]
        }
        #expect(try colors("C") == ["#000229", "#000229", "#FFFFFF", "#000229"])
        #expect(try colors("Red") == ["#F9423A", "#F9423A", "#FFFFFF", "#F9423A"])
        #expect(try colors("Yellow") == ["#F3D321", "#F3D321", "#000000", "#F3D321"])
        #expect(try colors("Green") == ["#00BC7B", "#00BC7B", "#000000", "#00BC7B"])
        #expect(try colors("Sub") == ["#F9423A", "#FED9D8", "#630703", "#F9423A"])
        #expect(try looks.nodes[node("Sub", in: map)]?.borderWidth == 0)

        let (center, red, sub) = try (node("C", in: map), node("Red", in: map), node("Sub", in: map))
        #expect(try looks.links[structuralLink(from: center, to: red, in: map)] == LinkLook(
            color: hex("#F9423A"), width: 3, shape: .curve, pattern: .solid, sourceArrow: .none, targetArrow: .none, tapered: false
        ))
        #expect(try looks.links[structuralLink(from: red, to: sub, in: map)] == LinkLook(
            color: hex("#F9423A"), width: 2, shape: .roundedElbow, pattern: .solid, sourceArrow: .none, targetArrow: .none, tapered: false
        ))
        let relationship = try #require(map.links.first { !$0.isStructural })
        #expect(looks.links[relationship.id] == LinkLook(
            color: hex("#00897B"), width: 2, shape: .curve, pattern: .dash, sourceArrow: .none, targetArrow: .triangle, tapered: false
        ))
    }

    /// The free node's lines are in the center's color and its sub nodes are tinted
    /// with it over the sheet's dark background, as the thumbnail XMind drew for a map in
    /// this theme shows: #000229 lines and #292931 fills, with white text.
    @Test func aFreeNodeTakesTheLineColorOfItsSheetsCenter() throws {
        let map = try MindMap(xmind: xmind(content: "[" + colorThemeSheet(id: "s", topics: """
            {"id": "c", "title": "C", "children": {"detached": [{"id": "f", "title": "F", "position": {"x": 400, "y": 0},
                "children": {"attached": [{"id": "n", "title": "N"}]}}]}}
            """, style: ##"{"properties": {"svg:fill": "#333333FF"}}"##) + "]"))
        let looks = map.looks()
        let (free, note) = try (node("F", in: map), node("N", in: map))
        #expect(looks.nodes[free].map { [$0.color.hex, $0.fill?.hex, $0.text.hex] } == ["#000229", "#EEEBEE", "#000000"])
        #expect(looks.nodes[note].map { [$0.color.hex, $0.fill?.hex, $0.text.hex] } == ["#000229", "#292931", "#FFFFFF"])
        #expect(try looks.links[structuralLink(from: free, to: note, in: map)]?.color.hex == "#000229")
        #expect(looks.background.hex == "#333333")
    }

    /// The center leaves its line width and color unset, so it takes XMind's 2 and
    /// #141414, and main nodes take its color. Sub nodes leave their width unset, so they
    /// take the main nodes' 4, and so does a border without a width.
    @Test func aLineOrBorderTheThemeLeavesUnsetComesFromTheLevelAbove() throws {
        let map = try MindMap(xmind: xmind(content: """
            [{"id": "s", "title": "S", "rootTopic": {"id": "c", "title": "C", "children": {"attached": [
                {"id": "m", "title": "M", "children": {"attached": [
                    {"id": "s1", "title": "S1", "children": {"attached": [{"id": "s2", "title": "S2"}]}}]}}]}},
              "theme": {"mainTopic": {"properties": {"line-width": "4pt"}}}}]
            """))
        let looks = map.looks()
        let (center, main, sub, deeper) = try (node("C", in: map), node("M", in: map), node("S1", in: map), node("S2", in: map))
        #expect(try looks.links[structuralLink(from: center, to: main, in: map)]?.width == 2)
        #expect(try looks.links[structuralLink(from: main, to: sub, in: map)]?.width == 4)
        #expect(try looks.links[structuralLink(from: sub, to: deeper, in: map)]?.width == 4)
        #expect(looks.nodes[sub]?.borderWidth == 4)
        #expect(looks.nodes[main]?.color.hex == "#141414")
        #expect(looks.nodes[main]?.border?.hex == "#141414")
    }

    @Test func aSheetsOwnStyleTakesThePlaceOfItsThemesMapStyle() throws {
        let map = try MindMap(xmind: xmind(content: """
            [{"id": "s", "title": "S", "rootTopic": {"id": "c", "title": "C", "children": {"attached": [{"id": "m", "title": "M"}]}},
              "theme": {"map": {"properties": {"svg:fill": "#ffffff", "line-tapered": "none"}}},
              "style": {"properties": {"svg:fill": "#333333", "line-tapered": "tapered"}}}]
            """))
        let looks = map.looks()
        #expect(looks.background.hex == "#333333")
        #expect(try looks.links[structuralLink(from: node("C", in: map), to: node("M", in: map), in: map)]?.tapered == true)
    }

    /// A theme part of the wrong type counts as missing: the main node falls back to
    /// XMind's #EEEEEE fill and #333333 text, and the background to white.
    @Test func aThemeInAFormXMindDoesNotWriteStillOpensWithXMindsFallbacks() throws {
        let map = try MindMap(xmind: xmind(content: """
            [{"id": "s", "title": "S", "rootTopic": {"id": "c", "title": "C", "children": {"attached": [{"id": "m", "title": "M"}]}},
              "theme": {"mainTopic": "nonsense", "subTopic": {"properties": []}, "map": {"properties": {"svg:fill": 7}},
                        "colorThemeId": 3},
              "style": "nonsense"},
             {"id": "t", "title": "T", "rootTopic": {"id": "d", "title": "D"}, "theme": "nonsense"}]
            """))
        let looks = map.looks()
        let main = try #require(looks.nodes[node("M", in: map)])
        #expect([main.fill?.hex, main.text.hex] == ["#EEEEEE", "#333333"])
        #expect(looks.background == .white)
    }

    /// The first sheet's theme is also the map's.
    @Test func eachSheetGivesItsThemeToItsCenterAndFreeNodesAndSheetsInTheSameThemeShareOneCopy() throws {
        let topics = { (prefix: String) in
            """
            {"id": "\(prefix)c", "title": "\(prefix)C", "children": {
                "attached": [{"id": "\(prefix)m", "title": "\(prefix)M"}],
                "detached": [{"id": "\(prefix)f", "title": "\(prefix)F", "position": {"x": 300, "y": 300}}]}}
            """
        }
        let map = try MindMap(xmind: xmind(content: "[" + [
            colorThemeSheet(id: "a", topics: topics("a")),
            colorThemeSheet(id: "b", topics: topics("b")),
            colorThemeSheet(id: "c", palette: "#486AFF #4D49BE", topics: topics("c")),
        ].joined(separator: ",") + "]"))
        #expect(map.themes.count == 2)
        let first = map.defaultTheme
        let other = try #require(map.themes.keys.first { $0 != first })
        var ownThemes: [String: ThemeID?] = [:]
        for node in map.nodes.values {
            ownThemes[node.title] = node.ownTheme
        }
        #expect(ownThemes == [
            "aC": first, "aM": nil, "aF": first, "bC": first, "bM": nil, "bF": first, "cC": other, "cM": nil, "cF": other,
        ])
        #expect(map.themes[other]?.palette?.colors.map(\.hex) == ["#486AFF", "#4D49BE"])
    }
}

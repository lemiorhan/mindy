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

struct Counts: Decodable, Equatable, CustomStringConvertible {
    let nodes: Int
    let relationships: Int
    let freeNodes: Int

    init(nodes: Int, relationships: Int, freeNodes: Int) {
        self.nodes = nodes
        self.relationships = relationships
        self.freeNodes = freeNodes
    }

    init(_ map: MindMap) {
        nodes = map.nodes.count
        relationships = map.links.count { !$0.isStructural }
        freeNodes = map.nodes.keys.count { map.isFree($0) }
    }

    var description: String {
        "\(nodes) nodes, \(relationships) relationships, \(freeNodes) free nodes"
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

    @Test func anXMind8FileIsRejectedWithItsReason() throws {
        let data = try xmind([(path: "content.xml", text: "<xmap-content/>")])
        #expect(throws: XMindReadError.xmind8) { try MindMap(xmind: data) }
        #expect(XMindReadError.xmind8.message.contains("XMind 8"))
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

    @Test func aRelationshipToATopicThatIsNotInTheSheetIsRejected() throws {
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "Root"},
              "relationships": [{"id": "x", "end1Id": "r", "end2Id": "gone"}]}]
            """
        #expect(throws: XMindReadError.relationshipEndMissing) { try MindMap(xmind: xmind(content: content)) }
    }

    @Test func aRelationshipFromATopicToItselfIsRejected() throws {
        let content = """
            [{"id": "s", "title": "S", "rootTopic": {"id": "r", "title": "Root"},
              "relationships": [{"id": "x", "end1Id": "r", "end2Id": "r"}]}]
            """
        #expect(throws: XMindReadError.relationshipToItself) { try MindMap(xmind: xmind(content: content)) }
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
        sheets.append(["id": "sheet\(sheet)", "title": "Sheet \(sheet)", "rootTopic": root])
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
    /// before it, so no two sheets overlap. Free nodes count as part of their sheet.
    @Test func importedSheetsStandInARowByRowGridAboutAsWideAsItIsTallWithoutOverlapping() throws {
        var runsWithSeveralRows = 0
        var runsWithSeveralSheetsInARow = 0
        var freeNodesChecked = 0
        for seed in UInt64(1)...30 {
            var rng = SplitMix64(seed: seed)
            let count = 1 + rng.below(10)
            let (content, positions) = try randomSheets(count, &rng)
            let map = try MindMap(xmind: xmind(content: content))
            #expect(brokenInvariants(map) == [], "seed \(seed)")
            var measurer = NodeMeasurer()
            let sizes = measurer.sizes(of: map)
            let places = map.places(sizes: sizes)
            var boxes = Array(repeating: CGRect.null, count: count)
            var centers: [Int: CGPoint] = [:]
            for node in map.nodes.values {
                boxes[sheetIndex(of: node)] = boxes[sheetIndex(of: node)].union(box(at: places[node.id]!, size: sizes[node.id]!))
                if node.isCenter {
                    centers[sheetIndex(of: node)] = node.position
                }
            }
            var columns = 1
            while columns * columns < count {
                columns += 1
            }
            let rows = stride(from: 0, to: count, by: columns).map { Array(boxes[$0..<min($0 + columns, count)]) }
            for row in rows {
                for (left, right) in zip(row, row.dropFirst()) {
                    #expect(left.maxX < right.minX, "seed \(seed): a sheet is not right of the sheet before it")
                }
                if row.count > 1 { runsWithSeveralSheetsInARow += 1 }
            }
            for (upper, lower) in zip(rows, rows.dropFirst()) {
                #expect(upper.map(\.maxY).max()! < lower.map(\.minY).min()!, "seed \(seed): a row is not below the row before it")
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
    }
}

private func fixtures() throws -> URL {
    try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
}

@Suite("XMind fixtures")
struct XMindFixtureTests {
    @Test func everyFixtureHasTheCountsTheIndependentCounterWroteForIt() throws {
        let folder = try fixtures()
        let expected = try JSONDecoder().decode(
            [String: Counts].self, from: Data(contentsOf: folder.appending(path: "counts.json"))
        )
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".xmind") }
        #expect(!files.isEmpty)
        #expect(Set(files) == Set(expected.keys))
        for (name, counts) in expected.sorted(by: { $0.key < $1.key }) {
            let map = try MindMap(xmind: Data(contentsOf: folder.appending(path: name)))
            #expect(Counts(map) == counts, "\(name)")
            #expect(brokenInvariants(map) == [], "\(name)")
        }
    }

    @Test func everyFixtureIsLaidOutWithoutOverlapsInsideATreeOrBetweenTheTreesOfTwoCenters() throws {
        let folder = try fixtures()
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".xmind") }
        var mapsWithSeveralCenters = 0
        for name in files.sorted() {
            let map = try MindMap(xmind: Data(contentsOf: folder.appending(path: name)))
            var measurer = NodeMeasurer()
            let sizes = measurer.sizes(of: map)
            let places = map.places(sizes: sizes)
            #expect(overlapsInsideATree(map, sizes: sizes, places: places) == [], "\(name)")
            var centerTrees: [NodeID: CGRect] = [:]
            for (id, root) in treeRoots(map, places: places) where map.nodes[root]!.isCenter {
                centerTrees[root, default: .null] = centerTrees[root, default: .null].union(box(at: places[id]!, size: sizes[id]!))
            }
            let trees = Array(centerTrees.values)
            for i in trees.indices {
                for j in trees.indices where i < j {
                    #expect(!overlap(trees[i], trees[j]), "\(name): the trees of two centers overlap")
                }
            }
            if trees.count > 1 { mapsWithSeveralCenters += 1 }
        }
        #expect(mapsWithSeveralCenters > 0)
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

/// Lists the files the counter should list, without asking the counter.
func newFormatFiles(in directory: URL) throws -> Set<String> {
    let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
    var paths: Set<String> = []
    for case let url as URL in enumerator
    where url.pathExtension == "xmind" && !url.lastPathComponent.contains("conflicted copy") {
        guard let archive = try? Archive(url: url, accessMode: .read), archive["content.json"] != nil else { continue }
        paths.insert(relativePath(of: url, in: directory))
    }
    return paths
}

@Suite("XMind archive contract")
struct XMindArchiveContractTests {
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func everyNewFormatFileInTheArchiveHasTheCountsOfTheIndependentCounter() throws {
        let archive = URL(filePath: try #require(archivePath), directoryHint: .isDirectory)
        let expected = try runCounter(on: archive)
        let listed = try newFormatFiles(in: archive)
        #expect(!expected.isEmpty)
        #expect(Set(expected.keys) == listed, """
            only the counter lists: \(Set(expected.keys).subtracting(listed).sorted())
            only Swift lists: \(listed.subtracting(expected.keys).sorted())
            """)
        var read = 0
        var layoutEvents = LayoutEvents()
        for (path, counts) in expected.sorted(by: { $0.key < $1.key }) {
            do {
                let map = try MindMap(xmind: Data(contentsOf: archive.appending(path: path)))
                #expect(Counts(map) == counts, "\(path)")
                #expect(brokenInvariants(map) == [], "\(path)")
                var measurer = NodeMeasurer()
                #expect(brokenLayoutRules(map, sizes: measurer.sizes(of: map), &layoutEvents) == [], "\(path)")
                read += 1
            } catch let error as XMindReadError {
                Issue.record("\(path): \(error.message)")
            }
        }
        #expect(read == expected.count)
        #expect(layoutEvents.unbalancedMapsUsingBothSides > 0)
        #expect(layoutEvents.balancedMapsNotSplitInHalf > 0)
    }
}

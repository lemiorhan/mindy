import CoreGraphics
import Testing
@testable import MindyCore

/// A center gives structural links to a folded node and to a sibling; the folded node
/// hides the node under it. A free node far below has a node of its own, and a
/// relationship link to the hidden node.
private struct Sample {
    var map = MindMap()
    let center: NodeID
    let folded: NodeID
    let hidden: NodeID
    let sibling: NodeID
    let free: NodeID
    let freeChild: NodeID
    let relationship: LinkID

    init() {
        center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        folded = map.tab(from: center)
        hidden = map.tab(from: folded)
        sibling = map.tab(from: center)
        free = map.addFreeNode(at: CGPoint(x: 0, y: 600))
        freeChild = map.tab(from: free)
        relationship = try! map.drawLink(from: free, to: hidden)
        for (id, title) in [(center, "Plan"), (folded, "Costs"), (hidden, "Rent"), (sibling, "Tax"), (free, "Loose"), (freeChild, "Note")] {
            map.setTitle(title, of: id)
        }
        map.setFolded(true, node: folded)
    }

    func link(to target: NodeID) -> LinkID {
        map.links.first { $0.target == target }!.id
    }
}

private let unknownNode = NodeID(value: 999)
private let unknownLink = LinkID(value: 999)

private func kind(_ value: Any) -> String {
    Mirror(reflecting: value).children.first?.label ?? "\(value)"
}

private func usesALabel(_ value: Any) -> Bool {
    if case .label? = value as? NodeRef {
        return true
    }
    return Mirror(reflecting: value).children.contains { usesALabel($0.value) }
}

/// Mostly parts the map can take: ids are drawn from the map the earlier parts left,
/// labels from the earlier parts. Now and then an id or a label that is not there.
private func randomChange(_ map: MindMap, labels: [String], _ rng: inout SplitMix64) -> MapChange {
    let ids = map.nodes.keys.sorted { $0.value < $1.value }
    let linkIDs = map.links.map(\.id)
    func node() -> NodeRef {
        if let label = rng.pick(labels), rng.below(3) == 0 {
            return .label(label)
        }
        return switch rng.below(14) {
        case 0: .node(unknownNode)
        case 1: .label(rng.pick(labels) ?? "ghost")
        case 2: .label("ghost")
        default: rng.pick(ids).map(NodeRef.node) ?? .node(unknownNode)
        }
    }
    func link() -> LinkID {
        rng.below(12) == 0 ? unknownLink : rng.pick(linkIDs) ?? unknownLink
    }
    func label() -> String? {
        rng.below(2) == 0 ? nil : "L\(rng.below(4))"
    }
    func marker() -> String {
        rng.below(10) == 0 ? "nope" : rng.pick(Marker.all.map(\.id))!
    }
    func text() -> String? {
        rng.below(3) == 0 ? nil : rng.pick(["", "a", "two\nlines"])
    }
    switch rng.below(17) {
    case 0: return .addNode(under: node(), title: "n", label: label())
    case 1: return .addCenterNode(title: "c", label: label())
    case 2: return .addFreeNode(title: "f", label: label())
    case 3: return .deleteNodes((0...rng.below(2)).map { _ in node() })
    case 4:
        let shared = ids.filter { map.structuralSources(of: $0).count > 1 }
        return .move(rng.below(3) == 0 ? rng.pick(shared).map(NodeRef.node) ?? node() : node(), under: node())
    case 5:
        let target = rng.pick(ids)
        let source = target.flatMap { rng.below(4) == 0 ? rng.pick(ids) : rng.pick(map.structuralSources(of: $0)) }
        return .reorder(target.map(NodeRef.node) ?? node(), under: source.map(NodeRef.node) ?? node(), to: rng.below(5) - 1)
    case 6: return .setTitle(node(), rng.pick(["", "t", "two\nlines"])!)
    case 7: return .setNote(node(), text())
    case 8: return .setWebAddress(node(), text())
    case 9: return .addMarker(node(), marker())
    case 10: return .removeMarker(node(), marker())
    case 11: return .setFolded(node(), rng.below(2) == 0)
    case 12: return .markCenter(node())
    case 13:
        let linked = ids.filter { !map.structuralSources(of: $0).isEmpty }
        let target = rng.below(2) == 0 ? rng.pick(linked).map(NodeRef.node) ?? node() : node()
        return .drawLink(from: node(), to: target, isStructural: rng.below(2) == 0, text: rng.below(4) == 0 ? "t" : nil)
    case 14: return .setStructural(link(), rng.below(2) == 0)
    case 15: return .setText(link(), text())
    default: return .deleteLinks((0...rng.below(2)).map { _ in link() })
    }
}

@Suite("Map changes")
struct MapChangeTests {
    /// A list either leaves a map that keeps every rule, or leaves the map as it was.
    /// Most lists are built from parts the map can take, so that every kind of change
    /// is accepted somewhere; one list in four carries one part the map cannot take.
    @Test func afterAnyListTheMapKeepsItsRulesOrIsUnchanged() throws {
        var measurer = NodeMeasurer()
        var acceptedKinds: Set<String> = []
        var reasons: Set<String> = []
        var acceptedLists = 0
        var acceptedLabelUses = 0
        for seed in UInt64(1)...100 {
            var rng = SplitMix64(seed: seed)
            var events = Events()
            var map = MindMap()
            for _ in 0..<25 {
                try? randomEdit(&map, &rng, &events)
            }
            // Random edits seldom leave a node with several sources, which a move refuses.
            for _ in 0..<3 {
                let ids = map.nodes.keys.sorted { $0.value < $1.value }
                if let source = rng.pick(ids), let target = rng.pick(ids.filter { !map.structuralSources(of: $0).isEmpty }) {
                    _ = try? map.apply([.drawLink(from: .node(source), to: .node(target), isStructural: true, text: nil)], measurer: &measurer)
                }
            }
            for _ in 0..<12 {
                let wantsARefusal = rng.below(4) == 0
                var list: [MapChange] = []
                var labels: [String] = []
                var shadow = map
                for _ in 0..<(1 + rng.below(8)) {
                    let change = randomChange(shadow, labels: labels, &rng)
                    var trial = map
                    if (try? trial.apply(list + [change], measurer: &measurer)) != nil {
                        list.append(change)
                        shadow = trial
                        if case .addNode(_, _, let label?) = change { labels.append(label) }
                        if case .addCenterNode(_, let label?) = change { labels.append(label) }
                        if case .addFreeNode(_, let label?) = change { labels.append(label) }
                    } else if wantsARefusal {
                        list.append(change)
                        break
                    }
                }
                let before = map
                do {
                    try map.apply(list, measurer: &measurer)
                    #expect(brokenInvariants(map) == [], "seed \(seed): \(list)")
                    acceptedKinds.formUnion(list.map(kind))
                    acceptedLists += 1
                    acceptedLabelUses += list.filter(usesALabel).count
                } catch {
                    #expect(map == before, "seed \(seed): \(list)")
                    #expect(error.part == list.count - 1, "seed \(seed): \(list)")
                    reasons.insert(kind(error.reason))
                }
            }
        }
        #expect(acceptedLists > 200)
        #expect(acceptedLabelUses > 50)
        #expect(acceptedKinds == [
            "addNode", "addCenterNode", "addFreeNode", "deleteNodes", "move", "reorder", "setTitle", "setNote",
            "setWebAddress", "addMarker", "removeMarker", "setFolded", "markCenter", "drawLink", "setStructural",
            "setText", "deleteLinks",
        ])
        #expect(reasons == [
            "edit", "unknownNode", "unknownLink", "unknownLabel", "labelUsedTwice", "unknownMarker", "notUnder",
            "indexOutOfRange", "severalSources", "hidden",
        ])
    }

    @Test func aCenterMadeOnAnEmptyMapSitsInItsMiddleAndTakesNodesInTheSameList() throws {
        var map = MindMap()
        var measurer = NodeMeasurer()
        let labels = try map.apply([
            .addCenterNode(title: "Plan", label: "plan"),
            .addNode(under: .label("plan"), title: "Costs", label: "costs"),
            .addNode(under: .label("costs"), title: "Rent", label: nil),
            .addNode(under: .label("plan"), title: "Gone", label: "gone"),
            .deleteNodes([.label("gone")]),
        ], measurer: &measurer)

        let plan = try #require(labels["plan"])
        let costs = try #require(labels["costs"])
        #expect(Set(labels.keys) == ["plan", "costs"])
        #expect(map.nodes[plan]?.isCenter == true)
        #expect(map.nodes[plan]?.position == .zero)
        #expect(map.nodes[plan]?.title == "Plan")
        #expect(map.structuralTargets(of: plan) == [costs])
        #expect(map.structuralTargets(of: costs).map { map.nodes[$0]!.title } == ["Rent"])
        #expect(brokenInvariants(map) == [])
    }

    /// Each list is refused at the part named, and the map is as it was.
    @Test func aListWithAPartTheMapCannotTakeIsRefusedWholeAtThatPart() {
        let s = Sample()
        let cases: [(String, [MapChange], MapChangeRejection)] = [
            ("unknown node", [.setTitle(.node(s.center), "New"), .setTitle(.node(unknownNode), "x")],
             MapChangeRejection(part: 1, reason: .unknownNode(unknownNode))),
            ("unknown label", [.addNode(under: .label("x"), title: "a", label: nil)],
             MapChangeRejection(part: 0, reason: .unknownLabel("x"))),
            ("label used twice", [.addNode(under: .node(s.center), title: "a", label: "a"), .addNode(under: .node(s.center), title: "b", label: "a")],
             MapChangeRejection(part: 1, reason: .labelUsedTwice("a"))),
            ("unknown link text", [.setText(unknownLink, "a")], MapChangeRejection(part: 0, reason: .unknownLink(unknownLink))),
            ("unknown link structure", [.setStructural(unknownLink, true)], MapChangeRejection(part: 0, reason: .unknownLink(unknownLink))),
            ("unknown link deleted", [.deleteLinks([s.link(to: s.sibling), unknownLink])], MapChangeRejection(part: 0, reason: .unknownLink(unknownLink))),
            ("unknown node deleted", [.deleteNodes([.node(s.sibling), .node(unknownNode)])], MapChangeRejection(part: 0, reason: .unknownNode(unknownNode))),
            ("unknown marker", [.addMarker(.node(s.center), "nope")], MapChangeRejection(part: 0, reason: .unknownMarker("nope"))),
            ("not under", [.reorder(.node(s.freeChild), under: .node(s.center), to: 0)],
             MapChangeRejection(part: 0, reason: .notUnder(s.freeChild, source: s.center))),
            ("out of range", [.reorder(.node(s.sibling), under: .node(s.center), to: 2)],
             MapChangeRejection(part: 0, reason: .indexOutOfRange(2, count: 2))),
            ("negative", [.reorder(.node(s.sibling), under: .node(s.center), to: -1)],
             MapChangeRejection(part: 0, reason: .indexOutOfRange(-1, count: 2))),
            ("several sources", [.drawLink(from: .node(s.free), to: .node(s.sibling), isStructural: true, text: nil), .move(.node(s.sibling), under: .node(s.freeChild))],
             MapChangeRejection(part: 1, reason: .severalSources(s.sibling))),
            ("structural text", [.drawLink(from: .node(s.free), to: .node(s.sibling), isStructural: true, text: "uses")],
             MapChangeRejection(part: 0, reason: .edit(.textNeedsRelationshipLink))),
            ("self link", [.drawLink(from: .node(s.center), to: .node(s.center), isStructural: false, text: nil)],
             MapChangeRejection(part: 0, reason: .edit(.selfLink))),
            ("loop", [.move(.node(s.center), under: .node(s.sibling))], MapChangeRejection(part: 0, reason: .edit(.wouldCreateCycle))),
            ("hidden moved", [.move(.node(s.hidden), under: .node(s.free))], MapChangeRejection(part: 0, reason: .hidden(s.hidden, folds: [s.folded]))),
            ("hidden freed", [.setStructural(s.link(to: s.hidden), false)], MapChangeRejection(part: 0, reason: .hidden(s.hidden, folds: [s.folded]))),
            ("hidden unlinked", [.deleteLinks([s.link(to: s.hidden)])], MapChangeRejection(part: 0, reason: .hidden(s.hidden, folds: [s.folded]))),
            ("hidden centered", [.markCenter(.node(s.hidden))], MapChangeRejection(part: 0, reason: .hidden(s.hidden, folds: [s.folded]))),
            ("hidden joined", [.drawLink(from: .node(s.free), to: .node(s.hidden), isStructural: true, text: nil)],
             MapChangeRejection(part: 0, reason: .hidden(s.hidden, folds: [s.folded]))),
            ("hidden joined by its link", [.setStructural(s.relationship, true)], MapChangeRejection(part: 0, reason: .hidden(s.hidden, folds: [s.folded]))),
        ]
        for (name, changes, expected) in cases {
            var map = s.map
            var measurer = NodeMeasurer()
            #expect(throws: expected, "\(name)") {
                try map.apply(changes, measurer: &measurer)
            }
            #expect(map == s.map, "\(name)")
        }
    }

    @Test func aLabelledNodeDeletedEarlierInTheListIsUnknownLater() throws {
        var s = Sample()
        var measurer = NodeMeasurer()
        let error = #expect(throws: MapChangeRejection.self) {
            try s.map.apply([
                .addNode(under: .node(s.center), title: "a", label: "a"),
                .deleteNodes([.label("a")]),
                .setTitle(.label("a"), "b"),
            ], measurer: &measurer)
        }
        #expect(error?.part == 2)
        guard case .unknownNode? = error?.reason else {
            Issue.record("\(String(describing: error))")
            return
        }
    }

    @Test func aHiddenNodeCanBeMovedOnceAnEarlierPartUnfoldsIt() throws {
        var s = Sample()
        var measurer = NodeMeasurer()
        try s.map.apply([.setFolded(.node(s.folded), false), .move(.node(s.hidden), under: .node(s.free))], measurer: &measurer)
        #expect(s.map.structuralSources(of: s.hidden) == [s.free])
        #expect(s.map.structuralTargets(of: s.free) == [s.freeChild, s.hidden])
        #expect(!s.map.isPinned(s.hidden))
        #expect(brokenInvariants(s.map) == [])
    }

    /// Moving takes the old structural link away first: joining while it is still there
    /// would pin the node where it stood.
    @Test func aMovedNodeTakesItsNodesAlongAndIsNotPinned() throws {
        var s = Sample()
        var measurer = NodeMeasurer()
        try s.map.apply([.move(.node(s.folded), under: .node(s.free)), .move(.node(s.free), under: .node(s.sibling))], measurer: &measurer)
        #expect(s.map.structuralSources(of: s.folded) == [s.free])
        #expect(s.map.structuralSources(of: s.hidden) == [s.folded])
        #expect(s.map.structuralSources(of: s.free) == [s.sibling])
        #expect(s.map.nodes[s.folded]?.position == nil)
        #expect(s.map.nodes[s.free]?.position == nil)
        #expect(!s.map.links.contains { $0.source == s.center && $0.target == s.folded })
        #expect(s.map.links.filter(\.isStructural).count == 5)
        #expect(brokenInvariants(s.map) == [])
    }

    @Test func newCentersAndFreeNodesStandBesideTheTreesAndNothingOverlaps() throws {
        var s = Sample()
        var measurer = NodeMeasurer()
        s.map.setFolded(false, node: s.folded)
        let before = Canvas(map: s.map, measurer: &measurer).bounds
        let labels = try s.map.apply([
            .addCenterNode(title: "Second plan", label: "second"),
            .addNode(under: .label("second"), title: "One", label: nil),
            .addNode(under: .label("second"), title: "Two", label: nil),
            .addNode(under: .label("second"), title: "Three", label: nil),
            .addFreeNode(title: "Loose too", label: "loose"),
            .addNode(under: .label("loose"), title: "Four", label: nil),
        ], measurer: &measurer)

        let canvas = Canvas(map: s.map, measurer: &measurer)
        let secondID = try #require(labels["second"])
        let looseID = try #require(labels["loose"])
        let second = try #require(canvas.boxes[secondID])
        let loose = try #require(canvas.boxes[looseID])
        #expect(second.minX > before.maxX)
        #expect(loose.minX > second.maxX)
        #expect(overlapsOnTheCanvas(canvas) == [])
        #expect(s.map.isFree(looseID))
        #expect(brokenInvariants(s.map) == [])
    }

    /// a and b stand on the right, c and d on the left. Only the node named moves side,
    /// and it joins the side of the node before it, or the right when it comes first.
    @Test(arguments: [(3, 0, 3, [3, 0, 1, 2]), (1, 3, 1, [0, 2, 3, 1])])
    func reorderingInAnUnbalancedMapMovesNoOtherNodeAcrossTheCenter(moved: Int, to index: Int, rightCount: Int, order: [Int]) throws {
        var map = MindMap()
        var measurer = NodeMeasurer()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let mains = (0..<4).map { _ in map.tab(from: center) }
        try map.setOwnLayout(.map(.unbalanced(rightCount: 2)), of: center)

        try map.apply([.reorder(.node(mains[moved]), under: .node(center), to: index)], measurer: &measurer)
        #expect(map.structuralTargets(of: center) == order.map { mains[$0] })
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: rightCount)))
    }

    @Test func aRefusalTellsClaudeWhichChangeCountedFromOneWhyAndToReadTheMapAgain() {
        #expect(MapChangeRejection(part: 1, reason: .unknownNode(NodeID(value: 7))).message
            == "Change 2 was refused: There is no node 7. Nothing was changed. Read the map again before trying again.")
        #expect(MapChangeRejection(part: 0, reason: .hidden(NodeID(value: 4), folds: [NodeID(value: 2)])).message
            == "Change 1 was refused: Node 4 is hidden by a fold. Unfold node 2 first. Nothing was changed. Read the map again before trying again.")
        #expect(MapChangeRejection(part: 2, reason: .hidden(NodeID(value: 9), folds: [NodeID(value: 2), NodeID(value: 5)])).message
            == "Change 3 was refused: Node 9 is hidden by a fold. Unfold nodes 2 and 5 first. Nothing was changed. Read the map again before trying again.")
        #expect(MapChangeRejection(part: 0, reason: .edit(.wouldCreateCycle)).message
            == "Change 1 was refused: This link can't join the structure, because the structure would loop back on itself. Nothing was changed. Read the map again before trying again.")
    }

    @Test func addingAMarkerTwiceOrRemovingOneTheNodeLacksChangesNothing() throws {
        var s = Sample()
        var measurer = NodeMeasurer()
        try s.map.apply([
            .addMarker(.node(s.center), "priority-1"),
            .addMarker(.node(s.center), "priority-1"),
            .addMarker(.node(s.center), "flag-red"),
            .removeMarker(.node(s.center), "flag-red"),
            .removeMarker(.node(s.center), "flag-red"),
            .addMarker(.node(s.center), "priority-2"),
        ], measurer: &measurer)
        #expect(s.map.nodes[s.center]?.markers == [Marker(id: "priority-2")!])
    }

    @Test func linkPartsDrawJoinFreeAndDeleteLinks() throws {
        var s = Sample()
        var measurer = NodeMeasurer()
        let siblingPlace = try #require(Canvas(map: s.map, measurer: &measurer).places[s.sibling])
        try s.map.apply([
            .drawLink(from: .node(s.sibling), to: .node(s.freeChild), isStructural: false, text: "feeds"),
            .setStructural(s.link(to: s.sibling), false),
            .deleteLinks([s.link(to: s.freeChild)]),
            .setNote(.node(s.center), "Why"),
            .setWebAddress(.node(s.center), "https://example.com"),
        ], measurer: &measurer)

        let relationship = try #require(s.map.links.first { !$0.isStructural && $0.source == s.sibling })
        #expect(relationship.target == s.freeChild)
        #expect(relationship.text == "feeds")
        #expect(s.map.isFree(s.sibling))
        #expect(s.map.nodes[s.sibling]?.position == siblingPlace)
        #expect(s.map.isFree(s.freeChild))
        #expect(s.map.nodes[s.center]?.note == "Why")
        #expect(s.map.nodes[s.center]?.webAddress == "https://example.com")
        #expect(brokenInvariants(s.map) == [])
    }
}

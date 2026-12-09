import CoreGraphics
import Foundation
import Testing
@testable import MindyCore

func box(at place: CGPoint, size: CGSize) -> CGRect {
    CGRect(x: place.x - size.width / 2, y: place.y - size.height / 2, width: size.width, height: size.height)
}

func overlap(_ a: CGRect, _ b: CGRect) -> Bool {
    let shared = a.intersection(b)
    return !shared.isNull && shared.width > 0 && shared.height > 0
}

/// A node without a position is placed by the tree it hangs in; the tree's root is
/// the first node with a position on the way up its only source.
func treeRoots(_ map: MindMap, places: [NodeID: CGPoint]) -> [NodeID: NodeID] {
    var source: [NodeID: NodeID] = [:]
    for link in map.links where link.isStructural {
        source[link.target] = link.source
    }
    var roots: [NodeID: NodeID] = [:]
    for id in places.keys {
        var root = id
        while map.nodes[root]!.position == nil {
            root = source[root]!
        }
        roots[id] = root
    }
    return roots
}

/// Every two of the boxes, center titles and fold badges the canvas draws that overlap.
func overlapsOnTheCanvas(_ canvas: Canvas) -> [String] {
    var frames = canvas.boxes.map { ("node \($0.key.value)", $0.value) }
    frames += canvas.centerTitles.map { ("the center title of \($0.key.value)", $0.value) }
    frames += canvas.foldBadges.map { ("the fold badge of \($0.key.value)", $0.value.frame) }
    frames.sort { $0.1.minX < $1.1.minX }
    var found: [String] = []
    for i in frames.indices {
        for j in frames.indices[(i + 1)...] {
            guard frames[j].1.minX < frames[i].1.maxX else { break }
            if overlap(frames[i].1, frames[j].1) {
                found.append("\(frames[i].0) and \(frames[j].0) overlap")
            }
        }
    }
    return found
}

func overlapsInsideATree(_ map: MindMap, sizes: [NodeID: CGSize], places: [NodeID: CGPoint]) -> [String] {
    let roots = treeRoots(map, places: places)
    let trees = Dictionary(grouping: places.keys, by: { roots[$0]! })
    var found: [String] = []
    for members in trees.values {
        let boxes = members.map { ($0, box(at: places[$0]!, size: sizes[$0]!)) }
        for i in boxes.indices {
            for j in boxes.indices where i < j && overlap(boxes[i].1, boxes[j].1) {
                found.append("nodes \(boxes[i].0.value) and \(boxes[j].0.value) of one tree overlap")
            }
        }
    }
    return found
}

/// Counts of the situations the layout rules are checked against.
struct LayoutEvents {
    var mapsUsingBothSides = 0
    var balancedMapsNotSplitInHalf = 0
    var balancedMapsSplitByATie = 0
    var unbalancedMapsUsingBothSides = 0
    var logicRightRootsWithChildren = 0
    var freeNodesGrowingLeft = 0
    var orgChartRootsWithChildren = 0
    var pinnedNodesGrowingLeft = 0
    var pinnedNodesGrowingRight = 0
    var pinnedNodesGrowingDown = 0
    var ownLayoutsBelowARoot = 0
    var mapLayoutsIgnoredBelowARoot = 0
    var foldedNodesHidingChildren = 0
    var nodesThreeStepsFromTheirRoot = 0
    var siblingPairsOnAMapsLeft = 0
    var siblingPairsInARow = 0
    var otherSiblingPairs = 0
    var treesMovedUp = 0
    var treesMovedDown = 0
    var treesMovedClearOfACenterTitle = 0
    var treesMovedClearOfAFoldBadge = 0
    var foldBadgesAcrossTheirSiblings = 0
}

/// How a node lays out the targets stacked around it.
private enum ExpectedLayout: Equatable {
    case map(MapBalance)
    case one(Growth)

    var layout: Layout {
        switch self {
        case .map(let balance): .map(balance)
        case .one(.right): .logicRight
        case .one(.left): .logicLeft
        case .one(.down): .orgChart
        }
    }
}

private func growth(of layout: Layout?) -> Growth? {
    switch layout {
    case .logicRight?: .right
    case .logicLeft?: .left
    case .orgChart?: .down
    case .map?, nil: nil
    }
}

/// The layout each node uses, written from docs/kararlar.md, "Yerleşim", rather than
/// read from the layout.
private struct LayoutOracle {
    let map: MindMap
    let places: [NodeID: CGPoint]
    private var known: [NodeID: ExpectedLayout] = [:]

    init(map: MindMap, places: [NodeID: CGPoint]) {
        self.map = map
        self.places = places
    }

    mutating func layout(of id: NodeID) -> ExpectedLayout {
        if let layout = known[id] {
            return layout
        }
        let node = map.nodes[id]!
        let result: ExpectedLayout
        if let own = own(id) {
            result = .one(own)
        } else if let inherited = inherited(id) {
            result = .one(inherited)
        } else if case .map(let balance)? = node.ownLayout {
            result = .map(balance)
        } else {
            result = node.isCenter ? .map(.balanced) : .one(.right)
        }
        known[id] = result
        return result
    }

    /// The layout a node chose, unless it chose the map and has a source: only a center
    /// or a free node can be a map.
    func own(_ id: NodeID) -> Growth? {
        growth(of: map.nodes[id]!.ownLayout)
    }

    /// What a node with a visible source grows by when it chose nothing: below an
    /// org-chart source, otherwise away from the source. Nil without a visible source.
    mutating func inherited(_ id: NodeID) -> Growth? {
        guard let source = map.structuralSources(of: id).first(where: { places[$0] != nil }) else { return nil }
        let stacked = map.nodes[id]!.position == nil
        switch layout(of: source) {
        case .one(.down): return .down
        case .one(let growth) where stacked: return growth
        default: return places[id]!.x < places[source]!.x ? .left : .right
        }
    }
}

/// XMind's balanced map as Xmind.app 26.05 writes it in renderer/1857.js, its loop kept
/// and its names spelled out. The boundary groups are left out, because Mindy has
/// none, and the 180 is XMind's `pC`.
private func xmindRightCount(heights: [CGFloat], gap: CGFloat, tieGoesRight: Bool = true) -> Int {
    if heights.count < 1 { return 0 }
    if heights.count == 1 { return 1 }
    var next = 0
    var last = heights.count
    var current = next
    var right: CGFloat = 0
    var left: CGFloat = 0
    var rightCount = 0
    while next < last {
        let height = heights[current]
        if current == last {
            if left > 0 { left += gap }
            left += height
        } else {
            if right > 0 { right += gap }
            right += height
            rightCount += 1
        }
        // Measured titles make heights that the sum and the union of boxes round apart.
        let isTie = abs(right - left) <= 0.000_001
        if isTie ? !tieGoesRight : right > left {
            last -= 1
            current = last
        } else {
            next += 1
            current = next
        }
    }
    let short = 180 * (log(CGFloat(heights.count)) + 1)
    return heights[0] < short && heights[1] < short ? max(rightCount, 2) : rightCount
}

private func branchHeight(of id: NodeID, _ map: MindMap, sizes: [NodeID: CGSize], places: [NodeID: CGPoint]) -> CGFloat {
    var bounds = CGRect.null
    var pending = [id]
    while let next = pending.popLast() {
        bounds = bounds.union(box(at: places[next]!, size: sizes[next]!))
        pending += map.structuralTargets(of: next).filter { map.nodes[$0]!.position == nil && places[$0] != nil }
    }
    return bounds.height
}

/// A tree drawn away from its `position` moved only up or down, and only because at its
/// position the rectangle around it would overlap a frame of another tree. It moved no
/// further than past every other tree and its own height, with the gap.
private func brokenTreeMoves(_ map: MindMap, sizes: [NodeID: CGSize], _ arrangement: Arrangement, _ events: inout LayoutEvents) -> [String] {
    let places = arrangement.places
    let roots = treeRoots(map, places: places)
    var frames: [NodeID: [(kind: String, frame: CGRect)]] = [:]
    for (id, root) in roots {
        frames[root, default: []].append(("box", box(at: places[id]!, size: sizes[id]!)))
        if let title = arrangement.centerTitles[id] { frames[root]!.append(("title", title)) }
        if let badge = arrangement.foldBadges[id] { frames[root]!.append(("badge", badge.frame)) }
    }
    var broken: [String] = []
    for (root, own) in frames {
        let position = map.nodes[root]!.position!
        let shift = places[root]!.y - position.y
        if places[root]!.x != position.x {
            broken.append("node \(root.value) is drawn at x \(places[root]!.x) instead of its position's \(position.x)")
        }
        guard shift != 0 else { continue }
        if shift < 0 { events.treesMovedUp += 1 } else { events.treesMovedDown += 1 }
        let others = frames.filter { $0.key != root }.values.flatMap { $0 }
        let bounds = own.reduce(CGRect.null) { $0.union($1.frame) }
        let overlapping = others.filter { overlap(bounds.offsetBy(dx: 0, dy: -shift), $0.frame) }.map(\.kind)
        if overlapping.isEmpty {
            broken.append("the tree of node \(root.value) moved \(shift) but would overlap nothing at its position")
        }
        if overlapping.contains("title") { events.treesMovedClearOfACenterTitle += 1 }
        if overlapping.contains("badge") { events.treesMovedClearOfAFoldBadge += 1 }
        let span = others.reduce(CGRect.null) { $0.union($1.frame) }
        if abs(shift) >= span.height + bounds.height + MindMap.treeGap {
            broken.append("the tree of node \(root.value) moved \(shift), past every other tree")
        }
    }
    return broken
}

func brokenLayoutRules(
    _ map: MindMap, sizes: [NodeID: CGSize], centerTitleSizes: [NodeID: CGSize] = [:], _ events: inout LayoutEvents
) -> [String] {
    let arrangement = map.arrangement(sizes: sizes, centerTitleSizes: centerTitleSizes)
    let places = arrangement.places
    let hidden = map.hiddenNodes()
    let visible = Set(map.nodes.keys).subtracting(hidden)
    var broken: [String] = []
    if Set(places.keys) != visible {
        return ["places cover \(places.keys.map(\.value).sorted()) but the visible nodes are \(visible.map(\.value).sorted())"]
    }
    broken += brokenTreeMoves(map, sizes: sizes, arrangement, &events)
    broken += overlapsInsideATree(map, sizes: sizes, places: places)

    let themes = map.resolvedThemes()
    let levels = map.levels()
    var oracle = LayoutOracle(map: map, places: places)
    for id in visible {
        let expected = oracle.layout(of: id).layout
        let actual = map.layout(of: id, places: places)
        if actual != expected {
            broken.append("node \(id.value) lays out as \(actual) instead of \(expected)")
        }
    }
    let downward = Set(visible.filter { oracle.layout(of: $0) == .one(.down) })
    if arrangement.downward != downward {
        broken.append("the nodes growing downward are \(arrangement.downward.map(\.value).sorted()), not \(downward.map(\.value).sorted())")
    }

    for parent in visible where !map.nodes[parent]!.isFolded {
        let children = map.structuralTargets(of: parent).filter { map.nodes[$0]!.position == nil }
        guard !children.isEmpty else { continue }
        let parentNode = map.nodes[parent]!
        let parentBox = box(at: places[parent]!, size: sizes[parent]!)
        var expected: [Growth]
        var isMap = false
        switch oracle.layout(of: parent) {
        case .map(let balance):
            isMap = true
            let rightCount: Int
            switch balance {
            case .balanced:
                let heights = children.map { branchHeight(of: $0, map, sizes: sizes, places: places) }
                let gap = map.themes[themes[parent] ?? map.defaultTheme]![levels[parent]!].gapBetweenTargets
                rightCount = xmindRightCount(heights: heights, gap: gap)
                if rightCount != xmindRightCount(heights: heights, gap: gap, tieGoesRight: false) {
                    events.balancedMapsSplitByATie += 1
                }
                if rightCount != (children.count + 1) / 2 { events.balancedMapsNotSplitInHalf += 1 }
            case .unbalanced(let count):
                rightCount = min(count, children.count)
                if 0 < rightCount && rightCount < children.count { events.unbalancedMapsUsingBothSides += 1 }
            }
            expected = children.indices.map { $0 < rightCount ? .right : .left }
            if rightCount < children.count { events.mapsUsingBothSides += 1 }
        case .one(let growth):
            expected = Array(repeating: growth, count: children.count)
            if parentNode.position == nil {
                let grandparent = map.structuralSources(of: parent)[0]
                if map.nodes[grandparent]!.position == nil { events.nodesThreeStepsFromTheirRoot += children.count }
                if case .map? = parentNode.ownLayout { events.mapLayoutsIgnoredBelowARoot += 1 }
                if let own = oracle.own(parent), own != oracle.inherited(parent) { events.ownLayoutsBelowARoot += 1 }
            } else if oracle.inherited(parent) != nil {
                switch growth {
                case .left: events.pinnedNodesGrowingLeft += 1
                case .right: events.pinnedNodesGrowingRight += 1
                case .down: events.pinnedNodesGrowingDown += 1
                }
            } else {
                switch growth {
                case .left: events.freeNodesGrowingLeft += 1
                case .right: events.logicRightRootsWithChildren += 1
                case .down: events.orgChartRootsWithChildren += 1
                }
            }
        }
        for (child, growth) in zip(children, expected) {
            let childBox = box(at: places[child]!, size: sizes[child]!)
            let placed = switch growth {
            case .right: childBox.minX > parentBox.maxX
            case .left: childBox.maxX < parentBox.minX
            case .down: childBox.minY > parentBox.maxY
            }
            if !placed {
                broken.append("node \(child.value) is not \(growth) of node \(parent.value)")
            }
        }
        for (first, second) in zip(children.indices, children.indices.dropFirst()) where expected[first] == expected[second] {
            let (a, b) = (places[children[first]]!, places[children[second]]!)
            let inOrder: Bool
            switch expected[first] {
            case .down:
                inOrder = a.x < b.x
                events.siblingPairsInARow += 1
            case .left where isMap:
                inOrder = b.y < a.y
                events.siblingPairsOnAMapsLeft += 1
            case .left, .right:
                inOrder = a.y < b.y
                events.otherSiblingPairs += 1
            }
            if !inOrder {
                broken.append("nodes \(children[first].value) and \(children[second].value) under \(parent.value) are out of order")
            }
        }
    }
    for id in visible where map.nodes[id]!.isFolded && map.structuralTargets(of: id).contains(where: hidden.contains) {
        events.foldedNodesHidingChildren += 1
    }
    return broken
}

@Suite("Layout")
struct LayoutTests {
    /// The free node's theme puts 40 between it and its targets and 16 between them; its
    /// sub nodes put 20 and 3. With Mindy's own 32 and 10 every place would differ.
    @Test func eachNodeLaysItsTargetsOutWithTheGapsOfItsThemeAndLevel() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let a = map.tab(from: free)
        let b = map.tab(from: free)
        let x = map.tab(from: a)
        let y = map.tab(from: a)
        try map.setOwnTheme(flowThemes[1], of: free)
        let places = map.places(sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) })
        #expect(places == [
            free: .zero,
            a: CGPoint(x: 140, y: -28),
            b: CGPoint(x: 140, y: 49.5),
            x: CGPoint(x: 260, y: -49.5),
            y: CGPoint(x: 260, y: -6.5),
        ])
    }

    /// Layouts are set straight on the node, so a node below a root gets the map too,
    /// which the command turns down.
    @Test func randomMapsAreLaidOutWithoutOverlapsAndEachBranchKeepsItsSideAndOrder() {
        var events = Events()
        var layoutEvents = LayoutEvents()
        for seed in UInt64(1)...100 {
            var rng = SplitMix64(seed: seed)
            var extra = SplitMix64(seed: seed &+ 2_000_000)
            var map = MindMap()
            var sizes: [NodeID: CGSize] = [:]
            var titleSizes: [NodeID: CGSize] = [:]
            for step in 0..<150 {
                try? randomEdit(&map, &rng, &events)
                if extra.below(4) == 0, let id = extra.pick(map.nodes.keys.sorted { $0.value < $1.value }) {
                    let layouts: [Layout?] = [nil, .map(.balanced), .map(.unbalanced(rightCount: Int(extra.below(4)))), .logicRight, .logicLeft, .orgChart]
                    map.nodes[id]!.ownLayout = extra.pick(layouts)!
                }
                if extra.below(4) == 0, let id = extra.pick(map.nodes.keys.sorted { $0.value < $1.value }) {
                    map.nodes[id]!.isFolded.toggle()
                }
                // Sizes on a coarse grid make two sides of a map equally tall often
                // enough to check that a tie goes right.
                for id in map.nodes.keys.sorted(by: { $0.value < $1.value }) where sizes[id] == nil {
                    sizes[id] = CGSize(width: Double(20 + 20 * extra.below(9)), height: Double(10 + 30 * extra.below(8)))
                    titleSizes[id] = CGSize(width: Double(20 + 40 * extra.below(6)), height: Double(12 + 6 * extra.below(2)))
                }
                guard step % 5 == 4 else { continue }
                let centerTitleSizes = titleSizes.filter { map.nodes[$0.key]?.centerTitle != nil }
                var broken = brokenLayoutRules(map, sizes: sizes, centerTitleSizes: centerTitleSizes, &layoutEvents)
                broken += overlapsOnTheCanvas(Canvas(map: map, sizes: sizes, centerTitleSizes: centerTitleSizes))
                guard broken.isEmpty else {
                    Issue.record("seed \(seed), step \(step): \(broken)")
                    return
                }
                // A badge that does not stand where its siblings go is what the
                // layout has to leave room for.
                let arrangement = map.arrangement(sizes: sizes, centerTitleSizes: centerTitleSizes)
                for id in arrangement.foldBadges.keys where map.nodes[id]!.position == nil && !map.siblings(of: id).isEmpty {
                    let source = map.structuralSources(of: id).first { arrangement.places[$0] != nil }!
                    if arrangement.downward.contains(id) != arrangement.downward.contains(source) {
                        layoutEvents.foldBadgesAcrossTheirSiblings += 1
                    }
                }
            }
        }
        #expect(layoutEvents.mapsUsingBothSides > 0)
        #expect(layoutEvents.balancedMapsNotSplitInHalf > 0)
        #expect(layoutEvents.balancedMapsSplitByATie > 0)
        #expect(layoutEvents.unbalancedMapsUsingBothSides > 0)
        #expect(layoutEvents.logicRightRootsWithChildren > 0)
        #expect(layoutEvents.freeNodesGrowingLeft > 0)
        #expect(layoutEvents.orgChartRootsWithChildren > 0)
        #expect(layoutEvents.pinnedNodesGrowingLeft > 0)
        #expect(layoutEvents.pinnedNodesGrowingRight > 0)
        #expect(layoutEvents.pinnedNodesGrowingDown > 0)
        #expect(layoutEvents.ownLayoutsBelowARoot > 0)
        #expect(layoutEvents.mapLayoutsIgnoredBelowARoot > 0)
        #expect(layoutEvents.foldedNodesHidingChildren > 0)
        #expect(layoutEvents.nodesThreeStepsFromTheirRoot > 0)
        #expect(layoutEvents.siblingPairsOnAMapsLeft > 0)
        #expect(layoutEvents.siblingPairsInARow > 0)
        #expect(layoutEvents.otherSiblingPairs > 0)
        #expect(layoutEvents.treesMovedUp > 0)
        #expect(layoutEvents.treesMovedDown > 0)
        #expect(layoutEvents.treesMovedClearOfACenterTitle > 0)
        #expect(layoutEvents.treesMovedClearOfAFoldBadge > 0)
        #expect(layoutEvents.foldBadgesAcrossTheirSiblings > 0)
    }

    private func center(_ map: inout MindMap, layout: Layout? = nil) -> NodeID {
        let id = map.addFreeNode(at: .zero)
        map.markCenter(id, places: [:])
        map.nodes[id]!.ownLayout = layout
        return id
    }

    @Test func childrenStandInTheirOrderWithAlignedEdgesAndTheirBlockCenteredOnTheirSource() throws {
        var map = MindMap()
        let root = center(&map, layout: .logicRight)
        let children = [map.tab(from: root), map.tab(from: root), map.tab(from: root)]
        let sizes = [root: CGSize(width: 100, height: 40), children[0]: CGSize(width: 60, height: 20),
                     children[1]: CGSize(width: 80, height: 30), children[2]: CGSize(width: 50, height: 24)]
        let places = map.places(sizes: sizes)
        let boxes = children.map { box(at: places[$0]!, size: sizes[$0]!) }

        #expect(boxes[0].maxY < boxes[1].minY && boxes[1].maxY < boxes[2].minY)
        #expect(boxes[0].minX == boxes[1].minX && boxes[1].minX == boxes[2].minX)
        #expect(boxes[0].minX > box(at: .zero, size: sizes[root]!).maxX)
        #expect(boxes[1].minY - boxes[0].maxY == boxes[2].minY - boxes[1].maxY)
        #expect((boxes[0].minY + boxes[2].maxY) / 2 == 0)
    }

    @Test func aMapPutsItsFirstHalfOnTheRightFromTheTopAndTheRestOnTheLeftFromTheBottom() {
        var map = MindMap()
        let root = center(&map)
        let children = (0..<5).map { _ in map.tab(from: root) }
        var sizes = Dictionary(uniqueKeysWithValues: children.map { ($0, CGSize(width: 60, height: 20)) })
        sizes[root] = CGSize(width: 100, height: 40)
        let places = map.places(sizes: sizes)

        #expect(children.map { places[$0]!.x > 0 } == [true, true, true, false, false])
        #expect(places[children[0]]!.y < places[children[1]]!.y && places[children[1]]!.y < places[children[2]]!.y)
        #expect(places[children[3]]!.y > places[children[4]]!.y)
    }

    /// Dealt out by hand with XMind's rule, the gap being 10. 500 | 100, 100, 100: the
    /// right stays taller, so the left takes the last three. 400, 400 | 400: after one
    /// on each side the two are as tall, and a tie goes right. 300, 10 | 10, 10, 10: the
    /// right stays taller, but the first two are both shorter than 180 · (ln 5 + 1),
    /// about 470, so both go right.
    @Test(arguments: [
        ([500, 100, 100, 100], [true, false, false, false]),
        ([400, 400, 400], [true, true, false]),
        ([300, 10, 10, 10, 10], [true, true, false, false, false]),
    ] as [([CGFloat], [Bool])])
    func aBalancedMapDealsItsMainNodesOutAsXMindDoes(heights: [CGFloat], onRight: [Bool]) {
        var map = MindMap()
        let root = center(&map)
        let children = heights.map { _ in map.tab(from: root) }
        var sizes = Dictionary(uniqueKeysWithValues: zip(children, heights.map { CGSize(width: 60, height: $0) }))
        sizes[root] = CGSize(width: 100, height: 40)
        let places = map.places(sizes: sizes)
        #expect(children.map { places[$0]!.x > 0 } == onRight)
    }

    /// The center is 100 by 40, every other node 60 by 20, and the split puts a and b on
    /// the right and c on the left. Beside the center, a and c stand 50 + 32 + 30 = 112
    /// from it, and their targets a further 30 + 32 + 30 = 92.
    @Test func aBranchOnTheLeftOfAMapIsTheMirrorOfOneOnTheRight() {
        var map = MindMap()
        let root = center(&map)
        let a = map.tab(from: root)
        map.tab(from: root)
        let c = map.tab(from: root)
        let belowA = map.tab(from: a)
        let belowC = map.tab(from: c)
        var sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        sizes[root] = CGSize(width: 100, height: 40)
        let places = map.places(sizes: sizes)

        #expect([a, belowA].map { places[$0]!.x } == [112, 204])
        #expect([c, belowC].map { places[$0] } == [CGPoint(x: -112, y: 0), CGPoint(x: -204, y: 0)])
    }

    /// The center is 100 wide and its title 300, so a and c stand 150 + 32 + 30 = 212
    /// from it. A title narrower than the center changes nothing: 50 + 32 + 30 = 112.
    @Test(arguments: [(300, 212), (80, 112)] as [(CGFloat, CGFloat)])
    func theNodesBesideACenterStandClearOfATitleWiderThanIt(titleWidth: CGFloat, distance: CGFloat) {
        var map = MindMap()
        let root = center(&map)
        let a = map.tab(from: root)
        map.tab(from: root)
        let c = map.tab(from: root)
        var sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        sizes[root] = CGSize(width: 100, height: 40)
        let places = map.places(sizes: sizes, centerTitleSizes: [root: CGSize(width: titleWidth, height: 18)])
        #expect([a, c].map { places[$0]!.x } == [distance, -distance])
    }

    @Test(arguments: [(0, [false, false, false]), (1, [true, false, false]), (5, [true, true, true])])
    func anUnbalancedMapPutsItsFirstRightCountMainNodesOnTheRight(rightCount: Int, onRight: [Bool]) {
        var map = MindMap()
        let root = center(&map)
        let children = (0..<3).map { _ in map.tab(from: root) }
        map.nodes[root]!.ownLayout = .map(.unbalanced(rightCount: rightCount))
        let sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        let places = map.places(sizes: sizes)
        #expect(children.map { places[$0]!.x > 0 } == onRight)
    }

    /// The root is 100 by 40 and every other node 60 by 20. The first target's two
    /// targets make a row 60 + 10 + 60 wide, so the root's row is 130 + 10 + 60 + 10 + 60
    /// = 270 wide, from x -135, and starts 20 + 32 below the root's middle. The rows
    /// beneath start 10 + 32 below their source's middle.
    @Test func anOrgChartPutsItsTargetsInARowBelowItAndTheirTargetsInRowsBelowThem() {
        var map = MindMap()
        let root = map.addFreeNode(at: .zero)
        map.nodes[root]!.ownLayout = .orgChart
        let children = (0..<3).map { _ in map.tab(from: root) }
        let below = [map.tab(from: children[0]), map.tab(from: children[0])]
        var sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        sizes[root] = CGSize(width: 100, height: 40)
        let arrangement = map.arrangement(sizes: sizes)

        #expect(children.map { arrangement.places[$0] } == [CGPoint(x: -70, y: 62), CGPoint(x: 35, y: 62), CGPoint(x: 105, y: 62)])
        #expect(below.map { arrangement.places[$0] } == [CGPoint(x: -105, y: 114), CGPoint(x: -35, y: 114)])
        #expect(arrangement.downward == Set([root] + children + below))
    }

    @Test func aNodeBelowTheCenterUsesTheLayoutItChoseUnlessItIsTheMap() {
        var map = MindMap()
        let root = center(&map, layout: .logicRight)
        let main = (0..<3).map { _ in map.tab(from: root) }
        let below = main.map { map.tab(from: $0) }
        map.nodes[main[0]]!.ownLayout = .orgChart
        map.nodes[main[1]]!.ownLayout = .logicLeft
        map.nodes[main[2]]!.ownLayout = .map(.balanced)
        var sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        sizes[root] = CGSize(width: 100, height: 40)
        let places = map.places(sizes: sizes)
        let boxes = places.mapValues { box(at: $0, size: CGSize(width: 60, height: 20)) }

        #expect(places[below[0]]!.x == places[main[0]]!.x && boxes[below[0]]!.minY > boxes[main[0]]!.maxY)
        #expect(boxes[below[1]]!.maxX < boxes[main[1]]!.minX && boxes[below[1]]!.minX > 50)
        #expect(boxes[below[2]]!.minX > boxes[main[2]]!.maxX)
        #expect(map.layout(of: main[2], places: places) == .logicRight)
    }

    @Test func aPinnedNodeStaysWhereItWasPinnedAndItsChildrenGrowAwayFromItsSource() {
        var map = MindMap()
        let root = center(&map, layout: .logicRight)
        let pinned = map.tab(from: root)
        let below = [map.tab(from: pinned), map.tab(from: pinned)]
        map.pin(pinned, at: CGPoint(x: -300, y: 50))
        let sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        let places = map.places(sizes: sizes)

        #expect(places[pinned] == CGPoint(x: -300, y: 50))
        #expect(below.allSatisfy { box(at: places[$0]!, size: sizes[$0]!).maxX < -330 })
    }

    /// The left node is freed by deleting its link and the others by leaving the
    /// structure, so both commands are covered; places are read again after each.
    /// The right node keeps the layout it chose. The left node chose the map, which a
    /// node below a root cannot use, so it keeps growing to the side it grew to.
    @Test func aFreedNodeDoesNotMoveAndNeitherDoNodesUnderIt() throws {
        var map = MindMap()
        let root = center(&map)
        let right = map.tab(from: root)
        let pinned = map.tab(from: root)
        let left = map.tab(from: root)
        map.pin(pinned, at: CGPoint(x: -300, y: 200))
        map.nodes[root]!.ownLayout = .map(.unbalanced(rightCount: 1))
        map.nodes[right]!.ownLayout = .logicLeft
        map.nodes[left]!.ownLayout = .map(.balanced)
        let below = [map.tab(from: right), map.tab(from: pinned), map.tab(from: left)]
        let sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        let before = map.places(sizes: sizes)

        var places = before
        let linkTo = { (node: NodeID) in try #require(map.links.first { $0.target == node }).id }
        map.deleteLinks([try linkTo(left)], places: places)
        places = map.places(sizes: sizes)
        for freed in [pinned, right] {
            try map.setStructural(false, link: try linkTo(freed), places: places)
            places = map.places(sizes: sizes)
        }

        #expect(before[left]!.x < before[root]!.x && before[pinned]!.x < before[root]!.x && before[right]!.x > before[root]!.x)
        #expect([right, pinned, left].allSatisfy(map.isFree))
        for node in [right, pinned, left] + below {
            #expect(places[node] == before[node], "node \(node.value)")
        }
    }

    @Test func aNodeFreedFromTwoSourcesAtOnceKeepsGrowingAwayFromTheFirst() throws {
        var map = MindMap()
        let first = map.addFreeNode(at: CGPoint(x: -200, y: 0))
        let second = map.addFreeNode(at: CGPoint(x: 200, y: 0))
        let shared = map.tab(from: first)
        let below = map.tab(from: shared)
        let secondLink = try map.drawLink(from: second, to: shared)
        let sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })
        try map.setStructural(true, link: secondLink, places: map.places(sizes: sizes))
        let before = map.places(sizes: sizes)

        map.deleteLinks(Set(map.links.filter { $0.target == shared }.map(\.id)), places: before)
        let after = map.places(sizes: sizes)

        #expect(before[first]!.x < before[shared]!.x && before[shared]!.x < before[second]!.x)
        #expect(map.isFree(shared) && !map.isFree(below))
        #expect(after[shared] == before[shared])
        #expect(after[below] == before[below])
    }

    /// Every node is 100 by 40. The second node's box would reach from y -10 to 30 or
    /// from -30 to 10 over the first's, -20 to 20, so it moves 5 past the first's edge.
    @Test(arguments: [(10, 45), (-10, -45)] as [(CGFloat, CGFloat)])
    func aFreeNodeOverAnotherIsDrawnClearOfItOnTheSideItsPositionIsOn(positionY: CGFloat, drawnY: CGFloat) {
        var map = MindMap()
        let first = map.addFreeNode(at: .zero)
        let second = map.addFreeNode(at: CGPoint(x: 30, y: positionY))
        let places = map.places(sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) })
        #expect(places == [first: .zero, second: CGPoint(x: 30, y: drawnY)])
        #expect(map.nodes[second]!.position == CGPoint(x: 30, y: positionY))
    }

    /// The free node's box, from y 10 to 50, overlaps the center's, which ends at 20,
    /// so its tree moves down 15. Its target stands 50 + 32 + 50 to its right.
    @Test func aTreeMovesWholeAndTheCenterDoesNotMoveForAFreeNodeMadeBeforeIt() {
        var map = MindMap()
        let free = map.addFreeNode(at: CGPoint(x: 0, y: 30))
        let target = map.tab(from: free)
        let root = center(&map)
        let places = map.places(sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) })
        #expect(places == [root: .zero, free: CGPoint(x: 0, y: 45), target: CGPoint(x: 132, y: 45)])
    }

    /// The center title stands from y -44 to -26 and the free node's box from -70 to
    /// -30, so the free node moves up until its box ends at -49. The fold badge stands
    /// from x 54 to 70 and y -8 to 8; the other free node's box starts at x 60, and
    /// moves down until it starts at y 13.
    @Test func aTreeIsDrawnClearOfCenterTitlesAndFoldBadgesToo() {
        var map = MindMap()
        let root = center(&map)
        try! map.setCenterTitle("Plan", of: root)
        map.tab(from: root)
        map.setFolded(true, node: root)
        let aboveTheTitle = map.addFreeNode(at: CGPoint(x: 0, y: -50))
        let besideTheBadge = map.addFreeNode(at: CGPoint(x: 110, y: 0))
        let places = map.places(
            sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }, centerTitleSizes: [root: CGSize(width: 60, height: 18)]
        )
        #expect(places == [root: .zero, aboveTheTitle: CGPoint(x: 0, y: -69), besideTheBadge: CGPoint(x: 110, y: 33)])
    }

    /// Every node is 100 by 40 and each badge 16 by 16, 4 from its node. Targets stand
    /// 32 from their source and 10 apart. `a` lays out below it and is folded, so its
    /// badge takes 20 of the stack: 60 + 10 + 40 stands from y -55.
    @Test func aFoldBadgeBelowANodeInAStackPushesTheNextSiblingDown() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let a = map.tab(from: free)
        let b = map.tab(from: free)
        map.tab(from: a)
        try map.setOwnLayout(.orgChart, of: a)
        map.setFolded(true, node: a)
        let sizes = map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }
        #expect(map.places(sizes: sizes) == [free: .zero, a: CGPoint(x: 132, y: -35), b: CGPoint(x: 132, y: 35)])
        #expect(overlapsOnTheCanvas(Canvas(map: map, sizes: sizes, centerTitleSizes: [:])) == [])
    }

    /// The free node's targets stand in a row 32 below it, 10 apart. The folded node's
    /// badge takes 20 right of it, in its own logic-right layout or in that of the
    /// branch it ends.
    @Test(arguments: [false, true])
    func aFoldBadgeBesideANodeInARowPushesTheNextColumnRight(atTheEndOfABranch: Bool) throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        try map.setOwnLayout(.orgChart, of: free)
        let a = map.tab(from: free)
        try map.setOwnLayout(.logicRight, of: a)
        let folded = atTheEndOfABranch ? map.tab(from: a) : a
        map.tab(from: folded)
        map.setFolded(true, node: folded)
        let b = map.tab(from: free)
        let sizes = map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }
        // 120 + 10 + 100 wide, or, for the branch, 100 + 32 + 120 + 10 + 100.
        let expected: [NodeID: CGPoint] = atTheEndOfABranch
            ? [free: .zero, a: CGPoint(x: -131, y: 72), folded: CGPoint(x: 1, y: 72), b: CGPoint(x: 131, y: 72)]
            : [free: .zero, a: CGPoint(x: -65, y: 72), b: CGPoint(x: 65, y: 72)]
        #expect(map.places(sizes: sizes) == expected)
        #expect(overlapsOnTheCanvas(Canvas(map: map, sizes: sizes, centerTitleSizes: [:])) == [])
    }

    /// The second node of the row lays out to the left and is folded, so its badge takes
    /// 20 left of it, between it and the first: 100 + 10 + 120 wide, from x -115.
    @Test func aFoldBadgeLeftOfANodeInARowWidensItsColumn() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        try map.setOwnLayout(.orgChart, of: free)
        let a = map.tab(from: free)
        let b = map.tab(from: free)
        try map.setOwnLayout(.logicLeft, of: b)
        map.tab(from: b)
        map.setFolded(true, node: b)
        let sizes = map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }
        #expect(map.places(sizes: sizes) == [free: .zero, a: CGPoint(x: -65, y: 72), b: CGPoint(x: 65, y: 72)])
        #expect(overlapsOnTheCanvas(Canvas(map: map, sizes: sizes, centerTitleSizes: [:])) == [])
    }

    /// The free node is drawn before the pinned one, which moves up clear of it. The
    /// node pinned below two sources is drawn after the node pinned below one, although
    /// its id is lower, and moves down clear of it.
    @Test func freeNodesAreDrawnBeforePinnedNodesAndPinnedNodesAfterTheirSources() {
        var map = MindMap()
        let root = center(&map)
        let pinnedBelowTwo = map.tab(from: root)
        let pinnedBelowOne = map.tab(from: root)
        let pinned = map.tab(from: root)
        map.links.append(Link(id: map.makeLinkID(), source: pinnedBelowOne, target: pinnedBelowTwo, isStructural: true))
        map.pin(pinnedBelowOne, at: CGPoint(x: 300, y: 0))
        map.pin(pinnedBelowTwo, at: CGPoint(x: 300, y: 10))
        map.pin(pinned, at: CGPoint(x: 600, y: 0))
        let free = map.addFreeNode(at: CGPoint(x: 600, y: 10))
        let places = map.places(sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) })
        #expect(places == [
            root: .zero,
            pinnedBelowOne: CGPoint(x: 300, y: 0),
            pinnedBelowTwo: CGPoint(x: 300, y: 45),
            free: CGPoint(x: 600, y: 10),
            pinned: CGPoint(x: 600, y: -35),
        ])
    }

    @Test func aFreeNodeGrowsToItsRightUnlessItChoseTheMapOrLogicLeft() {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let children = [map.tab(from: free), map.tab(from: free), map.tab(from: free)]
        let sizes = Dictionary(uniqueKeysWithValues: map.nodes.keys.map { ($0, CGSize(width: 60, height: 20)) })

        let byDefault = map.places(sizes: sizes)
        map.nodes[free]!.ownLayout = .map(.balanced)
        let asAMap = map.places(sizes: sizes)
        map.nodes[free]!.ownLayout = .logicLeft
        let toTheLeft = map.places(sizes: sizes)

        #expect(children.map { byDefault[$0]!.x > 0 } == [true, true, true])
        #expect(children.map { asAMap[$0]!.x > 0 } == [true, true, false])
        #expect(children.map { toTheLeft[$0]!.x > 0 } == [false, false, false])
    }
}

/// How the Mindy theme sets the text of a node of `level`.
func mindyText(_ level: Level) -> NodeMeasurer.TextStyle {
    let style = Theme.mindy[level]
    return NodeMeasurer.TextStyle(font: style.font, alignment: style.alignment, padding: style.padding)
}

@Suite("Node measurer")
struct NodeMeasurerTests {
    @Test func aLongerTitleIsWider() {
        var measurer = NodeMeasurer()
        #expect(measurer.size(of: "Risk", style: mindyText(.main)).width < measurer.size(of: "Risk review board", style: mindyText(.main)).width)
    }

    @Test func aTitleTooWideForOneLineWrapsOntoSeveralLines() {
        var measurer = NodeMeasurer()
        let word = measurer.size(of: "word", style: mindyText(.sub))
        let long = measurer.size(of: Array(repeating: "word", count: 60).joined(separator: " "), style: mindyText(.sub))
        #expect(long.width < 2 * NodeMeasurer.maxTextWidth)
        #expect(long.height > 2 * word.height)
    }

    @Test func aLineBreakMakesATitleTaller() {
        var measurer = NodeMeasurer()
        #expect(measurer.size(of: "Line one\nLine two", style: mindyText(.main)).height > measurer.size(of: "Line one", style: mindyText(.main)).height)
    }

    @Test func anUntitledNodeIsAsTallAsATitledOne() {
        var measurer = NodeMeasurer()
        let untitled = measurer.size(of: "", style: mindyText(.main))
        #expect(untitled.width > 0)
        #expect(untitled.height == measurer.size(of: "x", style: mindyText(.main)).height)
    }

    @Test func aCenterIsLargerThanASubNodeWithTheSameTitle() {
        var measurer = NodeMeasurer()
        let center = measurer.size(of: "Risk", style: mindyText(.center))
        let sub = measurer.size(of: "Risk", style: mindyText(.sub))
        #expect(center.width > sub.width && center.height > sub.height)
    }

    @Test func aNodeIsMeasuredAgainWhenItsTitleOrLevelChanges() {
        var map = MindMap()
        let id = map.addFreeNode(at: .zero)
        map.setTitle("Risk", of: id)
        var measurer = NodeMeasurer()
        let free = measurer.sizes(of: map)[id]!

        map.setTitle("Risk review board", of: id)
        let retitled = measurer.sizes(of: map)[id]!
        map.markCenter(id, places: [:])
        let centered = measurer.sizes(of: map)[id]!

        #expect(retitled.width > free.width)
        #expect(centered.height > retitled.height)
    }

    @Test func everyNodeIsMeasured() {
        var map = MindMap()
        let root = map.addFreeNode(at: .zero)
        let child = map.tab(from: root)
        map.tab(from: child)
        var measurer = NodeMeasurer()
        #expect(Set(measurer.sizes(of: map).keys) == Set(map.nodes.keys))
    }
}

extension LargestArchiveMapCosts {
@Suite("Layout acceptance")
struct LayoutAcceptanceTests {
    /// Adding a node to the archive map with the most nodes, then giving it a title,
    /// is laid out again within a frame (docs/plan.md, T5).
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func addingANodeToTheLargestArchiveMapIsLaidOutWithinAFrame() throws {
        let largest = try LargestArchiveMapCosts.largestArchiveMap()
        var measurer = NodeMeasurer()
        _ = largest.places(sizes: measurer.sizes(of: largest))
        let center = try #require(largest.nodes.values.first { $0.isCenter }).id
        var durations: [Duration] = []
        for round in 0..<11 {
            var edited = largest
            let added = edited.tab(from: center)
            edited.setTitle("New node \(round)", of: added)
            durations.append(ContinuousClock().measure {
                _ = edited.places(sizes: measurer.sizes(of: edited))
            })
        }
        let median = durations.sorted()[durations.count / 2]
        #expect(median < .milliseconds(16), "\(largest.nodes.count) nodes, median \(median)")
    }
}
}

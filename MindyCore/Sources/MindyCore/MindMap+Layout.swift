import CoreGraphics
import Foundation

enum Growth {
    case right
    case left
    case down
}

extension Layout {
    /// Nil for the map, which grows both ways.
    var growth: Growth? {
        switch self {
        case .map: nil
        case .logicRight: .right
        case .logicLeft: .left
        case .orgChart: .down
        }
    }
}

/// Where the layout put every visible node, center title and fold badge, and which
/// nodes lay their targets out below them.
struct Arrangement {
    var places: [NodeID: CGPoint] = [:]
    var downward: Set<NodeID> = []
    /// The way each folded node that hides something grows. Its badge stands there.
    var badgeGrowths: [NodeID: Growth] = [:]
    var centerTitles: [NodeID: CGRect] = [:]
    var foldBadges: [NodeID: FoldBadge] = [:]
}

extension MindMap {
    /// XMind's balanced map puts both of the first two main nodes on the right when each
    /// is shorter than this times ln(n) + 1, n being the number of main nodes
    /// (Xmind.app 26.05, renderer/1857.js).
    static let shortBranch: CGFloat = 180

    /// What XMind leaves between a floating topic it moves and the topic it moved it
    /// clear of (Xmind.app 26.05, renderer/1857.js, `za`).
    static let treeGap: CGFloat = 5

    /// The center of every visible node's box, with y growing downward. Centers, free
    /// nodes and pinned nodes sit at their `position`, unless that would draw their
    /// tree over another one, and the nodes they give structural links to are laid out
    /// around them.
    public func places(sizes: [NodeID: CGSize], centerTitleSizes: [NodeID: CGSize] = [:]) -> [NodeID: CGPoint] {
        arrangement(sizes: sizes, centerTitleSizes: centerTitleSizes).places
    }

    func arrangement(sizes: [NodeID: CGSize], centerTitleSizes: [NodeID: CGSize] = [:]) -> Arrangement {
        let (sources, targets) = structuralAdjacency()
        let hidden = hiddenNodes(sources: sources, targets: targets)
        // A center title wider than its center would reach the nodes beside the center.
        var spacing = sizes
        for (id, title) in centerTitleSizes where title.width > sizes[id]!.width {
            spacing[id]!.width = title.width
        }
        let folded = nodes.keys.filter { nodes[$0]!.isFolded && !hidden.contains($0) }
        let hiddenCounts = Canvas.hiddenCounts(folded, targets: targets, hidden: hidden)
        var subtrees = SubtreeLayout(
            map: self, sizes: spacing, badgeSizes: hiddenCounts.mapValues(Canvas.badgeSize(hiding:)), sources: sources, targets: targets
        )
        var result = Arrangement(places: Dictionary(minimumCapacity: nodes.count))
        var trees: [LaidOutTree] = []
        for id in topologicalOrder(sources: sources, targets: targets) where !hidden.contains(id) {
            let node = nodes[id]!
            guard let position = node.position else { continue }
            result.places[id] = position
            let first = subtrees.placed.count
            var bounds = Canvas.box(at: position, size: sizes[id]!)
            let children = subtrees.children(of: id)
            let level = level(of: node, sources: sources[id])
            switch rootGrowth(of: id, sources: sources[id, default: []], arrangement: result) {
            case .map(let balance):
                // A map grows both ways, and its badge goes right.
                if hiddenCounts[id] != nil {
                    result.badgeGrowths[id] = .right
                }
                let rightCount = subtrees.rightCount(of: children, under: id, level: level, balance: balance)
                bounds = bounds
                    .union(subtrees.place(Array(children.prefix(rightCount)), of: id, level: level, at: position, growth: .right, into: &result))
                    .union(subtrees.place(Array(children.dropFirst(rightCount).reversed()), of: id, level: level, at: position, growth: .left, into: &result))
            case .one(let growth):
                if hiddenCounts[id] != nil {
                    result.badgeGrowths[id] = growth
                }
                bounds = bounds.union(subtrees.place(children, of: id, level: level, at: position, growth: growth, into: &result))
            }
            trees.append(LaidOutTree(root: id, stacked: first..<subtrees.placed.count, bounds: bounds))
        }
        for (id, size) in centerTitleSizes {
            guard let place = result.places[id] else { continue }
            result.centerTitles[id] = Canvas.centerTitleFrame(above: Canvas.box(at: place, size: sizes[id]!), size: size)
        }
        result.foldBadges = Canvas.foldBadges(hiddenCounts: hiddenCounts, sizes: sizes, arrangement: result)
        if trees.count > 1 {
            separate(trees, stacked: subtrees.placed, sizes: sizes, sources: sources, into: &result)
        }
        return result
    }

    /// A node with a `position`, the range of `SubtreeLayout.placed` the layout stacked
    /// under it, and the rectangle the layout gave them: their boxes and room for the
    /// badges of the folded ones among them. The root's own badge and center title are
    /// not in it.
    private struct LaidOutTree {
        let root: NodeID
        let stacked: Range<Int>
        let bounds: CGRect
    }

    private struct DrawnTree {
        let root: NodeID
        let members: [NodeID]
        let bounds: CGRect
        /// Sorted by their top edge. Made only when a later tree reaches `bounds`.
        var frames: [CGRect]?
        var tallest: CGFloat = 0

        /// A frame whose top is `tallest` or more above `rect` ends above it, so the search
        /// starts below that.
        func frames(overlapping rect: CGRect) -> [CGRect] {
            let frames = frames!
            var low = 0
            var high = frames.count
            while low < high {
                let middle = (low + high) / 2
                if frames[middle].minY <= rect.minY - tallest {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            var found: [CGRect] = []
            for frame in frames[low...] {
                guard frame.minY < rect.maxY else { break }
                if MindMap.overlap(frame, rect) {
                    found.append(frame)
                }
            }
            return found
        }
    }

    /// A tree is a node with a `position` and the nodes the layout stacks under it,
    /// with their center titles and fold badges. Trees are drawn one after another:
    /// centers, then free nodes, then pinned nodes after the trees of their sources,
    /// each group in the order of its ids. When the rectangle around a tree would
    /// overlap a box, center title or fold badge drawn before it, as XMind checks a
    /// floating topic, the tree moves straight up or down, whole, to `treeGap` past
    /// what it overlaps, and again from there until it overlaps nothing. Something it
    /// never overlapped can end up closer than `treeGap`. It moves up when its
    /// `position` is higher than that of the first tree it overlaps, and down
    /// otherwise. Only the drawing moves; `position` stays.
    /// Moving up or down keeps every node on its side of its sources, which
    /// `layout(of:places:)` reads from x.
    private func separate(
        _ trees: [LaidOutTree], stacked: [NodeID], sizes: [NodeID: CGSize], sources: [NodeID: [NodeID]], into result: inout Arrangement
    ) {
        func treeRoot(of id: NodeID) -> NodeID {
            var root = id
            while nodes[root]!.position == nil {
                root = sources[root]![0]
            }
            return root
        }
        var depths: [NodeID: Int] = [:]
        func depth(of root: NodeID) -> Int {
            if let known = depths[root] {
                return known
            }
            let sourceTrees = (sources[root] ?? []).filter { result.places[$0] != nil }.map(treeRoot)
            let found = 1 + (sourceTrees.map(depth).max() ?? -1)
            depths[root] = found
            return found
        }
        let order = trees.map { tree in
            let root = tree.root
            return (key: (nodes[root]!.isCenter ? 0 : sources[root] == nil ? 1 : 2, depth(of: root), root.value), tree: tree)
        }.sorted { $0.key < $1.key }.map(\.tree)

        var badgeBounds: [NodeID: CGRect] = [:]
        for (id, badge) in result.foldBadges {
            badgeBounds[treeRoot(of: id), default: .null] = badgeBounds[treeRoot(of: id), default: .null].union(badge.frame)
        }
        func loadFrames(of tree: inout DrawnTree) {
            guard tree.frames == nil else { return }
            var frames = tree.members.map { Canvas.box(at: result.places[$0]!, size: sizes[$0]!) }
            if let title = result.centerTitles[tree.root] {
                frames.append(title)
            }
            if badgeBounds[tree.root] != nil {
                frames += tree.members.compactMap { result.foldBadges[$0]?.frame }
            }
            tree.tallest = frames.map(\.height).max()!
            tree.frames = frames.sorted { $0.minY < $1.minY }
        }

        var drawn: [DrawnTree] = []
        for tree in order {
            var bounds = tree.bounds.union(badgeBounds[tree.root] ?? .null)
            if let title = result.centerTitles[tree.root] {
                bounds = bounds.union(title)
            }
            var upward: Bool?
            var shift: CGFloat = 0
            while true {
                let moved = bounds.offsetBy(dx: 0, dy: shift)
                var hits: [CGRect] = []
                for index in drawn.indices where Self.overlap(drawn[index].bounds, moved) {
                    loadFrames(of: &drawn[index])
                    let overlapping = drawn[index].frames(overlapping: moved)
                    if upward == nil, !overlapping.isEmpty {
                        upward = nodes[tree.root]!.position!.y < nodes[drawn[index].root]!.position!.y
                    }
                    hits += overlapping
                }
                guard let upward, !hits.isEmpty else { break }
                shift = upward
                    ? hits.map(\.minY).min()! - Self.treeGap - bounds.maxY
                    : hits.map(\.maxY).max()! + Self.treeGap - bounds.minY
            }
            let members = [tree.root] + stacked[tree.stacked]
            if shift != 0 {
                for id in members {
                    result.places[id]!.y += shift
                    result.foldBadges[id]?.frame.origin.y += shift
                }
                result.centerTitles[tree.root] = result.centerTitles[tree.root]?.offsetBy(dx: 0, dy: shift)
            }
            drawn.append(DrawnTree(root: tree.root, members: members, bounds: bounds.offsetBy(dx: 0, dy: shift)))
        }
    }

    /// Rectangles that only touch do not overlap.
    static func overlap(_ a: CGRect, _ b: CGRect) -> Bool {
        a.minX < b.maxX && b.minX < a.maxX && a.minY < b.maxY && b.minY < a.maxY
    }

    /// The layout `id` lays its targets out with. A center or a free node uses its own,
    /// or the map for a center and logic right for a free node. Any other node uses its
    /// own unless that is the map; otherwise it grows below a source that grows
    /// downward, and away from any other source. `places` must hold `id`.
    public func layout(of id: NodeID, places: [NodeID: CGPoint]) -> Layout {
        let node = nodes[id]!
        guard let source = structuralSources(of: id).first(where: { places[$0] != nil }) else {
            return node.ownLayout ?? (node.isCenter ? .map(.balanced) : .logicRight)
        }
        return layout(of: id, under: source, places: places)
    }

    /// Non-nil when `id` lays out as a map, which only a center or a free node does.
    public func mapBalance(of id: NodeID) -> MapBalance? {
        guard structuralSources(of: id).isEmpty, case .map(let balance) = layout(of: id, places: [:]) else { return nil }
        return balance
    }

    func layout(of id: NodeID, under source: NodeID, places: [NodeID: CGPoint]) -> Layout {
        if let own = nodes[id]!.ownLayout, own.growth != nil {
            return own
        }
        if layout(of: source, places: places) == .orgChart {
            return .orgChart
        }
        return places[id]!.x < places[source]!.x ? .logicLeft : .logicRight
    }

    private enum RootGrowth {
        case map(MapBalance)
        case one(Growth)
    }

    /// `layout(of:places:)` for a node with a position, from what the layout has placed so far.
    private func rootGrowth(of id: NodeID, sources: [NodeID], arrangement: Arrangement) -> RootGrowth {
        let node = nodes[id]!
        if let source = sources.first(where: { arrangement.places[$0] != nil }) {
            if let growth = node.ownLayout?.growth {
                return .one(growth)
            }
            if arrangement.downward.contains(source) {
                return .one(.down)
            }
            return .one(node.position!.x < arrangement.places[source]!.x ? .left : .right)
        }
        let layout = node.ownLayout ?? (node.isCenter ? .map(.balanced) : .logicRight)
        if case .map(let balance) = layout {
            return .map(balance)
        }
        return .one(layout.growth!)
    }
}

/// How far a subtree reaches from the middle of its root's box.
private struct Extent {
    var up: CGFloat
    var down: CGFloat
    var left: CGFloat
    var right: CGFloat

    var height: CGFloat { up + down }
    var width: CGFloat { left + right }
    var mirrored: Extent { Extent(up: up, down: down, left: right, right: left) }
}

/// Lays a subtree out in a band as tall as the subtree, or for an org-chart in a
/// column as wide as it. Siblings' bands or columns are laid end to end, so two
/// subtrees never share a row or a column. An org-chart is the side layout turned by
/// a quarter: the gap between a node and its targets, and the gap between siblings,
/// are the same two gaps. Both gaps are those of the node the targets are laid out
/// around. A node this lays out has one source, so its level follows from its
/// source's: main below a center, sub below anything else.
private struct SubtreeLayout {
    struct Gaps: Equatable {
        let toTargets: CGFloat
        let betweenTargets: CGFloat
    }

    let map: MindMap
    let sizes: [NodeID: CGSize]
    let badgeSizes: [NodeID: CGSize]
    let targets: [NodeID: [NodeID]]
    let themes: [NodeID: ThemeID]
    let gapTables: [ThemeID: LevelTable<Gaps>]
    let defaultGaps: LevelTable<Gaps>
    private var extents: [NodeID: KnownExtent] = [:]
    /// Every node this placed, in the order it placed them.
    private(set) var placed: [NodeID] = []

    private struct KnownExtent {
        let inherited: Growth
        let isOwn: Bool
        let extent: Extent
    }

    init(
        map: MindMap, sizes: [NodeID: CGSize], badgeSizes: [NodeID: CGSize], sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]]
    ) {
        self.map = map
        self.sizes = sizes
        self.badgeSizes = badgeSizes
        self.targets = targets
        extents.reserveCapacity(map.nodes.count)
        placed.reserveCapacity(map.nodes.count)
        let tables = map.themes.mapValues { LevelTable($0) { Gaps(toTargets: $0.gapToTargets, betweenTargets: $0.gapBetweenTargets) } }
        let defaultTable = tables[map.defaultTheme]!
        gapTables = tables
        defaultGaps = defaultTable
        themes = tables.values.allSatisfy { $0 == defaultTable } ? [:] : map.resolvedThemes(sources: sources, targets: targets)
    }

    /// From `id` to the targets it lays out, and between those targets.
    private func gaps(of id: NodeID, level: Level) -> Gaps {
        (themes[id].map { gapTables[$0]! } ?? defaultGaps)[level]
    }

    private static func level(below level: Level) -> Level {
        level == .center ? .main : .sub
    }

    /// The targets laid out around `id`. Pinned targets sit at their own position.
    func children(of id: NodeID) -> [NodeID] {
        guard !map.nodes[id]!.isFolded else { return [] }
        return targets[id, default: []].filter { map.nodes[$0]!.position == nil }
    }

    mutating func rightCount(of children: [NodeID], under id: NodeID, level: Level, balance: MapBalance) -> Int {
        switch balance {
        case .unbalanced(let rightCount):
            return min(rightCount, children.count)
        case .balanced:
            let below = Self.level(below: level)
            return Self.balancedRightCount(
                heights: children.map { extent(of: $0, level: below, growth: .right).height }, gap: gaps(of: id, level: level).betweenTargets
            )
        }
    }

    /// XMind's rule: the nodes are dealt out in order, the first from the front to the
    /// right and the rest to whichever side is shorter, a tie going right; the left
    /// side takes them from the back. Both of the first two go right when both are short.
    static func balancedRightCount(heights: [CGFloat], gap: CGFloat) -> Int {
        guard heights.count > 1 else { return heights.count }
        var front = 0
        var back = heights.count
        var right: CGFloat = 0
        var left: CGFloat = 0
        while front < back {
            if right <= left {
                right += (front > 0 ? gap : 0) + heights[front]
                front += 1
            } else {
                back -= 1
                left += (back < heights.count - 1 ? gap : 0) + heights[back]
            }
        }
        let short = MindMap.shortBranch * (log(CGFloat(heights.count)) + 1)
        return heights[0] < short && heights[1] < short ? max(front, 2) : front
    }

    /// Returns the rectangle around the extents of `children`: their boxes, everything
    /// laid out under them, and room for the badges of the folded ones.
    @discardableResult
    mutating func place(
        _ children: [NodeID], of parent: NodeID, level: Level, at place: CGPoint, growth: Growth, into result: inout Arrangement
    ) -> CGRect {
        if growth == .down {
            result.downward.insert(parent)
        }
        guard !children.isEmpty else { return .null }
        let size = sizes[parent]!
        let gaps = gaps(of: parent, level: level)
        let below = Self.level(below: level)
        let childExtents = children.map { extent(of: $0, level: below, growth: growth) }
        switch growth {
        case .right, .left:
            let height = Self.length(childExtents.map { $0.height }, gap: gaps.betweenTargets)
            var width: CGFloat = 0
            var top = place.y - height / 2
            for (child, extent) in zip(children, childExtents) {
                let x = growth == .right
                    ? place.x + size.width / 2 + gaps.toTargets + extent.left
                    : place.x - size.width / 2 - gaps.toTargets - extent.right
                put(child, level: below, at: CGPoint(x: x, y: top + extent.up), growth: growth, into: &result)
                top += extent.height + gaps.betweenTargets
                width = max(width, extent.width)
            }
            let near = size.width / 2 + gaps.toTargets
            return CGRect(x: growth == .right ? place.x + near : place.x - near - width, y: place.y - height / 2, width: width, height: height)
        case .down:
            let width = Self.length(childExtents.map { $0.width }, gap: gaps.betweenTargets)
            var height: CGFloat = 0
            var left = place.x - width / 2
            let top = place.y + size.height / 2 + gaps.toTargets
            for (child, extent) in zip(children, childExtents) {
                put(child, level: below, at: CGPoint(x: left + extent.left, y: top + extent.up), growth: growth, into: &result)
                left += extent.width + gaps.betweenTargets
                height = max(height, extent.height)
            }
            return CGRect(x: place.x - width / 2, y: top, width: width, height: height)
        }
    }

    private mutating func put(_ child: NodeID, level: Level, at place: CGPoint, growth: Growth, into result: inout Arrangement) {
        result.places[child] = place
        placed.append(child)
        let growth = map.nodes[child]!.ownLayout?.growth ?? growth
        if badgeSizes[child] != nil {
            result.badgeGrowths[child] = growth
        }
        self.place(children(of: child), of: child, level: level, at: place, growth: growth, into: &result)
    }

    /// A map's split asks for its main nodes' extents growing right, and those that go
    /// left ask again. A subtree is as wide and as tall whichever side it grows to, so
    /// growing to the other side only mirrors it.
    private mutating func extent(of id: NodeID, level: Level, growth inherited: Growth) -> Extent {
        if let known = extents[id] {
            if known.inherited == inherited || known.isOwn {
                return known.extent
            }
            if known.inherited != .down && inherited != .down {
                return known.extent.mirrored
            }
        }
        let own = map.nodes[id]!.ownLayout?.growth
        let growth = own ?? inherited
        let size = sizes[id]!
        var extent = Extent(up: size.height / 2, down: size.height / 2, left: size.width / 2, right: size.width / 2)
        let children = self.children(of: id)
        if !children.isEmpty {
            let gaps = gaps(of: id, level: level)
            var along = -gaps.betweenTargets
            var across: CGFloat = 0
            for child in children {
                let childExtent = self.extent(of: child, level: Self.level(below: level), growth: growth)
                along += (growth == .down ? childExtent.width : childExtent.height) + gaps.betweenTargets
                across = max(across, growth == .down ? childExtent.height : childExtent.width)
            }
            switch growth {
            case .right, .left:
                extent.up = max(extent.up, along / 2)
                extent.down = max(extent.down, along / 2)
                let reach = size.width / 2 + gaps.toTargets + across
                if growth == .right {
                    extent.right = reach
                } else {
                    extent.left = reach
                }
            case .down:
                extent.left = max(extent.left, along / 2)
                extent.right = max(extent.right, along / 2)
                extent.down = size.height / 2 + gaps.toTargets + across
            }
        }
        // A folded node has no children, and its badge stands where they would.
        if let badge = badgeSizes[id] {
            switch growth {
            case .right, .left:
                let reach = size.width / 2 + Canvas.badgeGap + badge.width
                if growth == .right {
                    extent.right = reach
                } else {
                    extent.left = reach
                }
                extent.up = max(extent.up, badge.height / 2)
                extent.down = max(extent.down, badge.height / 2)
            case .down:
                extent.down = size.height / 2 + Canvas.badgeGap + badge.height
                extent.left = max(extent.left, badge.width / 2)
                extent.right = max(extent.right, badge.width / 2)
            }
        }
        extents[id] = KnownExtent(inherited: inherited, isOwn: own != nil, extent: extent)
        return extent
    }

    /// Lengths laid end to end, with `gap` between each two.
    private static func length(_ lengths: [CGFloat], gap: CGFloat) -> CGFloat {
        lengths.reduce(0, +) + gap * CGFloat(max(lengths.count - 1, 0))
    }
}

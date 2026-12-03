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

/// Where the layout put every visible node, and which nodes lay their targets out
/// below them.
struct Arrangement {
    var places: [NodeID: CGPoint] = [:]
    var downward: Set<NodeID> = []
}

extension MindMap {
    static let horizontalGap: CGFloat = 32
    static let verticalGap: CGFloat = 10
    /// XMind's balanced map puts both of the first two main nodes on the right when each
    /// is shorter than this times ln(n) + 1, n being the number of main nodes
    /// (Xmind.app 26.05, renderer/1857.js).
    static let shortBranch: CGFloat = 180

    /// The center of every visible node's box, with y growing downward. Centers,
    /// free nodes and pinned nodes sit at their `position`, and the nodes they give
    /// structural links to are laid out around them.
    public func places(sizes: [NodeID: CGSize]) -> [NodeID: CGPoint] {
        arrangement(sizes: sizes).places
    }

    func arrangement(sizes: [NodeID: CGSize]) -> Arrangement {
        let (sources, targets) = structuralAdjacency()
        let hidden = hiddenNodes(sources: sources, targets: targets)
        var tree = Tree(map: self, sizes: sizes, targets: targets)
        var result = Arrangement()
        for id in topologicalOrder(sources: sources, targets: targets) where !hidden.contains(id) {
            guard let position = nodes[id]!.position else { continue }
            result.places[id] = position
            let children = tree.children(of: id)
            switch rootGrowth(of: id, sources: sources[id, default: []], arrangement: result) {
            case .map(let balance):
                let rightCount = tree.rightCount(of: children, balance: balance)
                tree.place(Array(children.prefix(rightCount)), of: id, at: position, growth: .right, into: &result)
                tree.place(Array(children.dropFirst(rightCount).reversed()), of: id, at: position, growth: .left, into: &result)
            case .one(let growth):
                tree.place(children, of: id, at: position, growth: growth, into: &result)
            }
        }
        return result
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
/// are the same two gaps.
private struct Tree {
    let map: MindMap
    let sizes: [NodeID: CGSize]
    let targets: [NodeID: [NodeID]]
    private var extents: [NodeID: KnownExtent] = [:]

    private struct KnownExtent {
        let inherited: Growth
        let isOwn: Bool
        let extent: Extent
    }

    init(map: MindMap, sizes: [NodeID: CGSize], targets: [NodeID: [NodeID]]) {
        self.map = map
        self.sizes = sizes
        self.targets = targets
    }

    /// The targets laid out around `id`. Pinned targets sit at their own position.
    func children(of id: NodeID) -> [NodeID] {
        guard !map.nodes[id]!.isFolded else { return [] }
        return targets[id, default: []].filter { map.nodes[$0]!.position == nil }
    }

    mutating func rightCount(of children: [NodeID], balance: MapBalance) -> Int {
        switch balance {
        case .unbalanced(let rightCount):
            min(rightCount, children.count)
        case .balanced:
            Self.balancedRightCount(heights: children.map { extent(of: $0, growth: .right).height })
        }
    }

    /// XMind's rule: the nodes are dealt out in order, the first from the front to the
    /// right and the rest to whichever side is shorter, a tie going right; the left
    /// side takes them from the back. Both of the first two go right when both are short.
    static func balancedRightCount(heights: [CGFloat]) -> Int {
        guard heights.count > 1 else { return heights.count }
        var front = 0
        var back = heights.count
        var right: CGFloat = 0
        var left: CGFloat = 0
        while front < back {
            if right <= left {
                right += (front > 0 ? MindMap.verticalGap : 0) + heights[front]
                front += 1
            } else {
                back -= 1
                left += (back < heights.count - 1 ? MindMap.verticalGap : 0) + heights[back]
            }
        }
        let short = MindMap.shortBranch * (log(CGFloat(heights.count)) + 1)
        return heights[0] < short && heights[1] < short ? max(front, 2) : front
    }

    mutating func place(_ children: [NodeID], of parent: NodeID, at place: CGPoint, growth: Growth, into result: inout Arrangement) {
        if growth == .down {
            result.downward.insert(parent)
        }
        let size = sizes[parent]!
        let childExtents = children.map { extent(of: $0, growth: growth) }
        switch growth {
        case .right, .left:
            var top = place.y - Self.length(childExtents.map { $0.height }) / 2
            for (child, extent) in zip(children, childExtents) {
                let x = growth == .right
                    ? place.x + size.width / 2 + MindMap.horizontalGap + extent.left
                    : place.x - size.width / 2 - MindMap.horizontalGap - extent.right
                put(child, at: CGPoint(x: x, y: top + extent.up), growth: growth, into: &result)
                top += extent.height + MindMap.verticalGap
            }
        case .down:
            var left = place.x - Self.length(childExtents.map { $0.width }) / 2
            let top = place.y + size.height / 2 + MindMap.horizontalGap
            for (child, extent) in zip(children, childExtents) {
                put(child, at: CGPoint(x: left + extent.left, y: top + extent.up), growth: growth, into: &result)
                left += extent.width + MindMap.verticalGap
            }
        }
    }

    private mutating func put(_ child: NodeID, at place: CGPoint, growth: Growth, into result: inout Arrangement) {
        result.places[child] = place
        self.place(children(of: child), of: child, at: place, growth: map.nodes[child]!.ownLayout?.growth ?? growth, into: &result)
    }

    /// A map's split asks for its main nodes' extents growing right, and those that go
    /// left ask again. A subtree is as wide and as tall whichever side it grows to, so
    /// growing to the other side only mirrors it.
    private mutating func extent(of id: NodeID, growth inherited: Growth) -> Extent {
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
            var along = -MindMap.verticalGap
            var across: CGFloat = 0
            for child in children {
                let childExtent = self.extent(of: child, growth: growth)
                along += (growth == .down ? childExtent.width : childExtent.height) + MindMap.verticalGap
                across = max(across, growth == .down ? childExtent.height : childExtent.width)
            }
            switch growth {
            case .right, .left:
                extent.up = max(extent.up, along / 2)
                extent.down = max(extent.down, along / 2)
                let reach = size.width / 2 + MindMap.horizontalGap + across
                if growth == .right {
                    extent.right = reach
                } else {
                    extent.left = reach
                }
            case .down:
                extent.left = max(extent.left, along / 2)
                extent.right = max(extent.right, along / 2)
                extent.down = size.height / 2 + MindMap.horizontalGap + across
            }
        }
        extents[id] = KnownExtent(inherited: inherited, isOwn: own != nil, extent: extent)
        return extent
    }

    /// Lengths laid end to end, with the sibling gap between each two.
    private static func length(_ lengths: [CGFloat]) -> CGFloat {
        lengths.reduce(0, +) + MindMap.verticalGap * CGFloat(max(lengths.count - 1, 0))
    }
}

import CoreGraphics

/// A place in a source node's order that a dragged node can be dropped into, and the
/// line that shows it.
public struct ReorderSlot: Equatable, Sendable {
    public let source: NodeID
    /// The index `MindMap.reorder` takes: the place in the order once the dragged node
    /// is taken out of it.
    public let index: Int
    /// The `rightCount` `MindMap.reorder` takes. Set when `source` is a map and the
    /// drop moves the node to its other side, or the map is unbalanced: the map is
    /// unbalanced after the drop (docs/kararlar.md, "Yerleşim").
    public let rightCount: Int?
    public let lineStart: CGPoint
    public let lineEnd: CGPoint
}

extension Canvas {
    /// How far past the first or the last box of a stack the drop guide is drawn.
    static let guideBeyondStack: CGFloat = 5

    /// The middle of every box, which is what the editing commands take as a node's place.
    public var places: [NodeID: CGPoint] {
        boxes.mapValues { CGPoint(x: $0.midX, y: $0.midY) }
    }

    /// The map once `dragged` is dropped `offset` away from where the drag started, with
    /// the pointer at `point`, and the name of the command that does it.
    ///
    /// One node dropped between the nodes a source stacks takes that place in its order;
    /// anywhere else it is pinned where it was dropped. Several nodes are all pinned the
    /// same `offset` away, except a node the layout places under another dragged node,
    /// which comes along with that node.
    public func drop(_ dragged: Set<NodeID>, offset: CGSize, at point: CGPoint) -> (map: MindMap, actionName: String) {
        var map = map
        if dragged.count == 1, let node = dragged.first, let slot = reorderSlot(for: node, at: point) {
            map.reorder(node, under: slot.source, to: slot.index, rightCount: slot.rightCount)
            return (map, "Reorder")
        }
        for id in dragged where !comesAlong(id, with: dragged) {
            let box = boxes[id]!
            map.pin(id, at: CGPoint(x: box.midX + offset.width, y: box.midY + offset.height))
        }
        return (map, "Move")
    }

    /// Only a node with no `position` of its own is placed by the layout, and such a node
    /// receives exactly one structural link.
    private func comesAlong(_ id: NodeID, with dragged: Set<NodeID>) -> Bool {
        var current = id
        while map.nodes[current]!.position == nil {
            let source = map.structuralSources(of: current)[0]
            if dragged.contains(source) {
                return true
            }
            current = source
        }
        return false
    }

    /// How many of the targets the layout stacks around `id` stand on its right.
    public func rightCount(of id: NodeID) -> Int {
        let middle = boxes[id]!.midX
        return map.structuralTargets(of: id).filter { !map.isPinned($0) && (boxes[$0].map { $0.midX >= middle } ?? false) }.count
    }

    /// The link drawn on top within `tolerance` of `point`. Link texts are drawn over
    /// relationship links, those over structural ones, and a later link over an earlier one.
    public func link(at point: CGPoint, tolerance: CGFloat) -> LinkID? {
        let near = { (curve: Curve?) -> Bool in
            guard let curve else { return false }
            return curve.path.copy(strokingWithWidth: tolerance * 2, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point)
        }
        let links = map.links.reversed()
        return links.first(where: { linkTexts[$0.id]?.contains(point) == true })?.id
            ?? links.first(where: { near(relationshipLinks[$0.id]) })?.id ?? links.first(where: { near(structuralLinks[$0.id]) })?.id
    }

    /// Where dropping `node` at `point` would put it in the order of one of its sources.
    /// The layout stacks the targets it places on each side of their source, or in a
    /// row below an org-chart source, so the slots are the gaps in those stacks and the
    /// two ends of each. A slot reaches from the middle of the box before it to the
    /// middle of the box after it, and an end reaches half a box beyond the last one.
    public func reorderSlot(for node: NodeID, at point: CGPoint) -> ReorderSlot? {
        for source in map.structuralSources(of: node) {
            guard let sourceBox = boxes[source] else { continue }
            let order = map.structuralTargets(of: source).filter { $0 != node }
            let stacked = order.indices.filter { boxes[order[$0]] != nil && !map.isPinned(order[$0]) }
            let onRight = { (index: Int) in boxes[order[index]]!.midX >= sourceBox.midX }
            let axis = Axis(isRow: downward.contains(source))
            let stacks = axis.isRow ? [(stacked, false)] : [(stacked.filter(onRight), false), (stacked.filter { !onRight($0) }, true)]
            let balance = map.mapBalance(of: source)
            for (members, isLeft) in stacks {
                let sorted = members.sorted { axis.lead(boxes[order[$0]]!) < axis.lead(boxes[order[$1]]!) }
                let upward = isLeft && balance != nil
                guard let found = slot(in: sorted, of: order, along: axis, upward: upward, at: point) else { continue }
                var rightCount: Int?
                if let balance, let nodeBox = boxes[node] {
                    let movesAcross = (nodeBox.midX >= sourceBox.midX) == isLeft
                    if balance != .balanced || movesAcross {
                        rightCount = stacked.filter(onRight).count + (isLeft ? 0 : 1)
                    }
                }
                return ReorderSlot(source: source, index: found.index, rightCount: rightCount, lineStart: found.lineStart, lineEnd: found.lineEnd)
            }
        }
        return nil
    }

    private struct Slot {
        let index: Int
        let lineStart: CGPoint
        let lineEnd: CGPoint
    }

    /// `stack` holds indices into `order`, sorted along `axis`. On a map's left side the
    /// order runs `upward`, against the axis.
    private func slot(in stack: [Int], of order: [NodeID], along axis: Axis, upward: Bool, at point: CGPoint) -> Slot? {
        guard let first = stack.first, let last = stack.last else { return nil }
        let forward = !upward
        var slots: [(before: Int?, after: Int?, index: Int)] = [(nil, first, forward ? first : first + 1)]
        for (earlier, later) in zip(stack, stack.dropFirst()) {
            slots.append((earlier, later, max(earlier, later)))
        }
        slots.append((last, nil, forward ? last + 1 : last))
        for slot in slots {
            let before = slot.before.map { boxes[order[$0]]! }
            let after = slot.after.map { boxes[order[$0]]! }
            let span = [before, after].compactMap { $0 }.reduce(CGRect.null) { $0.union($1) }
            let zoneStart = before.map(axis.middle) ?? axis.lead(after!) - axis.length(after!) / 2
            let zoneEnd = after.map(axis.middle) ?? axis.trail(before!) + axis.length(before!) / 2
            let along = axis.along(point)
            let across = axis.across(point)
            guard along >= zoneStart, along < zoneEnd, across >= axis.acrossStart(span), across <= axis.acrossEnd(span) else { continue }
            let line: CGFloat = switch (before, after) {
            case let (before?, after?): (axis.trail(before) + axis.lead(after)) / 2
            case let (nil, after?): axis.lead(after) - Self.guideBeyondStack
            case let (before?, nil): axis.trail(before) + Self.guideBeyondStack
            case (nil, nil): preconditionFailure("A slot has a box on at least one side")
            }
            return Slot(index: slot.index, lineStart: axis.point(along: line, across: axis.acrossStart(span)),
                        lineEnd: axis.point(along: line, across: axis.acrossEnd(span)))
        }
        return nil
    }
}

/// A stack runs down a column, or along a row for an org-chart's targets.
private struct Axis {
    let isRow: Bool

    func lead(_ box: CGRect) -> CGFloat { isRow ? box.minX : box.minY }
    func trail(_ box: CGRect) -> CGFloat { isRow ? box.maxX : box.maxY }
    func middle(_ box: CGRect) -> CGFloat { isRow ? box.midX : box.midY }
    func length(_ box: CGRect) -> CGFloat { isRow ? box.width : box.height }
    func acrossStart(_ box: CGRect) -> CGFloat { isRow ? box.minY : box.minX }
    func acrossEnd(_ box: CGRect) -> CGFloat { isRow ? box.maxY : box.maxX }
    func along(_ point: CGPoint) -> CGFloat { isRow ? point.x : point.y }
    func across(_ point: CGPoint) -> CGFloat { isRow ? point.y : point.x }
    func point(along: CGFloat, across: CGFloat) -> CGPoint {
        isRow ? CGPoint(x: along, y: across) : CGPoint(x: across, y: along)
    }
}

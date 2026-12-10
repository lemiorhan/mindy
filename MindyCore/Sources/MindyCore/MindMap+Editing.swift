import CoreGraphics

/// Commands that may have to pin a node nobody dragged take `places`: where each
/// node is on screen right now. The model has no layout of its own.
///
/// In an unbalanced map no main node changes side unless it is dragged there
/// (docs/kararlar.md, "Yerleşim"), so every command that adds a node to a map's stack
/// or takes one out of it counts the map's right side again. So does `reorder`, unless
/// its caller passes the right side the drag ends with.
extension MindMap {
    @discardableResult
    public mutating func addFreeNode(at place: CGPoint) -> NodeID {
        makeNode(position: place)
    }

    @discardableResult
    public mutating func tab(from selected: NodeID) -> NodeID {
        precondition(nodes[selected] != nil, "No node \(selected.value)")
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        let child = makeNode()
        links.append(Link(id: makeLinkID(), source: selected, target: child, isStructural: true))
        return child
    }

    /// `placeIfPinned` is used only when the selected node receives several
    /// structural links, because the new node then receives several too.
    @discardableResult
    public mutating func enter(from selected: NodeID, placeIfPinned: CGPoint) -> NodeID {
        let incoming = links.indices.filter { links[$0].isStructural && links[$0].target == selected }
        guard !incoming.isEmpty else { return tab(from: selected) }
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        let sibling = makeNode(position: incoming.count > 1 ? placeIfPinned : nil)
        for index in incoming.reversed() {
            let link = Link(id: makeLinkID(), source: links[index].source, target: sibling, isStructural: true)
            links.insert(link, at: index + 1)
        }
        return sibling
    }

    @discardableResult
    public mutating func drawLink(from source: NodeID, to target: NodeID) throws(EditRejection) -> LinkID {
        precondition(nodes[source] != nil && nodes[target] != nil, "No node \(source.value) or \(target.value)")
        guard source != target else { throw .selfLink }
        let id = makeLinkID()
        links.append(Link(id: id, source: source, target: target, isStructural: false))
        return id
    }

    public mutating func setStructural(_ isStructural: Bool, link id: LinkID, places: [NodeID: CGPoint]) throws(EditRejection) {
        let index = linkIndex(id)
        guard links[index].isStructural != isStructural else { return }
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        if isStructural {
            try joinStructure(linkAt: index, places: places)
        } else {
            links[index].isStructural = false
            freeInPlace(links[index].target, from: links[index].source, places: places)
        }
    }

    public mutating func markCenter(_ id: NodeID, places: [NodeID: CGPoint]) {
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        let incoming = links.indices.filter { links[$0].isStructural && links[$0].target == id }
        for index in incoming {
            links[index].isStructural = false
        }
        if !incoming.isEmpty {
            keepInPlaceIfFreed(id, places: places)
        }
        nodes[id]!.isCenter = true
    }

    public mutating func unmarkCenter(_ id: NodeID) {
        guard nodes[id]!.isCenter else { return }
        nodes[id]!.isCenter = false
        nodes[id]!.centerTitle = nil
        nodes[id]!.ownTheme = nil
        dropUnusedThemes()
    }

    public mutating func setFolded(_ isFolded: Bool, node id: NodeID) {
        nodes[id]!.isFolded = isFolded
    }

    public mutating func deleteNodes(_ ids: Set<NodeID>) {
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        let deleted = deletionSet(of: ids)
        links.removeAll { deleted.contains($0.source) || deleted.contains($0.target) }
        for id in deleted {
            nodes[id] = nil
        }
        dropUnusedThemes()
    }

    public mutating func deleteLinks(_ ids: Set<LinkID>, places: [NodeID: CGPoint]) {
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        let removed = links.filter { ids.contains($0.id) && $0.isStructural }
        links.removeAll { ids.contains($0.id) }
        var freed: Set<NodeID> = []
        for link in removed where freed.insert(link.target).inserted {
            freeInPlace(link.target, from: link.source, places: places)
        }
    }

    public mutating func pin(_ id: NodeID, at place: CGPoint) {
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        nodes[id]!.position = place
    }

    public mutating func unpin(_ ids: Set<NodeID>) {
        let sides = unbalancedMaps()
        defer { keepSides(sides) }
        release(ids)
    }

    /// `rightCount`, when given, makes `source` an unbalanced map with that many nodes on
    /// its right: the caller knows which side the node was dropped on, and which side
    /// the others stand on. Without it the others keep their sides, and the node joins
    /// the side of the node before it, as an added node does.
    public mutating func reorder(_ id: NodeID, under source: NodeID, to newIndex: Int, rightCount: Int? = nil) {
        var sides = unbalancedMaps()
        if let old = sides[source] {
            let wasRight = old.stack.prefix(old.rightCount).contains(id)
            sides[source] = MapSides(stack: old.stack.filter { $0 != id }, rightCount: old.rightCount - (wasRight ? 1 : 0))
        }
        defer {
            if rightCount == nil {
                keepSides(sides)
            }
        }
        let order = links.indices.filter { links[$0].isStructural && links[$0].source == source }
        guard let current = order.first(where: { links[$0].target == id }) else {
            preconditionFailure("Node \(id.value) receives no structural link from \(source.value)")
        }
        precondition(order.indices.contains(newIndex), "Index \(newIndex) is outside the order")
        let link = links.remove(at: current)
        let rest = links.indices.filter { links[$0].isStructural && links[$0].source == source }
        let insertion = newIndex < rest.count ? rest[newIndex] : (rest.last.map { $0 + 1 } ?? current)
        links.insert(link, at: insertion)
        release([id])
        if let rightCount {
            nodes[source]!.ownLayout = .map(.unbalanced(rightCount: rightCount))
        }
    }

    public mutating func setOwnLayout(_ layout: Layout?, of id: NodeID) throws(EditRejection) {
        if case .map? = layout, !structuralSources(of: id).isEmpty {
            throw .mapLayoutNeedsCenterOrFreeNode
        }
        nodes[id]!.ownLayout = layout
    }

    /// The whole title takes the node's format.
    public mutating func setTitle(_ title: String, of id: NodeID) {
        nodes[id]!.title = title
        nodes[id]!.titleRuns = []
    }

    public mutating func setTitle(_ runs: [TitleRun], of id: NodeID) {
        nodes[id]!.title = runs.map(\.text).joined()
        nodes[id]!.titleRuns = TitleRun.normalized(runs)
    }

    public mutating func setImage(_ image: NodeImage?, of id: NodeID) {
        nodes[id]!.image = image
    }

    /// An empty address removes it.
    public mutating func setWebAddress(_ address: String?, of id: NodeID) {
        nodes[id]!.webAddress = address?.isEmpty == false ? address : nil
    }

    /// An empty note removes it.
    public mutating func setNote(_ note: String?, of id: NodeID) {
        nodes[id]!.note = note?.isEmpty == false ? note : nil
    }

    /// A node has at most one marker of a family, so the marker replaces the node's
    /// marker of its family. Adding the marker the node has removes it.
    public mutating func toggleMarker(_ marker: Marker, of id: NodeID) {
        let had = nodes[id]!.markers.contains(marker)
        nodes[id]!.markers.removeAll { $0.family == marker.family }
        if !had {
            nodes[id]!.markers.append(marker)
        }
    }

    public mutating func setStyle(_ style: NodeStyle, of id: NodeID) {
        nodes[id]!.style = style
    }

    /// Nil gives the node the color its theme gives it.
    public mutating func setColor(_ color: RGBAColor?, of id: NodeID) {
        nodes[id]!.color = color
    }

    public mutating func setBackground(_ color: RGBAColor?) {
        background = color
    }

    public mutating func setMainNodesUsePalette(_ value: Bool?) {
        mainNodesUsePalette = value
    }

    /// Replaces the map's copy of a theme it uses.
    public mutating func updateTheme(_ theme: Theme) {
        precondition(themes[theme.id] != nil, "The map does not use theme \(theme.id.value)")
        themes[theme.id] = theme
    }

    /// The map keeps a copy of the theme, replacing any copy with the same id.
    public mutating func setDefaultTheme(_ theme: Theme) {
        themes[theme.id] = theme
        defaultTheme = theme.id
        dropUnusedThemes()
    }

    public mutating func setStyle(_ style: LinkStyle, ofLink id: LinkID) {
        links[linkIndex(id)].style = style
    }

    /// An empty text removes it.
    public mutating func setText(_ text: String?, ofLink id: LinkID) throws(EditRejection) {
        let index = linkIndex(id)
        guard !links[index].isStructural else { throw .textNeedsRelationshipLink }
        links[index].text = text?.isEmpty == false ? text : nil
    }

    public mutating func setCenterTitle(_ title: String?, of id: NodeID) throws(EditRejection) {
        guard nodes[id]!.isCenter else { throw .centerTitleNeedsCenter }
        nodes[id]!.centerTitle = title
    }

    /// The map keeps a copy of the theme, replacing any copy with the same id.
    public mutating func setOwnTheme(_ theme: Theme?, of id: NodeID) throws(EditRejection) {
        guard structuralSources(of: id).isEmpty else { throw .ownThemeNeedsCenterOrFreeNode }
        if let theme {
            themes[theme.id] = theme
        }
        nodes[id]!.ownTheme = theme?.id
        dropUnusedThemes()
    }

    /// The map carries a copy of the themes it uses, and of no other.
    mutating func dropUnusedThemes() {
        var used: Set = [defaultTheme]
        for node in nodes.values {
            if let theme = node.ownTheme {
                used.insert(theme)
            }
        }
        if themes.count != used.count {
            themes = themes.filter { used.contains($0.key) }
        }
    }

    private mutating func joinStructure(linkAt index: Int, places: [NodeID: CGPoint]) throws(EditRejection) {
        var link = links[index]
        let duplicate = links.contains { $0.isStructural && $0.source == link.source && $0.target == link.target }
        guard !duplicate else { throw .duplicateStructuralLink }
        guard !structurallyReaches(from: link.target, to: link.source) else { throw .wouldCreateCycle }

        let target = link.target
        if structuralSources(of: target).isEmpty {
            nodes[target]!.position = nil
            nodes[target]!.ownTheme = nil
            nodes[target]!.ownLayout = nil
            if nodes[target]!.isCenter {
                unmarkCenter(target)
            }
            dropUnusedThemes()
        } else if nodes[target]!.position == nil {
            nodes[target]!.position = place(of: target, in: places)
        }
        links.remove(at: index)
        link.isStructural = true
        link.text = nil
        links.append(link)
    }

    /// A freed node keeps growing the way it grew, so the nodes under it stay where
    /// they were.
    private mutating func freeInPlace(_ id: NodeID, from source: NodeID, places: [NodeID: CGPoint]) {
        keepInPlaceIfFreed(id, places: places)
        guard structuralSources(of: id).isEmpty else { return }
        nodes[id]!.ownLayout = layout(of: id, under: source, places: places)
    }

    /// Unpins only nodes that receive exactly one structural link: the layout
    /// cannot place a center, a free node, or a node with several sources.
    private mutating func release(_ ids: Set<NodeID>) {
        for id in ids where structuralSources(of: id).count == 1 {
            nodes[id]!.position = nil
        }
    }

    private struct MapSides {
        let stack: [NodeID]
        let rightCount: Int
    }

    private func unbalancedMaps() -> [NodeID: MapSides] {
        var maps: [NodeID: MapSides] = [:]
        for node in nodes.values {
            guard case .map(.unbalanced(let rightCount)) = node.ownLayout, structuralSources(of: node.id).isEmpty else { continue }
            maps[node.id] = MapSides(stack: stack(of: node.id), rightCount: rightCount)
        }
        return maps
    }

    /// Every node that was in a map's stack keeps its side. A node new to the stack
    /// joins the side of the node before it, or the right when it comes first.
    private mutating func keepSides(_ before: [NodeID: MapSides]) {
        for (id, old) in before {
            guard let node = nodes[id], case .map(.unbalanced) = node.ownLayout, structuralSources(of: id).isEmpty else { continue }
            let stack = stack(of: id)
            guard stack != old.stack else { continue }
            let wasRight = Dictionary(uniqueKeysWithValues: old.stack.enumerated().map { ($1, $0 < old.rightCount) })
            var onRight = true
            var rightCount = 0
            for target in stack {
                onRight = wasRight[target] ?? onRight
                if onRight {
                    rightCount += 1
                }
            }
            nodes[id]!.ownLayout = .map(.unbalanced(rightCount: rightCount))
        }
    }

    /// The targets the layout stacks around `id`, folded or not.
    private func stack(of id: NodeID) -> [NodeID] {
        structuralTargets(of: id).filter { nodes[$0]!.position == nil }
    }

    private mutating func keepInPlaceIfFreed(_ id: NodeID, places: [NodeID: CGPoint]) {
        guard structuralSources(of: id).isEmpty, nodes[id]!.position == nil else { return }
        nodes[id]!.position = place(of: id, in: places)
    }

    private func place(of id: NodeID, in places: [NodeID: CGPoint]) -> CGPoint {
        guard let place = places[id] else {
            preconditionFailure("The caller did not pass the place of node \(id.value)")
        }
        return place
    }

    private func linkIndex(_ id: LinkID) -> Int {
        guard let index = links.firstIndex(where: { $0.id == id }) else {
            preconditionFailure("No link \(id.value)")
        }
        return index
    }

    private func structurallyReaches(from start: NodeID, to goal: NodeID) -> Bool {
        var seen: Set<NodeID> = [start]
        var pending = [start]
        while let id = pending.popLast() {
            if id == goal { return true }
            for target in structuralTargets(of: id) where seen.insert(target).inserted {
                pending.append(target)
            }
        }
        return false
    }

    /// The seeds plus every node whose structural sources are all being deleted:
    /// a node also reachable some other way survives.
    func deletionSet(of seeds: Set<NodeID>) -> Set<NodeID> {
        var sources: [NodeID: [NodeID]] = [:]
        var targets: [NodeID: [NodeID]] = [:]
        for link in links where link.isStructural {
            sources[link.target, default: []].append(link.source)
            targets[link.source, default: []].append(link.target)
        }
        var deleted = seeds
        var pending = Array(seeds)
        while let id = pending.popLast() {
            for target in targets[id, default: []] where !deleted.contains(target) {
                if sources[target, default: []].allSatisfy(deleted.contains) {
                    deleted.insert(target)
                    pending.append(target)
                }
            }
        }
        return deleted
    }
}

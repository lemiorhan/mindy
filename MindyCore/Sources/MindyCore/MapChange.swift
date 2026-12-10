import CoreGraphics

/// A node one change names: a node of the map, or a node an earlier change of the same
/// list made under a label.
public enum NodeRef: Hashable, Sendable {
    case node(NodeID)
    case label(String)
}

/// One change a map tool asks for (docs/kararlar.md, "Claude ve harita").
public enum MapChange: Equatable, Sendable {
    case addNode(under: NodeRef, title: String, label: String?)
    /// Mindy places it: in the middle of an empty map, otherwise beside the trees.
    case addCenterNode(title: String, label: String?)
    case addFreeNode(title: String, label: String?)
    case deleteNodes([NodeRef])
    /// The node takes its structural link from `under` instead, last in its order, and
    /// the nodes under it come along.
    case move(NodeRef, under: NodeRef)
    case reorder(NodeRef, under: NodeRef, to: Int)
    case setTitle(NodeRef, String)
    case setNote(NodeRef, String?)
    case setWebAddress(NodeRef, String?)
    case addMarker(NodeRef, String)
    case removeMarker(NodeRef, String)
    case setFolded(NodeRef, Bool)
    case markCenter(NodeRef)
    case drawLink(from: NodeRef, to: NodeRef, isStructural: Bool, text: String?)
    case setStructural(LinkID, Bool)
    case setText(LinkID, String?)
    case deleteLinks([LinkID])
}

public struct MapChangeRejection: Error, Equatable, Sendable {
    public enum Reason: Error, Equatable, Sendable {
        case edit(EditRejection)
        case unknownNode(NodeID)
        case unknownLink(LinkID)
        case unknownLabel(String)
        case labelUsedTwice(String)
        case unknownMarker(String)
        case notUnder(NodeID, source: NodeID)
        case indexOutOfRange(Int, count: Int)
        case severalSources(NodeID)
        /// `folds` are the folded nodes above it, and opening them all shows it.
        case hidden(NodeID, folds: [NodeID])

        public var message: String {
            switch self {
            case .edit(let rejection):
                rejection.message
            case .unknownNode(let id):
                "There is no node \(id.value)."
            case .unknownLink(let id):
                "There is no link \(id.value)."
            case .unknownLabel(let label):
                "No earlier change made a node labelled \"\(label)\"."
            case .labelUsedTwice(let label):
                "An earlier change already made a node labelled \"\(label)\"."
            case .unknownMarker(let marker):
                "There is no marker \"\(marker)\"."
            case .notUnder(let id, let source):
                "Node \(id.value) does not receive a structural link from node \(source.value)."
            case .indexOutOfRange(let index, let count):
                "Position \(index) is outside the \(count) nodes there, counted from 0."
            case .severalSources(let id):
                "Node \(id.value) receives structural links from several nodes. Delete or draw those links instead."
            case .hidden(let id, let folds):
                "Node \(id.value) is hidden by a fold. Unfold \(Self.nodes(folds)) first."
            }
        }

        private static func nodes(_ ids: [NodeID]) -> String {
            let numbers = ids.map { String($0.value) }
            guard let last = numbers.last, numbers.count > 1 else { return "node \(numbers.joined())" }
            return "nodes \(numbers.dropLast().joined(separator: ", ")) and \(last)"
        }
    }

    /// The refused change's place in the list, counted from 0.
    public let part: Int
    public let reason: Reason

    public var message: String {
        "Change \(part + 1) was refused: \(reason.message) Nothing was changed. Read the map again before trying again."
    }
}

extension MindMap {
    /// Applies every change in order, or none. Each change is checked against the map
    /// the changes before it left, so no command it calls can stop the app. Returns the
    /// labelled nodes that are still in the map.
    @discardableResult
    public mutating func apply(_ changes: [MapChange], measurer: inout NodeMeasurer) throws(MapChangeRejection) -> [String: NodeID] {
        var map = self
        var labels: [String: NodeID] = [:]
        for (index, change) in changes.enumerated() {
            do {
                try map.apply(change, labels: &labels, measurer: &measurer)
            } catch {
                throw MapChangeRejection(part: index, reason: error)
            }
        }
        self = map
        return labels.filter { map.nodes[$0.value] != nil }
    }

    private mutating func apply(
        _ change: MapChange, labels: inout [String: NodeID], measurer: inout NodeMeasurer
    ) throws(MapChangeRejection.Reason) {
        switch change {
        case .addNode(let under, let title, let label):
            let source = try node(under, labels)
            try checkUnused(label, labels)
            let id = tab(from: source)
            setTitle(title, of: id)
            if let label { labels[label] = id }
        case .addCenterNode(let title, let label), .addFreeNode(let title, let label):
            try checkUnused(label, labels)
            let beside = nodes.isEmpty ? nil : Canvas(map: self, measurer: &measurer).bounds
            let id = addFreeNode(at: .zero)
            setTitle(title, of: id)
            if case .addCenterNode = change {
                markCenter(id, places: [:])
            }
            if let beside {
                let size = measurer.sizes(of: self)[id]!
                pin(id, at: CGPoint(x: beside.maxX + Self.sheetGap + size.width / 2, y: beside.minY + size.height / 2))
            }
            if let label { labels[label] = id }
        case .deleteNodes(let refs):
            var ids: Set<NodeID> = []
            for ref in refs {
                ids.insert(try node(ref, labels))
            }
            deleteNodes(ids)
        case .move(let ref, let under):
            let id = try node(ref, labels)
            let source = try node(under, labels)
            let sources = structuralSources(of: id)
            guard sources.count < 2 else { throw .severalSources(id) }
            guard sources != [source] else { return }
            if let old = sources.first {
                try checkVisible([id, old])
                let link = links.first { $0.isStructural && $0.source == old && $0.target == id }!.id
                deleteLinks([link], places: places(measurer: &measurer))
            }
            let link: LinkID
            do {
                link = try drawLink(from: source, to: id)
                try setStructural(true, link: link, places: [:])
            } catch {
                throw .edit(error)
            }
        case .reorder(let ref, let under, let index):
            let id = try node(ref, labels)
            let source = try node(under, labels)
            let order = structuralTargets(of: source)
            guard order.contains(id) else { throw .notUnder(id, source: source) }
            guard order.indices.contains(index) else { throw .indexOutOfRange(index, count: order.count) }
            reorder(id, under: source, to: index)
        case .setTitle(let ref, let title):
            setTitle(title, of: try node(ref, labels))
        case .setNote(let ref, let note):
            setNote(note, of: try node(ref, labels))
        case .setWebAddress(let ref, let address):
            setWebAddress(address, of: try node(ref, labels))
        case .addMarker(let ref, let name), .removeMarker(let ref, let name):
            let id = try node(ref, labels)
            guard let marker = Marker(id: name) else { throw .unknownMarker(name) }
            let wanted = if case .addMarker = change { true } else { false }
            if nodes[id]!.markers.contains(marker) != wanted {
                toggleMarker(marker, of: id)
            }
        case .setFolded(let ref, let isFolded):
            setFolded(isFolded, node: try node(ref, labels))
        case .markCenter(let ref):
            let id = try node(ref, labels)
            var places: [NodeID: CGPoint] = [:]
            if needsPlaceToJoinOrLeave(id) {
                try checkVisible([id])
                places = self.places(measurer: &measurer)
            }
            markCenter(id, places: places)
        case .drawLink(let from, let to, let isStructural, let text):
            let source = try node(from, labels)
            let target = try node(to, labels)
            var places: [NodeID: CGPoint] = [:]
            if isStructural, needsPlaceToJoinOrLeave(target) {
                try checkVisible([target])
                places = self.places(measurer: &measurer)
            }
            do {
                let link = try drawLink(from: source, to: target)
                if isStructural {
                    try setStructural(true, link: link, places: places)
                }
                if let text {
                    try setText(text, ofLink: link)
                }
            } catch {
                throw .edit(error)
            }
        case .setStructural(let id, let isStructural):
            guard let link = link(id) else { throw .unknownLink(id) }
            var places: [NodeID: CGPoint] = [:]
            if isStructural, !link.isStructural, needsPlaceToJoinOrLeave(link.target) {
                try checkVisible([link.target])
                places = self.places(measurer: &measurer)
            } else if !isStructural, link.isStructural, structuralSources(of: link.target) == [link.source] {
                try checkVisible([link.target, link.source])
                places = self.places(measurer: &measurer)
            }
            do {
                try setStructural(isStructural, link: id, places: places)
            } catch {
                throw .edit(error)
            }
        case .setText(let id, let text):
            guard link(id) != nil else { throw .unknownLink(id) }
            do {
                try setText(text, ofLink: id)
            } catch {
                throw .edit(error)
            }
        case .deleteLinks(let ids):
            for id in ids where link(id) == nil {
                throw .unknownLink(id)
            }
            let removed = links.filter { ids.contains($0.id) && $0.isStructural }
            for target in Set(removed.map(\.target)) {
                let removedSources = removed.filter { $0.target == target }.map(\.source)
                if Set(structuralSources(of: target)) == Set(removedSources) {
                    try checkVisible([target] + removedSources)
                }
            }
            deleteLinks(Set(ids), places: removed.isEmpty ? [:] : places(measurer: &measurer))
        }
    }

    private func node(_ ref: NodeRef, _ labels: [String: NodeID]) throws(MapChangeRejection.Reason) -> NodeID {
        let id: NodeID
        switch ref {
        case .node(let node):
            id = node
        case .label(let label):
            guard let labelled = labels[label] else { throw .unknownLabel(label) }
            id = labelled
        }
        guard nodes[id] != nil else { throw .unknownNode(id) }
        return id
    }

    private func checkUnused(_ label: String?, _ labels: [String: NodeID]) throws(MapChangeRejection.Reason) {
        if let label, labels[label] != nil {
            throw .labelUsedTwice(label)
        }
    }

    /// A node that keeps a structural link and has no `position` is pinned where it is
    /// when it joins another source or becomes a center.
    private func needsPlaceToJoinOrLeave(_ id: NodeID) -> Bool {
        !structuralSources(of: id).isEmpty && nodes[id]!.position == nil
    }

    /// The commands take the place of a node they free, and a hidden node has none.
    private func checkVisible(_ ids: [NodeID]) throws(MapChangeRejection.Reason) {
        let hidden = hiddenNodes()
        guard let id = ids.first(where: hidden.contains) else { return }
        var folds: Set<NodeID> = []
        var pending = structuralSources(of: id)
        var seen = Set(pending)
        while let source = pending.popLast() {
            if nodes[source]!.isFolded {
                folds.insert(source)
            }
            for next in structuralSources(of: source) where seen.insert(next).inserted {
                pending.append(next)
            }
        }
        throw .hidden(id, folds: folds.sorted { $0.value < $1.value })
    }

    private func places(measurer: inout NodeMeasurer) -> [NodeID: CGPoint] {
        places(sizes: measurer.sizes(of: self), centerTitleSizes: measurer.centerTitleSizes(of: self))
    }
}

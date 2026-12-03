public enum Level: Sendable {
    case center
    case main
    case sub
    case free
}

public enum FlowColor: Hashable, Sendable {
    case own(RGBAColor)
    /// The node's place in its center's order. The palette of the node's theme turns it into a color.
    case palette(Int)
    case theme
}

public struct ColorFlow: Equatable, Sendable {
    public let nodes: [NodeID: FlowColor]
    public let links: [LinkID: FlowColor]
}

extension MindMap {
    public func isFree(_ id: NodeID) -> Bool {
        structuralSources(of: id).isEmpty && !nodes[id]!.isCenter
    }

    public func isPinned(_ id: NodeID) -> Bool {
        !structuralSources(of: id).isEmpty && nodes[id]!.position != nil
    }

    public func siblings(of id: NodeID) -> Set<NodeID> {
        let sources = Set(structuralSources(of: id))
        guard let first = sources.first else { return [] }
        return Set(structuralTargets(of: first).filter { $0 != id && Set(structuralSources(of: $0)) == sources })
    }

    public func levels() -> [NodeID: Level] {
        let (sources, targets) = structuralAdjacency()
        var distance: [NodeID: Int] = [:]
        var queue = nodes.values.filter(\.isCenter).map(\.id)
        for id in queue {
            distance[id] = 0
        }
        var head = 0
        while head < queue.count {
            let id = queue[head]
            head += 1
            for target in targets[id, default: []] where distance[target] == nil {
                distance[target] = distance[id]! + 1
                queue.append(target)
            }
        }
        return nodes.mapValues { node in
            switch distance[node.id] {
            case 0: .center
            case 1: .main
            case nil where sources[node.id] == nil: .free
            default: .sub
            }
        }
    }

    public func hiddenNodes() -> Set<NodeID> {
        let (sources, targets) = structuralAdjacency()
        return hiddenNodes(sources: sources, targets: targets)
    }

    func hiddenNodes(sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]]) -> Set<NodeID> {
        var visible = Set(nodes.keys.filter { sources[$0] == nil })
        var pending = Array(visible)
        while let id = pending.popLast() {
            guard !nodes[id]!.isFolded else { continue }
            for target in targets[id, default: []] where visible.insert(target).inserted {
                pending.append(target)
            }
        }
        return Set(nodes.keys).subtracting(visible)
    }

    public func colorFlow() -> ColorFlow {
        let (sources, targets) = structuralAdjacency()
        var colors: [NodeID: FlowColor] = [:]
        for id in topologicalOrder(sources: sources, targets: targets) {
            let from = sources[id, default: []]
            if let fill = nodes[id]!.style.fill {
                colors[id] = .own(fill)
            } else if from.count != 1 {
                colors[id] = .theme
            } else if nodes[from[0]]!.isCenter {
                colors[id] = .palette(targets[from[0]]!.firstIndex(of: id)!)
            } else {
                colors[id] = colors[from[0]]!
            }
        }
        var linkColors: [LinkID: FlowColor] = [:]
        for link in links {
            if let color = link.style.color {
                linkColors[link.id] = .own(color)
            } else {
                linkColors[link.id] = link.isStructural ? colors[link.target]! : .theme
            }
        }
        return ColorFlow(nodes: colors, links: linkColors)
    }

    /// Nodes missing from the result use the map's default theme.
    public func resolvedThemes() -> [NodeID: ThemeID] {
        let targets = structuralAdjacency().targets
        var choosers: [NodeID: [ThemeID]] = [:]
        for chooser in nodes.values {
            guard let theme = chooser.ownTheme else { continue }
            var reached: Set = [chooser.id]
            var pending = [chooser.id]
            while let id = pending.popLast() {
                for target in targets[id, default: []] where reached.insert(target).inserted {
                    pending.append(target)
                }
            }
            for id in reached {
                choosers[id, default: []].append(theme)
            }
        }
        return choosers.compactMapValues { Set($0).count == 1 ? $0[0] : nil }
    }

    func structuralAdjacency() -> (sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]]) {
        var sources: [NodeID: [NodeID]] = [:]
        var targets: [NodeID: [NodeID]] = [:]
        for link in links where link.isStructural {
            sources[link.target, default: []].append(link.source)
            targets[link.source, default: []].append(link.target)
        }
        return (sources, targets)
    }

    func topologicalOrder(sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]]) -> [NodeID] {
        var remaining = sources.mapValues(\.count)
        var order = nodes.keys.filter { remaining[$0] == nil }
        var index = 0
        while index < order.count {
            for target in targets[order[index], default: []] {
                remaining[target]! -= 1
                if remaining[target] == 0 {
                    order.append(target)
                }
            }
            index += 1
        }
        return order
    }
}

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
    /// The color the node's theme gives nodes of this level.
    case theme(Level)
    /// The color the theme gives relationship links.
    case relationship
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
        return levels(sources: sources)
    }

    func levels(sources: [NodeID: [NodeID]]) -> [NodeID: Level] {
        nodes.mapValues { level(of: $0, sources: sources[$0.id]) }
    }

    /// A node's sources alone decide its level, because a center receives no structural link.
    func level(of node: Node, sources: [NodeID]?) -> Level {
        if node.isCenter {
            return .center
        }
        guard let sources else { return .free }
        return sources.contains { nodes[$0]!.isCenter } ? .main : .sub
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
        return colorFlow(sources: sources, targets: targets, levels: levels(sources: sources),
                         themes: resolvedThemes(sources: sources, targets: targets))
    }

    func colorFlow(
        sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]], levels: [NodeID: Level], themes: [NodeID: ThemeID]
    ) -> ColorFlow {
        var colors: [NodeID: FlowColor] = [:]
        for id in topologicalOrder(sources: sources, targets: targets) {
            let from = sources[id, default: []]
            let theme = self.theme(of: id, in: themes)
            let level = levels[id]!
            if let color = nodes[id]!.color {
                colors[id] = .own(color)
            } else if from.count == 1, nodes[from[0]]!.isCenter, theme.palette?.colors.isEmpty == false {
                colors[id] = .palette(targets[from[0]]!.firstIndex(of: id)!)
            } else if from.count == 1, theme[level].colorFlows {
                colors[id] = colors[from[0]]!
            } else {
                colors[id] = .theme(level)
            }
        }
        var linkColors: [LinkID: FlowColor] = [:]
        for link in links {
            if let color = link.style.color {
                linkColors[link.id] = .own(color)
            } else {
                linkColors[link.id] = link.isStructural ? colors[link.target]! : .relationship
            }
        }
        return ColorFlow(nodes: colors, links: linkColors)
    }

    /// Only the nodes that use a theme other than the map's default are in the result.
    public func resolvedThemes() -> [NodeID: ThemeID] {
        let (sources, targets) = structuralAdjacency()
        return resolvedThemes(sources: sources, targets: targets)
    }

    /// A node that chose the map's default theme changes the result only where it reaches
    /// a node that a node with another theme reaches too, so only those are followed.
    func resolvedThemes(sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]]) -> [NodeID: ThemeID] {
        var resolved: [NodeID: ThemeID] = [:]
        var mixed: Set<NodeID> = []
        func spread(_ theme: ThemeID, from chooser: NodeID) {
            var reached: Set = [chooser]
            var pending = [chooser]
            while let id = pending.popLast() {
                for target in targets[id, default: []] where reached.insert(target).inserted {
                    pending.append(target)
                }
            }
            for id in reached where !mixed.contains(id) {
                if let other = resolved.updateValue(theme, forKey: id), other != theme {
                    resolved[id] = nil
                    mixed.insert(id)
                }
            }
        }
        var choosingDefault: [NodeID] = []
        for node in nodes.values {
            guard let theme = node.ownTheme else { continue }
            if theme == defaultTheme {
                choosingDefault.append(node.id)
            } else {
                spread(theme, from: node.id)
            }
        }
        var above = Set(resolved.keys)
        var pending = Array(resolved.keys)
        while let id = pending.popLast() {
            for source in sources[id, default: []] where above.insert(source).inserted {
                pending.append(source)
            }
        }
        for chooser in choosingDefault where above.contains(chooser) {
            spread(defaultTheme, from: chooser)
        }
        return resolved.filter { $0.value != defaultTheme }
    }

    /// The theme a node uses, given `resolvedThemes()`.
    func theme(of id: NodeID, in resolved: [NodeID: ThemeID]) -> Theme {
        themes[resolved[id] ?? defaultTheme]!
    }

    func structuralAdjacency() -> (sources: [NodeID: [NodeID]], targets: [NodeID: [NodeID]]) {
        var sources = [NodeID: [NodeID]](minimumCapacity: nodes.count)
        var targets = [NodeID: [NodeID]](minimumCapacity: nodes.count)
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

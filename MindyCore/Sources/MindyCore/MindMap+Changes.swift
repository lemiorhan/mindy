extension MindMap {
    /// The nodes added since `old`, changed, or moved under other nodes, by id. The canvas
    /// marks them after a change of Claude's (docs/kararlar.md, "Claude ve harita").
    public func changedNodes(since old: MindMap) -> [NodeID] {
        let sources = structuralSourcesByTarget()
        let oldSources = old.structuralSourcesByTarget()
        return nodes.values
            .filter { old.nodes[$0.id] != $0 || oldSources[$0.id] != sources[$0.id] }
            .map(\.id)
            .sorted { $0.value < $1.value }
    }

    private func structuralSourcesByTarget() -> [NodeID: Set<NodeID>] {
        var sources: [NodeID: Set<NodeID>] = [:]
        for link in links where link.isStructural {
            sources[link.target, default: []].insert(link.source)
        }
        return sources
    }
}

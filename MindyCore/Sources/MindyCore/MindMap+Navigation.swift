import Foundation

extension MindMap {
    /// Finds the nodes a fold hides too. "isik" finds "Işık".
    public func search(_ query: String) -> [NodeID] {
        let wanted = Self.searchFolded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return nodes.values
            .filter { node in [node.title, node.note ?? ""].contains { Self.searchFolded($0).contains(wanted) } }
            .map(\.id)
            .sorted { $0.value < $1.value }
    }

    /// Outside Turkish, folding keeps "ı" apart from "i". In Turkish, it keeps "I" apart
    /// from "i". Turning "ı" into "i" first and folding outside Turkish joins all four.
    static func searchFolded(_ text: String) -> String {
        text.replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Unfolds every node `id` is reached from through structural links. `id`'s own fold
    /// and the other folds stay.
    public mutating func reveal(_ id: NodeID) {
        guard hiddenNodes().contains(id) else { return }
        var pending = structuralSources(of: id)
        var seen = Set(pending)
        while let source = pending.popLast() {
            nodes[source]!.isFolded = false
            for next in structuralSources(of: source) where seen.insert(next).inserted {
                pending.append(next)
            }
        }
    }

    /// In the order the centers were made, which for an XMind file is its sheets' order.
    public func centerList() -> [(id: NodeID, title: String)] {
        nodes.values
            .filter(\.isCenter)
            .sorted { $0.id.value < $1.id.value }
            .map { ($0.id, $0.centerTitle ?? $0.title) }
    }
}

import Foundation

extension MindMap {
    /// The map as Claude reads it: each node with its id and title, under the node it
    /// receives a structural link from, then the relationship links. A node under several
    /// sources is written out once; under the others it is only named. Text is quoted as
    /// in JSON, so a title of several lines stays on one.
    ///
    /// With `root`, only the nodes under it, and the relationship links that touch them.
    /// Nil when the map has no such node.
    public func outline(under root: NodeID? = nil, selection: Set<NodeID> = [], linkSelection: Set<LinkID> = []) -> String? {
        if let root, nodes[root] == nil {
            return nil
        }
        var outgoing: [NodeID: [Link]] = [:]
        for link in links where link.isStructural {
            outgoing[link.source, default: []].append(link)
        }
        let roots = root.map { [$0] } ?? nodes.keys.filter { structuralSources(of: $0).isEmpty }.sorted { $0.value < $1.value }
        var lines: [String] = []
        var written: Set<NodeID> = []

        func write(_ id: NodeID, via link: Link?, depth: Int) {
            let node = nodes[id]!
            let indent = String(repeating: "  ", count: depth)
            var marks: [String] = []
            if let link {
                marks.append(linkSelection.contains(link.id) ? "link \(link.id.value) selected" : "link \(link.id.value)")
            }
            guard written.insert(id).inserted else {
                lines.append("\(indent)- \(id.value) \(Self.quoted(node.title)) (\((marks + ["shown above"]).joined(separator: ", ")))")
                return
            }
            if node.isCenter {
                marks.append("center")
            } else if isFree(id) {
                marks.append("free")
            }
            if let centerTitle = node.centerTitle {
                marks.append("center title \(Self.quoted(centerTitle))")
            }
            let others = structuralSources(of: id).filter { $0 != link?.source }
            if link != nil, !others.isEmpty {
                marks.append("also under \(others.map { String($0.value) }.joined(separator: ", "))")
            }
            if node.isFolded {
                marks.append("folded")
            }
            if selection.contains(id) {
                marks.append("selected")
            }
            lines.append("\(indent)- \(id.value) \(Self.quoted(node.title))" + (marks.isEmpty ? "" : " (\(marks.joined(separator: ", ")))"))
            if let note = node.note {
                lines.append("\(indent)  note: \(Self.quoted(note))")
            }
            if let address = node.webAddress {
                lines.append("\(indent)  web address: \(Self.quoted(address))")
            }
            if !node.markers.isEmpty {
                lines.append("\(indent)  markers: \(node.markers.map(\.id).joined(separator: ", "))")
            }
            for link in outgoing[id] ?? [] {
                write(link.target, via: link, depth: depth + 1)
            }
        }

        lines.append(roots.isEmpty ? "Nodes: none" : "Nodes:")
        for id in roots {
            write(id, via: nil, depth: 0)
        }
        let relationships = links.filter { !$0.isStructural && (root == nil || written.contains($0.source) || written.contains($0.target)) }
        lines.append("")
        lines.append(relationships.isEmpty ? "Relationship links: none" : "Relationship links:")
        for link in relationships {
            var marks: [String] = []
            if let text = link.text {
                marks.append("text \(Self.quoted(text))")
            }
            if linkSelection.contains(link.id) {
                marks.append("selected")
            }
            lines.append("- \(link.id.value) from \(link.source.value) to \(link.target.value)" + (marks.isEmpty ? "" : " (\(marks.joined(separator: ", ")))"))
        }
        return lines.joined(separator: "\n")
    }

    private static func quoted(_ text: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return String(decoding: try! encoder.encode(text), as: UTF8.self)
    }
}

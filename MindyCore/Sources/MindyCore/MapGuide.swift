import Foundation

/// Claude's guide to building a map (`Mindy/MapGuide.md`), split as Claude gets it: what
/// comes before "## Process" goes with every session, and the rest through `read_guide`,
/// with the section of one map type (docs/kararlar.md, "Harita kuralları").
public struct MapGuide: Sendable {
    public let core: String
    /// The rest up to the map types' sections, and from the section after them on.
    private let before: [String]
    private let after: [String]
    private let types: [(name: String, lines: [String])]

    public var mapTypes: [String] {
        types.map(\.name)
    }

    public init(markdown: String) {
        let lines = markdown.components(separatedBy: "\n")
        let process = lines.firstIndex(of: "## Process") ?? lines.endIndex
        core = lines[..<process].joined(separator: "\n").trimmingCharacters(in: .newlines)
        let rest = Array(lines[process...])
        guard let start = rest.firstIndex(of: "## Map types") else {
            before = rest
            after = []
            types = []
            return
        }
        let end = rest[(start + 1)...].firstIndex { $0.hasPrefix("## ") } ?? rest.endIndex
        let firstType = rest[start..<end].firstIndex { $0.hasPrefix("### ") } ?? end
        before = Array(rest[..<firstType])
        after = Array(rest[end...])
        var types: [(name: String, lines: [String])] = []
        for line in rest[firstType..<end] {
            if line.hasPrefix("### ") {
                types.append((String(line.dropFirst(4)).lowercased(), [line]))
            } else {
                types[types.count - 1].lines.append(line)
            }
        }
        self.types = types
    }

    /// The core, and after it the user's own rules from `MapRules.md`, which win where the
    /// two conflict.
    public func prompt(userRules: String?) -> String {
        guard let rules = userRules?.trimmingCharacters(in: .whitespacesAndNewlines), !rules.isEmpty else {
            return core
        }
        return core + "\n\n## The user's rules (MapRules.md)\n\n" + rules
    }

    /// The guide after the core, with every map type's section, or only `mapType`'s. Nil
    /// for a map type the guide does not have.
    public func detail(mapType: String?) -> String? {
        let sections: [[String]]
        if let mapType {
            guard let type = types.first(where: { $0.name == mapType.lowercased() }) else { return nil }
            sections = [type.lines]
        } else {
            sections = types.map(\.lines)
        }
        return (before + sections.flatMap { $0 } + after).joined(separator: "\n").trimmingCharacters(in: .newlines)
    }
}

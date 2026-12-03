import Foundation
import ZIPFoundation

public enum MindyReadError: Error, Equatable, Sendable {
    case notAZip
    case noMap
    case newerVersion(Int)
    case unreadableMap(String)
    case brokenMap(String)

    public var message: String {
        switch self {
        case .notAZip:
            "This file isn't a Mindy file: it isn't a zip archive."
        case .noMap:
            "This Mindy file has no map.json."
        case .newerVersion(let version):
            "This file was saved in version \(version) of the Mindy format, which this Mindy can't read. Update Mindy to open it."
        case .unreadableMap(let reason):
            "The map.json in this Mindy file can't be read: \(reason)"
        case .brokenMap(let reason):
            "The map in this Mindy file is broken: \(reason)"
        }
    }
}

extension MindMap {
    static let mindyVersion = 1
    static let mindyMapEntry = "map.json"

    public init(mindy data: Data) throws(MindyReadError) {
        let archive: Archive
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw .notAZip
        }
        guard let entry = archive[Self.mindyMapEntry] else { throw .noMap }
        var json = Data()
        let version: Int
        do {
            _ = try archive.extract(entry) { json.append($0) }
            version = try JSONDecoder().decode(MindyVersion.self, from: json).version
        } catch {
            throw .unreadableMap(Self.reason(error))
        }
        guard version <= Self.mindyVersion else { throw .newerVersion(version) }
        let file: MindyFile
        do {
            file = try JSONDecoder().decode(MindyFile.self, from: json)
        } catch {
            throw .unreadableMap(Self.reason(error))
        }
        if let problem = file.nodes.lazy.compactMap(\.shapeProblem).first {
            throw .unreadableMap(problem)
        }
        let nodes = file.nodes.map(\.node)
        let links = file.links.map(\.link)
        if let problem = Self.problem(nodes: nodes, links: links) {
            throw .brokenMap(problem)
        }
        self.init(nodes: nodes, links: links)
    }

    /// A zip holding map.json. Nodes are written in id order, so the same map always
    /// writes the same map.json.
    public func mindyData() throws -> Data {
        let file = MindyFile(
            version: Self.mindyVersion,
            nodes: nodes.values.sorted { $0.id.value < $1.id.value }.map(MindyNode.init),
            links: links.map(MindyLink.init)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        let json = try encoder.encode(file)
        let archive = try Archive(accessMode: .create)
        try archive.addEntry(with: Self.mindyMapEntry, type: .file, uncompressedSize: Int64(json.count), compressionMethod: .deflate) { position, size in
            json.subdata(in: Int(position)..<Int(position) + size)
        }
        return archive.data!
    }

    /// The first rule a read map breaks, if any: the derived rules are defined only on a
    /// map that keeps them.
    private static func problem(nodes: [Node], links: [Link]) -> String? {
        var nodeIDs: Set<NodeID> = []
        for node in nodes where !nodeIDs.insert(node.id).inserted {
            return "two nodes have the id \(node.id.value)."
        }
        var linkIDs: Set<LinkID> = []
        for link in links where !linkIDs.insert(link.id).inserted {
            return "two links have the id \(link.id.value)."
        }
        var sourceCounts: [NodeID: Int] = [:]
        var structuralTargets: [NodeID: [NodeID]] = [:]
        for link in links {
            guard nodeIDs.contains(link.source), nodeIDs.contains(link.target) else {
                return "link \(link.id.value) has an end that isn't in the map."
            }
            guard link.source != link.target else {
                return "link \(link.id.value) goes from a node to itself."
            }
            guard link.isStructural else { continue }
            guard !structuralTargets[link.source, default: []].contains(link.target) else {
                return "two structural links go from node \(link.source.value) to node \(link.target.value)."
            }
            structuralTargets[link.source, default: []].append(link.target)
            sourceCounts[link.target, default: 0] += 1
        }
        for node in nodes {
            let sources = sourceCounts[node.id, default: 0]
            if node.isCenter && sources > 0 {
                return "center node \(node.id.value) receives a structural link."
            }
            if sources == 0 && node.position == nil {
                return "node \(node.id.value) receives no structural link but has no position."
            }
            if sources > 1 && node.position == nil {
                return "node \(node.id.value) receives several structural links but has no position."
            }
            if !node.isCenter && node.centerTitle != nil {
                return "node \(node.id.value) isn't a center but has a center title."
            }
            if sources > 0 && node.ownTheme != nil {
                return "node \(node.id.value) receives a structural link but has its own theme."
            }
        }
        var ready = nodes.map(\.id).filter { sourceCounts[$0] == nil }
        var unvisited = nodes.count
        while let id = ready.popLast() {
            unvisited -= 1
            for target in structuralTargets[id, default: []] {
                sourceCounts[target]! -= 1
                if sourceCounts[target] == 0 { ready.append(target) }
            }
        }
        return unvisited > 0 ? "the structural links form a cycle." : nil
    }
}

private struct MindyVersion: Decodable {
    let version: Int
}

private struct MindyFile: Codable {
    let version: Int
    let nodes: [MindyNode]
    let links: [MindyLink]
}

/// Fields left at their default are not written: no `false`, no `null`.
private struct MindyNode: Codable {
    let id: Int
    let title: String
    let style: MindyNodeStyle?
    let position: MindyPoint?
    let isCenter: Bool?
    let centerTitle: String?
    let ownTheme: String?
    let isFolded: Bool?
    let ownLayout: MindyLayout?
    /// Written only for an unbalanced map.
    let rightCount: Int?

    init(_ node: Node) {
        id = node.id.value
        title = node.title
        style = node.style == NodeStyle() ? nil : MindyNodeStyle(node.style)
        position = node.position.map(MindyPoint.init)
        isCenter = node.isCenter ? true : nil
        centerTitle = node.centerTitle
        ownTheme = node.ownTheme?.name
        isFolded = node.isFolded ? true : nil
        ownLayout = node.ownLayout.map(MindyLayout.init)
        if case .map(.unbalanced(let rightCount)) = node.ownLayout {
            self.rightCount = rightCount
        } else {
            rightCount = nil
        }
    }

    var shapeProblem: String? {
        guard let rightCount else { return nil }
        if ownLayout != .map {
            return "node \(id) has a rightCount but not the map layout."
        }
        return rightCount < 0 ? "node \(id) has a negative rightCount." : nil
    }

    var node: Node {
        var node = Node(id: NodeID(value: id), position: position.map { CGPoint(x: $0.x, y: $0.y) })
        node.title = title
        node.style = style?.style ?? NodeStyle()
        node.isCenter = isCenter ?? false
        node.centerTitle = centerTitle
        node.ownTheme = ownTheme.map(ThemeID.init)
        node.isFolded = isFolded ?? false
        node.ownLayout = ownLayout.map { $0.layout(rightCount: rightCount) }
        return node
    }
}

private struct MindyLink: Codable {
    let id: Int
    let source: Int
    let target: Int
    let isStructural: Bool
    let style: MindyLinkStyle?
    let sourceControlPoint: MindyControlPoint?
    let targetControlPoint: MindyControlPoint?

    init(_ link: Link) {
        id = link.id.value
        source = link.source.value
        target = link.target.value
        isStructural = link.isStructural
        style = link.style == LinkStyle() ? nil : MindyLinkStyle(color: link.style.color.map(MindyColor.init))
        sourceControlPoint = link.sourceControlPoint.map(MindyControlPoint.init)
        targetControlPoint = link.targetControlPoint.map(MindyControlPoint.init)
    }

    var link: Link {
        var link = Link(id: LinkID(value: id), source: NodeID(value: source), target: NodeID(value: target), isStructural: isStructural)
        link.style = LinkStyle(color: style?.color?.color)
        link.sourceControlPoint = sourceControlPoint?.point
        link.targetControlPoint = targetControlPoint?.point
        return link
    }
}

private struct MindyNodeStyle: Codable {
    let fill: MindyColor?
    let text: MindyColor?
    let border: MindyColor?

    init(_ style: NodeStyle) {
        fill = style.fill.map(MindyColor.init)
        text = style.text.map(MindyColor.init)
        border = style.border.map(MindyColor.init)
    }

    var style: NodeStyle {
        NodeStyle(fill: fill?.color, text: text?.color, border: border?.color)
    }
}

private struct MindyLinkStyle: Codable {
    let color: MindyColor?
}

private struct MindyColor: Codable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(_ color: RGBAColor) {
        red = color.red
        green = color.green
        blue = color.blue
        alpha = color.alpha
    }

    var color: RGBAColor {
        RGBAColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

private struct MindyPoint: Codable {
    let x: Double
    let y: Double

    init(_ point: CGPoint) {
        x = point.x
        y = point.y
    }
}

private enum MindyLayout: String, Codable {
    case map, logicRight, logicLeft, orgChart

    init(_ layout: Layout) {
        switch layout {
        case .map: self = .map
        case .logicRight: self = .logicRight
        case .logicLeft: self = .logicLeft
        case .orgChart: self = .orgChart
        }
    }

    func layout(rightCount: Int?) -> Layout {
        switch self {
        case .map: .map(rightCount.map { .unbalanced(rightCount: $0) } ?? .balanced)
        case .logicRight: .logicRight
        case .logicLeft: .logicLeft
        case .orgChart: .orgChart
        }
    }
}

/// `{x, y}` for an offset, `{amount, angle}` for a polar control point.
private struct MindyControlPoint: Codable {
    let point: ControlPoint

    private enum CodingKeys: CodingKey {
        case x, y, amount, angle
    }

    init(_ point: ControlPoint) {
        self.point = point
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        if fields.contains(.x) || fields.contains(.y) {
            point = .offset(CGPoint(x: try fields.decode(Double.self, forKey: .x), y: try fields.decode(Double.self, forKey: .y)))
        } else {
            point = .polar(amount: try fields.decode(Double.self, forKey: .amount), angle: try fields.decode(Double.self, forKey: .angle))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        switch point {
        case .offset(let offset):
            try fields.encode(offset.x, forKey: .x)
            try fields.encode(offset.y, forKey: .y)
        case .polar(let amount, let angle):
            try fields.encode(amount, forKey: .amount)
            try fields.encode(angle, forKey: .angle)
        }
    }
}

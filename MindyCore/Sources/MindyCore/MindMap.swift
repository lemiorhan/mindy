import CoreGraphics

public struct NodeID: Hashable, Sendable {
    public let value: Int
}

public struct LinkID: Hashable, Sendable {
    public let value: Int
}

public struct ThemeID: Hashable, Sendable {
    public let name: String

    public init(_ name: String) {
        self.name = name
    }
}

public struct RGBAColor: Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
}

public struct NodeStyle: Hashable, Sendable {
    public var fill: RGBAColor?
    public var text: RGBAColor?
    public var border: RGBAColor?

    public init(fill: RGBAColor? = nil, text: RGBAColor? = nil, border: RGBAColor? = nil) {
        self.fill = fill
        self.text = text
        self.border = border
    }
}

public struct LinkStyle: Hashable, Sendable {
    public var color: RGBAColor?

    public init(color: RGBAColor? = nil) {
        self.color = color
    }
}

/// Only a center or a free node lays out as a map.
public enum Layout: Equatable, Sendable {
    case map(MapBalance)
    case logicRight
    case logicLeft
    case orgChart
}

public enum MapBalance: Equatable, Sendable {
    /// The layout picks each main node's side.
    case balanced
    /// The first `rightCount` of the targets the layout stacks go on the right.
    case unbalanced(rightCount: Int)
}

public struct Node: Equatable, Sendable {
    public let id: NodeID
    public internal(set) var title = ""
    public internal(set) var style = NodeStyle()
    public internal(set) var position: CGPoint?
    public internal(set) var isCenter = false
    public internal(set) var centerTitle: String?
    public internal(set) var ownTheme: ThemeID?
    public internal(set) var isFolded = false
    public internal(set) var ownLayout: Layout?

    init(id: NodeID, position: CGPoint?) {
        self.id = id
        self.position = position
    }
}

/// Where a relationship link's curve bends near one of its ends, in one of the two
/// forms XMind writes.
public enum ControlPoint: Equatable, Sendable {
    /// An offset from the center of the end's node.
    case offset(CGPoint)
    /// The line from this end to the other end, scaled by `amount` and turned by
    /// `angle` radians, starting from this end.
    case polar(amount: Double, angle: Double)
}

public struct Link: Equatable, Sendable {
    public let id: LinkID
    public let source: NodeID
    public let target: NodeID
    public internal(set) var isStructural: Bool
    public internal(set) var style = LinkStyle()
    public internal(set) var sourceControlPoint: ControlPoint?
    public internal(set) var targetControlPoint: ControlPoint?

    init(id: LinkID, source: NodeID, target: NodeID, isStructural: Bool) {
        self.id = id
        self.source = source
        self.target = target
        self.isStructural = isStructural
    }
}

public struct MindMap: Equatable, Sendable {
    public internal(set) var nodes: [NodeID: Node] = [:]
    /// A node's structural targets are ordered by the position of their links in this array.
    public internal(set) var links: [Link] = []
    private var lastID = 0

    public init() {}

    /// Expects ids that are used once. Ids made later continue after the largest one.
    init(nodes: [Node], links: [Link]) {
        self.nodes = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        self.links = links
        lastID = (nodes.map(\.id.value) + links.map(\.id.value)).max() ?? 0
    }

    mutating func makeNode(position: CGPoint? = nil) -> NodeID {
        lastID += 1
        let id = NodeID(value: lastID)
        nodes[id] = Node(id: id, position: position)
        return id
    }

    mutating func makeLinkID() -> LinkID {
        lastID += 1
        return LinkID(value: lastID)
    }

    public func link(_ id: LinkID) -> Link? {
        links.first { $0.id == id }
    }

    public func structuralSources(of id: NodeID) -> [NodeID] {
        links.filter { $0.isStructural && $0.target == id }.map(\.source)
    }

    public func structuralTargets(of id: NodeID) -> [NodeID] {
        links.filter { $0.isStructural && $0.source == id }.map(\.target)
    }
}

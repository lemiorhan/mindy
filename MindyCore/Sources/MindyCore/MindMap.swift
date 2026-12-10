import CoreGraphics

public struct NodeID: Hashable, Sendable {
    public let value: Int
}

public struct LinkID: Hashable, Sendable {
    public let value: Int
}

public struct ThemeID: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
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

/// What a node chose instead of its theme. None of it flows to other nodes.
public struct NodeStyle: Hashable, Sendable {
    public var fill: RGBAColor?
    public var text: RGBAColor?
    public var border: RGBAColor?
    public var borderWidth: Double?
    public var shape: NodeShape?
    public var fontFamily: String?
    public var fontSize: Double?
    public var fontWeight: Int?
    public var italic: Bool?
    public var alignment: TextAlignment?
    /// For the structural links that leave the node.
    public var linkShape: LinkShape?
    public var linkWidth: Double?

    public init(
        fill: RGBAColor? = nil, text: RGBAColor? = nil, border: RGBAColor? = nil, borderWidth: Double? = nil,
        shape: NodeShape? = nil, fontFamily: String? = nil, fontSize: Double? = nil, fontWeight: Int? = nil,
        italic: Bool? = nil, alignment: TextAlignment? = nil, linkShape: LinkShape? = nil, linkWidth: Double? = nil
    ) {
        self.fill = fill
        self.text = text
        self.border = border
        self.borderWidth = borderWidth
        self.shape = shape
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.italic = italic
        self.alignment = alignment
        self.linkShape = linkShape
        self.linkWidth = linkWidth
    }
}

public struct LinkStyle: Hashable, Sendable {
    public var color: RGBAColor?
    /// Width, pattern and arrows are drawn only on relationship links.
    public var width: Double?
    public var pattern: LinePattern?
    public var sourceArrow: ArrowShape?
    public var targetArrow: ArrowShape?

    public init(
        color: RGBAColor? = nil, width: Double? = nil, pattern: LinePattern? = nil, sourceArrow: ArrowShape? = nil,
        targetArrow: ArrowShape? = nil
    ) {
        self.color = color
        self.width = width
        self.pattern = pattern
        self.sourceArrow = sourceArrow
        self.targetArrow = targetArrow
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
    /// The color that flows to the node's targets and to the links it receives.
    public internal(set) var color: RGBAColor?
    public internal(set) var style = NodeStyle()
    public internal(set) var position: CGPoint?
    public internal(set) var isCenter = false
    public internal(set) var centerTitle: String?
    public internal(set) var ownTheme: ThemeID?
    public internal(set) var isFolded = false
    public internal(set) var ownLayout: Layout?
    /// Few nodes have any of it, and every layout copies every node, so it is kept
    /// out of line (`docs/plan.md`, T11).
    private var content: NodeContent.Box?

    /// Empty when the whole title is in the node's format. Otherwise the runs' texts,
    /// joined, are the title.
    public internal(set) var titleRuns: [TitleRun] {
        get { content?.value.titleRuns ?? [] }
        set { change { $0.titleRuns = newValue } }
    }

    public internal(set) var image: NodeImage? {
        get { content?.value.image }
        set { change { $0.image = newValue } }
    }

    public internal(set) var webAddress: String? {
        get { content?.value.webAddress }
        set { change { $0.webAddress = newValue } }
    }

    public internal(set) var note: String? {
        get { content?.value.note }
        set { change { $0.note = newValue } }
    }

    public internal(set) var markers: [Marker] {
        get { content?.value.markers ?? [] }
        set { change { $0.markers = newValue } }
    }

    private mutating func change(_ edit: (inout NodeContent) -> Void) {
        var value = content?.value ?? NodeContent()
        edit(&value)
        content = value == NodeContent() ? nil : NodeContent.Box(value)
    }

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
    /// Only a relationship link has one: joining the structure removes it.
    public internal(set) var text: String?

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
    /// Every theme the map's nodes use, so the map draws the same without the library.
    public internal(set) var themes: [ThemeID: Theme] = [Theme.mindy.id: .mindy]
    public internal(set) var defaultTheme = Theme.mindy.id
    /// Chosen by hand instead of the default theme's background.
    public internal(set) var background: RGBAColor?
    /// Nil leaves it to the theme: main nodes take palette colors when it has a palette.
    public internal(set) var mainNodesUsePalette: Bool?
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

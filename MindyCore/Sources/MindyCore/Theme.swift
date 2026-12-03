import CoreGraphics

public struct PaletteID: Hashable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

public struct Palette: Equatable, Sendable {
    public let id: PaletteID
    public var name: String
    public var colors: [RGBAColor]

    public init(id: PaletteID, name: String, colors: [RGBAColor]) {
        self.id = id
        self.name = name
        self.colors = colors
    }
}

public enum NodeShape: String, CaseIterable, Codable, Sendable {
    case roundedRect, rect, capsule, ellipse, underline
}

public enum LinkShape: String, CaseIterable, Codable, Sendable {
    case curve, elbow, roundedElbow, straight
}

public enum LinePattern: String, CaseIterable, Codable, Sendable {
    case solid, dash, dot
}

public enum ArrowShape: String, CaseIterable, Codable, Sendable {
    case none, triangle, dot
}

public enum TextAlignment: String, CaseIterable, Codable, Sendable {
    case left, center, right
}

public struct TextFont: Hashable, Codable, Sendable {
    /// Nil is the system font.
    public var family: String?
    public var size: Double
    /// 100 to 900, as in CSS.
    public var weight: Int
    public var italic: Bool

    public init(family: String? = nil, size: Double, weight: Int = 400, italic: Bool = false) {
        self.family = family
        self.size = size
        self.weight = weight
        self.italic = italic
    }
}

/// Where a theme takes a fill or a border from.
public enum ThemePaint: Equatable, Sendable {
    case none
    case color(RGBAColor)
    case nodeColor
    /// The node's color at a fifth of its strength over the background.
    case nodeColorTint
}

/// The contrasting cases follow XMind's rule (Xmind.app 26.05, renderer/1857.js): white
/// when its contrast with what is behind the text is above 3, otherwise the other
/// candidate when its contrast is, otherwise near-black.
public enum ThemeText: Equatable, Sendable {
    case color(RGBAColor)
    /// White, else black.
    case contrasting
    /// White, else the node's color darkened to a fifth of full lightness.
    case contrastingWithNodeColor
}

/// A theme's style for the nodes of one level, and for the structural links that
/// leave them.
public struct LevelStyle: Equatable, Sendable {
    public var color: RGBAColor
    /// A node without a color of its own takes its source's color instead of `color`.
    public var colorFlows: Bool
    public var fill: ThemePaint
    public var text: ThemeText
    public var border: ThemePaint
    public var borderWidth: Double
    public var shape: NodeShape
    public var font: TextFont
    public var alignment: TextAlignment
    /// Between the text and the box, across and along.
    public var padding: CGSize
    public var linkShape: LinkShape
    public var linkWidth: Double
    /// From a node to the targets it lays out, and between those targets.
    public var gapToTargets: Double
    public var gapBetweenTargets: Double

    public init(
        color: RGBAColor, colorFlows: Bool, fill: ThemePaint, text: ThemeText, border: ThemePaint, borderWidth: Double,
        shape: NodeShape, font: TextFont, alignment: TextAlignment, padding: CGSize, linkShape: LinkShape, linkWidth: Double,
        gapToTargets: Double, gapBetweenTargets: Double
    ) {
        self.color = color
        self.colorFlows = colorFlows
        self.fill = fill
        self.text = text
        self.border = border
        self.borderWidth = borderWidth
        self.shape = shape
        self.font = font
        self.alignment = alignment
        self.padding = padding
        self.linkShape = linkShape
        self.linkWidth = linkWidth
        self.gapToTargets = gapToTargets
        self.gapBetweenTargets = gapBetweenTargets
    }
}

public struct RelationshipStyle: Equatable, Sendable {
    public var color: RGBAColor
    public var width: Double
    public var pattern: LinePattern
    public var sourceArrow: ArrowShape
    public var targetArrow: ArrowShape

    public init(color: RGBAColor, width: Double, pattern: LinePattern, sourceArrow: ArrowShape, targetArrow: ArrowShape) {
        self.color = color
        self.width = width
        self.pattern = pattern
        self.sourceArrow = sourceArrow
        self.targetArrow = targetArrow
    }
}

/// A theme carries a copy of its palette, so a map that carries the theme draws the
/// same without the library.
public struct Theme: Equatable, Sendable {
    public internal(set) var id: ThemeID
    public var name: String
    public var background: RGBAColor
    /// Main nodes take its colors in their center's order. Without one they follow `main`.
    public var palette: Palette?
    public var center: LevelStyle
    public var main: LevelStyle
    public var sub: LevelStyle
    public var free: LevelStyle
    public var relationship: RelationshipStyle
    /// Links from a center start as wide as the center's border is tall and narrow
    /// to their target.
    public var taperedMainLinks: Bool

    public init(
        id: ThemeID, name: String, background: RGBAColor, palette: Palette?, center: LevelStyle, main: LevelStyle,
        sub: LevelStyle, free: LevelStyle, relationship: RelationshipStyle, taperedMainLinks: Bool
    ) {
        self.id = id
        self.name = name
        self.background = background
        self.palette = palette
        self.center = center
        self.main = main
        self.sub = sub
        self.free = free
        self.relationship = relationship
        self.taperedMainLinks = taperedMainLinks
    }

    public subscript(level: Level) -> LevelStyle {
        get {
            switch level {
            case .center: center
            case .main: main
            case .sub: sub
            case .free: free
            }
        }
        set {
            switch level {
            case .center: center = newValue
            case .main: main = newValue
            case .sub: sub = newValue
            case .free: free = newValue
            }
        }
    }
}

extension Theme {
    /// Mindy's own theme. Its sizes and gaps are those the layout had before themes,
    /// so a map in it is laid out as before.
    public static let mindy: Theme = {
        let text = RGBAColor(red: 0.13, green: 0.15, blue: 0.18)
        let gray = RGBAColor(red: 0.55, green: 0.6, blue: 0.68)
        let boxed = LevelStyle(
            color: gray, colorFlows: false, fill: .nodeColor, text: .contrasting, border: .none, borderWidth: 0,
            shape: .roundedRect, font: TextFont(size: 16), alignment: .center, padding: CGSize(width: 14, height: 8),
            linkShape: .curve, linkWidth: 1.5, gapToTargets: 32, gapBetweenTargets: 10
        )
        var center = boxed
        center.color = RGBAColor(red: 0.2, green: 0.29, blue: 0.43)
        center.font.size = 20
        center.padding = CGSize(width: 20, height: 12)
        var sub = boxed
        sub.colorFlows = true
        sub.fill = .none
        sub.text = .color(text)
        sub.font.size = 13
        sub.padding = CGSize(width: 4, height: 3)
        var free = boxed
        free.fill = .color(RGBAColor(red: 0.93, green: 0.95, blue: 0.98))
        free.text = .color(text)
        free.border = .color(RGBAColor(red: 0.55, green: 0.62, blue: 0.72))
        free.borderWidth = 1
        return Theme(
            id: ThemeID("mindy"),
            name: "Mindy",
            background: RGBAColor(red: 1, green: 1, blue: 1),
            palette: Palette(id: PaletteID("mindy"), name: "Mindy", colors: [
                RGBAColor(red: 0.89, green: 0.34, blue: 0.3),
                RGBAColor(red: 0.95, green: 0.6, blue: 0.22),
                RGBAColor(red: 0.85, green: 0.72, blue: 0.16),
                RGBAColor(red: 0.27, green: 0.68, blue: 0.45),
                RGBAColor(red: 0.27, green: 0.52, blue: 0.85),
                RGBAColor(red: 0.53, green: 0.39, blue: 0.78),
            ]),
            center: center,
            main: boxed,
            sub: sub,
            free: free,
            relationship: RelationshipStyle(
                color: RGBAColor(red: 0.85, green: 0.42, blue: 0.2), width: 1, pattern: .dash, sourceArrow: .none, targetArrow: .triangle
            ),
            taperedMainLinks: false
        )
    }()
}

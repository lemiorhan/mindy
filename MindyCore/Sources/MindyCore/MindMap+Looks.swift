import CoreGraphics
import Foundation

/// How a node is drawn once its theme, its level and its own style are put together.
public struct NodeLook: Hashable, Sendable {
    /// The color that flowed to the node, which its fill, text or border may take.
    public var color: RGBAColor
    public var fill: RGBAColor?
    public var text: RGBAColor
    public var border: RGBAColor?
    public var borderWidth: Double
    public var shape: NodeShape
    public var textStyle: NodeMeasurer.TextStyle
}

public struct LinkLook: Hashable, Sendable {
    public var color: RGBAColor
    public var width: Double
    /// Structural links only.
    public var shape: LinkShape
    public var pattern: LinePattern
    public var sourceArrow: ArrowShape
    public var targetArrow: ArrowShape
    /// Starts wide at its source and narrows to its target.
    public var tapered: Bool
}

public struct Looks: Sendable {
    public let nodes: [NodeID: NodeLook]
    public let links: [LinkID: LinkLook]
    public let background: RGBAColor
}

extension MindMap {
    public func looks() -> Looks {
        let (sources, targets) = structuralAdjacency()
        let levels = levels(sources: sources)
        let resolved = resolvedThemes(sources: sources, targets: targets)
        let flow = colorFlow(sources: sources, targets: targets, levels: levels, themes: resolved)
        let background = background ?? themes[defaultTheme]!.background
        var nodeLooks: [NodeID: NodeLook] = [:]
        for node in nodes.values {
            let theme = theme(of: node.id, in: resolved)
            let color = Self.color(flow.nodes[node.id]!, in: theme)
            nodeLooks[node.id] = Self.look(of: node, color: color, level: theme[levels[node.id]!], background: background)
        }
        var linkLooks: [LinkID: LinkLook] = [:]
        for link in links {
            let sourceTheme = theme(of: link.source, in: resolved)
            if link.isStructural {
                let level = sourceTheme[levels[link.source]!]
                let source = nodes[link.source]!
                linkLooks[link.id] = LinkLook(
                    color: Self.color(flow.links[link.id]!, in: theme(of: link.target, in: resolved)),
                    width: source.style.linkWidth ?? level.linkWidth,
                    shape: source.style.linkShape ?? level.linkShape,
                    pattern: .solid,
                    sourceArrow: .none,
                    targetArrow: .none,
                    tapered: source.isCenter && sourceTheme.taperedMainLinks
                )
            } else {
                let style = sourceTheme.relationship
                linkLooks[link.id] = LinkLook(
                    color: Self.color(flow.links[link.id]!, in: sourceTheme),
                    width: link.style.width ?? style.width,
                    shape: .curve,
                    pattern: link.style.pattern ?? style.pattern,
                    sourceArrow: link.style.sourceArrow ?? style.sourceArrow,
                    targetArrow: link.style.targetArrow ?? style.targetArrow,
                    tapered: false
                )
            }
        }
        return Looks(nodes: nodeLooks, links: linkLooks, background: background)
    }

    /// How each node's text is set, which is all measuring needs of its look.
    public func textStyles() -> [NodeID: NodeMeasurer.TextStyle] {
        let (sources, targets) = structuralAdjacency()
        let tables = themes.mapValues { LevelTable($0) { NodeMeasurer.TextStyle(font: $0.font, alignment: $0.alignment, padding: $0.padding) } }
        let defaultTable = tables[defaultTheme]!
        let resolved = tables.values.allSatisfy { $0 == defaultTable } ? [:] : resolvedThemes(sources: sources, targets: targets)
        let plain = NodeStyle()
        return nodes.mapValues { node in
            let style = (resolved[node.id].map { tables[$0]! } ?? defaultTable)[level(of: node, sources: sources[node.id])]
            return node.style == plain ? style : Self.textStyle(node.style, over: style)
        }
    }

    private static func textStyle(_ own: NodeStyle, over theme: NodeMeasurer.TextStyle) -> NodeMeasurer.TextStyle {
        var style = theme
        style.font.family = own.fontFamily ?? style.font.family
        style.font.size = own.fontSize ?? style.font.size
        style.font.weight = own.fontWeight ?? style.font.weight
        style.font.italic = own.italic ?? style.font.italic
        style.alignment = own.alignment ?? style.alignment
        return style
    }

    /// A theme without a palette is asked for a palette color only when the map's
    /// setting asks for one, and Mindy's palette stands in.
    static func paletteColor(_ index: Int, of theme: Theme) -> RGBAColor {
        let colors = theme.palette.flatMap { $0.colors.isEmpty ? nil : $0.colors } ?? Theme.mindy.palette!.colors
        return colors[index % colors.count]
    }

    static func color(_ flow: FlowColor, in theme: Theme) -> RGBAColor {
        switch flow {
        case .own(let color):
            color
        case .palette(let index):
            Self.paletteColor(index, of: theme)
        case .theme(let level):
            theme[level].color
        case .relationship:
            theme.relationship.color
        }
    }

    private static func look(of node: Node, color: RGBAColor, level: LevelStyle, background: RGBAColor) -> NodeLook {
        let style = node.style
        let shape = style.shape ?? level.shape
        let fill = style.fill ?? paint(level.fill, color: color, background: background)
        let behindText = shape == .underline ? background : (fill.map { $0.over(background) } ?? background)
        let text: RGBAColor
        if let own = style.text {
            text = own
        } else {
            switch level.text {
            case .color(let color):
                text = color
            case .contrasting:
                text = behindText.textColor(otherwise: .black)
            case .contrastingWithNodeColor:
                text = behindText.textColor(otherwise: color.withLightness(0.2))
            }
        }
        return NodeLook(
            color: color,
            fill: fill,
            text: text,
            border: style.border ?? paint(level.border, color: color, background: background),
            borderWidth: style.borderWidth ?? level.borderWidth,
            shape: shape,
            textStyle: textStyle(node.style, over: NodeMeasurer.TextStyle(font: level.font, alignment: level.alignment, padding: level.padding))
        )
    }

    private static func paint(_ paint: ThemePaint, color: RGBAColor, background: RGBAColor) -> RGBAColor? {
        switch paint {
        case .none: nil
        case .color(let color): color
        case .nodeColor: color
        case .nodeColorTint: RGBAColor(red: color.red, green: color.green, blue: color.blue, alpha: 0.2).over(background)
        }
    }
}

/// One value for each level of a theme, read once so that a lookup for every node does
/// not copy the whole theme.
struct LevelTable<Value> {
    private let center: Value
    private let main: Value
    private let sub: Value
    private let free: Value

    init(_ theme: Theme, _ value: (LevelStyle) -> Value) {
        center = value(theme.center)
        main = value(theme.main)
        sub = value(theme.sub)
        free = value(theme.free)
    }

    subscript(level: Level) -> Value {
        switch level {
        case .center: center
        case .main: main
        case .sub: sub
        case .free: free
        }
    }
}

extension LevelTable: Equatable where Value: Equatable {}

extension RGBAColor {
    public static let white = RGBAColor(red: 1, green: 1, blue: 1)
    public static let black = RGBAColor(red: 0, green: 0, blue: 0)

    /// `#RRGGBB` or `#RRGGBBAA`, either case.
    public init?(hex: String) {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard digits.count == 6 || digits.count == 8, let value = UInt64(digits, radix: 16) else { return nil }
        let channels = digits.count == 6 ? value << 8 | 0xFF : value
        self.init(
            red: Double(channels >> 24 & 0xFF) / 255,
            green: Double(channels >> 16 & 0xFF) / 255,
            blue: Double(channels >> 8 & 0xFF) / 255,
            alpha: Double(channels & 0xFF) / 255
        )
    }

    /// `#RRGGBB`, with `AA` added when the color is not opaque.
    public var hex: String {
        let channels = [red, green, blue] + (alpha < 1 ? [alpha] : [])
        return "#" + channels.map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
    }

    /// This color painted over an opaque `background`.
    func over(_ background: RGBAColor) -> RGBAColor {
        RGBAColor(
            red: red * alpha + background.red * (1 - alpha),
            green: green * alpha + background.green * (1 - alpha),
            blue: blue * alpha + background.blue * (1 - alpha)
        )
    }

    /// WCAG's relative luminance.
    var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.039_28 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: RGBAColor) -> Double {
        let (light, dark) = luminance > other.luminance ? (luminance, other.luminance) : (other.luminance, luminance)
        return (light + 0.05) / (dark + 0.05)
    }

    /// XMind's text on this color: white, else `other`, else near-black (`ThemeText`).
    func textColor(otherwise other: RGBAColor) -> RGBAColor {
        let enough = 3.0
        if contrast(with: .white) > enough {
            return .white
        }
        if contrast(with: other) > enough {
            return other
        }
        return RGBAColor(hex: "#101010")!
    }

    /// The same hue and saturation at `lightness`, in HSL.
    func withLightness(_ lightness: Double) -> RGBAColor {
        let high = max(red, green, blue)
        let low = min(red, green, blue)
        let oldLightness = (high + low) / 2
        let chroma = high - low
        guard chroma > 0 else { return RGBAColor(red: lightness, green: lightness, blue: lightness, alpha: alpha) }
        let saturation = chroma / (1 - abs(2 * oldLightness - 1))
        var hue: Double
        switch high {
        case red: hue = ((green - blue) / chroma).truncatingRemainder(dividingBy: 6)
        case green: hue = (blue - red) / chroma + 2
        default: hue = (red - green) / chroma + 4
        }
        hue = (hue * 60 + 360).truncatingRemainder(dividingBy: 360)
        let newChroma = (1 - abs(2 * lightness - 1)) * saturation
        let x = newChroma * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double) = switch hue {
        case ..<60: (newChroma, x, 0)
        case ..<120: (x, newChroma, 0)
        case ..<180: (0, newChroma, x)
        case ..<240: (0, x, newChroma)
        case ..<300: (x, 0, newChroma)
        default: (newChroma, 0, x)
        }
        let m = lightness - newChroma / 2
        return RGBAColor(red: r + m, green: g + m, blue: b + m, alpha: alpha)
    }
}

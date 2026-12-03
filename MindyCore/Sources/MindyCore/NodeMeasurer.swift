import CoreGraphics
import CoreText
import Foundation

/// Measures and draws the text of nodes and center titles with CoreText. Drawing
/// lives here with measuring so that a box always fits the text drawn in it.
/// Measuring every title of a large map takes longer than a frame, so sizes are cached.
public struct NodeMeasurer: Sendable {
    static let maxTextWidth: CGFloat = 320

    /// Font sizes and padding stand in for the theme until themes arrive (T10).
    enum TextStyle: Hashable, Sendable {
        case node(Level)
        case centerTitle

        var fontSize: CGFloat {
            switch self {
            case .node(.center): 20
            case .node(.main), .node(.free): 16
            case .node(.sub): 13
            case .centerTitle: 12
            }
        }

        var padding: CGSize {
            switch self {
            case .node(.center): CGSize(width: 20, height: 12)
            case .node(.main), .node(.free): CGSize(width: 14, height: 8)
            case .node(.sub): CGSize(width: 4, height: 3)
            case .centerTitle: CGSize(width: 2, height: 1)
            }
        }
    }

    private struct Key: Hashable {
        let title: String
        let style: TextStyle
    }

    private var cache: [Key: CGSize] = [:]

    public init() {}

    public mutating func sizes(of map: MindMap) -> [NodeID: CGSize] {
        let levels = map.levels()
        return map.nodes.mapValues { node in
            size(of: node.title, level: levels[node.id]!)
        }
    }

    public mutating func centerTitleSizes(of map: MindMap) -> [NodeID: CGSize] {
        map.nodes.values.reduce(into: [:]) { sizes, node in
            if let title = node.centerTitle {
                sizes[node.id] = size(of: title, style: .centerTitle)
            }
        }
    }

    mutating func size(of title: String, level: Level) -> CGSize {
        size(of: title, style: .node(level))
    }

    mutating func size(of title: String, style: TextStyle) -> CGSize {
        let key = Key(title: title, style: style)
        if let size = cache[key] {
            return size
        }
        let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
            CTFramesetterCreateWithAttributedString(Self.text(title, style: style, color: nil)),
            CFRange(), nil, CGSize(width: Self.maxTextWidth, height: CGFloat.greatestFiniteMagnitude), nil
        )
        let padding = style.padding
        let size = CGSize(width: fitted.width.rounded(.up) + 2 * padding.width, height: fitted.height.rounded(.up) + 2 * padding.height)
        cache[key] = size
        return size
    }

    /// Draws `title` into `box`, the size measured for it, in a context whose y grows downward.
    static func draw(_ title: String, style: TextStyle, in box: CGRect, color: CGColor, context: CGContext) {
        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: box.minX + style.padding.width, y: box.maxY - style.padding.height)
        context.scaleBy(x: 1, y: -1)
        CTFrameDraw(frame(title, style: style, color: color, boxSize: box.size), context)
        context.restoreGState()
    }

    /// Lines break at the same places as when the box was measured, because every
    /// line measured fits in the measured width and no wider line fitted then.
    static func frame(_ title: String, style: TextStyle, color: CGColor?, boxSize: CGSize) -> CTFrame {
        let area = CGSize(width: boxSize.width - 2 * style.padding.width, height: boxSize.height - 2 * style.padding.height)
        return CTFramesetterCreateFrame(
            CTFramesetterCreateWithAttributedString(text(title, style: style, color: color, centered: true)),
            CFRange(), CGPath(rect: CGRect(origin: .zero, size: area), transform: nil), nil
        )
    }

    private static func text(_ title: String, style: TextStyle, color: CGColor?, centered: Bool = false) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateUIFontForLanguage(.system, style.fontSize, nil)!,
        ]
        if let color {
            attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color
        }
        if centered {
            var alignment = CTTextAlignment.center
            let setting = withUnsafeBytes(of: &alignment) { bytes in
                CTParagraphStyleSetting(spec: .alignment, valueSize: bytes.count, value: bytes.baseAddress!)
            }
            attributes[NSAttributedString.Key(kCTParagraphStyleAttributeName as String)] = CTParagraphStyleCreate([setting], 1)
        }
        return NSAttributedString(string: title.isEmpty ? " " : title, attributes: attributes)
    }
}

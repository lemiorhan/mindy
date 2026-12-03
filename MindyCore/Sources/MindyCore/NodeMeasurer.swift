import CoreGraphics
import CoreText
import Foundation

/// Measures and draws the text of nodes and center titles with CoreText. Drawing
/// lives here with measuring so that a box always fits the text drawn in it.
/// Measuring every title of a large map takes longer than a frame, so sizes are cached.
public struct NodeMeasurer: Sendable {
    static let maxTextWidth: CGFloat = 320

    public struct TextStyle: Hashable, Sendable {
        public var font: TextFont
        public var alignment: TextAlignment
        /// Between the text and the box, across and along.
        public var padding: CGSize

        public init(font: TextFont, alignment: TextAlignment, padding: CGSize) {
            self.font = font
            self.alignment = alignment
            self.padding = padding
        }

        static let centerTitle = TextStyle(font: TextFont(size: 12), alignment: .center, padding: CGSize(width: 2, height: 1))
    }

    private struct Key: Hashable {
        let title: String
        let style: TextStyle
    }

    private var cache: [Key: CGSize] = [:]

    public init() {}

    public mutating func sizes(of map: MindMap) -> [NodeID: CGSize] {
        sizes(of: map, styles: map.textStyles())
    }

    mutating func sizes(of map: MindMap, styles: [NodeID: TextStyle]) -> [NodeID: CGSize] {
        map.nodes.mapValues { node in
            size(of: node.title, style: styles[node.id]!)
        }
    }

    public mutating func centerTitleSizes(of map: MindMap) -> [NodeID: CGSize] {
        map.nodes.values.reduce(into: [:]) { sizes, node in
            if let title = node.centerTitle {
                sizes[node.id] = size(of: title, style: .centerTitle)
            }
        }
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
            CTFramesetterCreateWithAttributedString(text(title, style: style, color: color)),
            CFRange(), CGPath(rect: CGRect(origin: .zero, size: area), transform: nil), nil
        )
    }

    /// The family's font when it is installed, otherwise the system font. Either way
    /// with the style's size, weight and slant.
    public static func font(_ font: TextFont) -> CTFont {
        var traits: [CFString: Any] = [kCTFontWeightTrait: weight(font.weight)]
        if font.italic {
            traits[kCTFontSymbolicTrait] = CTFontSymbolicTraits.traitItalic.rawValue
        }
        if let family = font.family {
            let descriptor = CTFontDescriptorCreateWithAttributes([
                kCTFontFamilyNameAttribute: family,
                kCTFontTraitsAttribute: traits,
            ] as CFDictionary)
            let found = CTFontCreateWithFontDescriptor(descriptor, font.size, nil)
            if (CTFontCopyFamilyName(found) as String).caseInsensitiveCompare(family) == .orderedSame {
                return found
            }
        }
        let system = CTFontCreateUIFontForLanguage(.system, font.size, nil)!
        guard font.weight != 400 || font.italic else { return system }
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(
            CTFontCopyFontDescriptor(system), [kCTFontTraitsAttribute: traits] as CFDictionary
        )
        return CTFontCreateWithFontDescriptor(descriptor, font.size, nil)
    }

    /// CSS weights to CoreText's, at the steps AppKit names: thin is 200, black 900.
    private static func weight(_ css: Int) -> CGFloat {
        let steps: [CGFloat] = [-0.8, -0.6, -0.4, 0, 0.23, 0.3, 0.4, 0.56, 0.62]
        return steps[min(max((css + 50) / 100, 1), 9) - 1]
    }

    private static func text(_ title: String, style: TextStyle, color: CGColor?) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font(style.font),
        ]
        if let color {
            attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color
        }
        var alignment: CTTextAlignment = switch style.alignment {
        case .left: .left
        case .center: .center
        case .right: .right
        }
        let setting = withUnsafeBytes(of: &alignment) { bytes in
            CTParagraphStyleSetting(spec: .alignment, valueSize: bytes.count, value: bytes.baseAddress!)
        }
        attributes[NSAttributedString.Key(kCTParagraphStyleAttributeName as String)] = CTParagraphStyleCreate([setting], 1)
        return NSAttributedString(string: title.isEmpty ? " " : title, attributes: attributes)
    }
}

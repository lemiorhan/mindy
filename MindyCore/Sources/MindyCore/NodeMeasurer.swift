import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// What a node shows in its box: its image above a row of its markers, its title and
/// the icons of its web address and its note.
public struct NodeFace: Equatable, Sendable {
    public var title: String
    public var titleRuns: [TitleRun] = []
    public var image: NodeImage?
    public var markers: [Marker] = []
    public var hasWebAddress = false
    public var hasNote = false

    public init(title: String) {
        self.title = title
    }

    public init(_ node: Node) {
        title = node.title
        titleRuns = node.titleRuns
        image = node.image
        markers = node.markers
        hasWebAddress = node.webAddress != nil
        hasNote = node.note != nil
    }

    var iconCount: Int {
        (hasWebAddress ? 1 : 0) + (hasNote ? 1 : 0)
    }
}

/// Where each part of a face sits in its box.
struct FaceLayout: Equatable {
    var image: CGRect?
    var markers: [CGRect]
    var text: CGRect
    /// The web address's icon first, then the note's.
    var icons: [CGRect]
}

/// Measures and draws the faces of nodes and the center titles with CoreText. Drawing
/// lives here with measuring so that a box always fits what is drawn in it.
/// Measuring every title of a large map takes longer than a frame, so sizes are cached.
public struct NodeMeasurer: Sendable {
    static let maxTextWidth: CGFloat = 320
    /// Between the image and the row under it, and between the markers, the text and the icons.
    static let partGap: CGFloat = 4
    /// Between two markers or two icons.
    static let glyphGap: CGFloat = 2
    static let strikethrough = NSAttributedString.Key("MindyStrikethrough")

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
        static let linkText = TextStyle(font: TextFont(size: 11), alignment: .center, padding: CGSize(width: 3, height: 1))
    }

    private struct Key: Hashable {
        let title: String
        let runs: [TitleRun]
        let style: TextStyle
        let imageWidth: CGFloat?
        let imageHeight: CGFloat?
        let markers: Int
        let icons: Int

        init(_ face: NodeFace, _ style: TextStyle) {
            title = face.title
            runs = face.titleRuns
            self.style = style
            imageWidth = face.image?.size.width
            imageHeight = face.image?.size.height
            markers = face.markers.count
            icons = face.iconCount
        }
    }

    private var cache: [Key: CGSize] = [:]

    public init() {}

    public mutating func sizes(of map: MindMap) -> [NodeID: CGSize] {
        sizes(of: map, styles: map.textStyles())
    }

    mutating func sizes(of map: MindMap, styles: [NodeID: TextStyle]) -> [NodeID: CGSize] {
        map.nodes.mapValues { node in
            size(of: NodeFace(node), style: styles[node.id]!)
        }
    }

    public mutating func centerTitleSizes(of map: MindMap) -> [NodeID: CGSize] {
        map.nodes.values.reduce(into: [:]) { sizes, node in
            if let title = node.centerTitle {
                sizes[node.id] = size(of: title, style: .centerTitle)
            }
        }
    }

    public mutating func linkTextSizes(of map: MindMap) -> [LinkID: CGSize] {
        map.links.reduce(into: [:]) { sizes, link in
            if let text = link.text {
                sizes[link.id] = size(of: text, style: .linkText)
            }
        }
    }

    mutating func size(of title: String, style: TextStyle) -> CGSize {
        size(of: NodeFace(title: title), style: style)
    }

    mutating func size(of face: NodeFace, style: TextStyle) -> CGSize {
        let key = Key(face, style)
        if let size = cache[key] {
            return size
        }
        let content = Self.contentSize(face, style: style, textSize: Self.textSize(face, style: style))
        let size = CGSize(width: content.width + 2 * style.padding.width, height: content.height + 2 * style.padding.height)
        cache[key] = size
        return size
    }

    /// Markers and icons are as tall as a line of the title's font.
    static func glyphSide(_ style: TextStyle) -> CGFloat {
        (style.font.size * 1.2).rounded(.up)
    }

    private static func span(_ count: Int, side: CGFloat) -> CGFloat {
        count == 0 ? 0 : CGFloat(count) * side + CGFloat(count - 1) * glyphGap + partGap
    }

    private static func textSize(_ face: NodeFace, style: TextStyle) -> CGSize {
        let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
            CTFramesetterCreateWithAttributedString(text(face, style: style, color: nil)),
            CFRange(), nil, CGSize(width: maxTextWidth, height: CGFloat.greatestFiniteMagnitude), nil
        )
        return CGSize(width: fitted.width.rounded(.up), height: fitted.height.rounded(.up))
    }

    private static func row(_ face: NodeFace, style: TextStyle, textSize: CGSize) -> CGSize {
        let side = glyphSide(style)
        let width = span(face.markers.count, side: side) + textSize.width + span(face.iconCount, side: side)
        let height = face.markers.isEmpty && face.iconCount == 0 ? textSize.height : max(textSize.height, side)
        return CGSize(width: width, height: height)
    }

    private static func contentSize(_ face: NodeFace, style: TextStyle, textSize: CGSize) -> CGSize {
        let row = row(face, style: style, textSize: textSize)
        guard let image = face.image?.size else { return row }
        return CGSize(width: max(row.width, image.width), height: image.height + partGap + row.height)
    }

    /// The parts are centered in `box`: the image across the top, and under it the
    /// markers, the text and the icons, each on the middle of the row.
    static func layout(_ face: NodeFace, style: TextStyle, in box: CGRect) -> FaceLayout {
        let textSize = textSize(face, style: style)
        let row = row(face, style: style, textSize: textSize)
        let content = contentSize(face, style: style, textSize: textSize)
        var top = box.midY - content.height / 2
        var image: CGRect?
        if let size = face.image?.size {
            image = CGRect(x: box.midX - size.width / 2, y: top, width: size.width, height: size.height)
            top += size.height + partGap
        }
        let side = glyphSide(style)
        let left = box.midX - row.width / 2
        let glyphTop = top + (row.height - side) / 2
        let markers = (0..<face.markers.count).map { index in
            CGRect(x: left + CGFloat(index) * (side + glyphGap), y: glyphTop, width: side, height: side)
        }
        let text = CGRect(
            x: left + span(face.markers.count, side: side), y: top + (row.height - textSize.height) / 2,
            width: textSize.width, height: textSize.height
        )
        let icons = (0..<face.iconCount).map { index in
            CGRect(x: text.maxX + partGap + CGFloat(index) * (side + glyphGap), y: glyphTop, width: side, height: side)
        }
        return FaceLayout(image: image, markers: markers, text: text, icons: icons)
    }

    /// Draws `face` into `box`, the size measured for it, in a context whose y grows downward.
    /// `image` is the face's image decoded, for a caller that keeps it between draws.
    static func draw(
        _ face: NodeFace, style: TextStyle, in box: CGRect, color: CGColor, showsText: Bool = true, image: CGImage? = nil,
        context: CGContext
    ) {
        let parts = layout(face, style: style, in: box)
        if let rect = parts.image, let image = image ?? face.image.flatMap(decode) {
            context.saveGState()
            context.translateBy(x: rect.minX, y: rect.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(origin: .zero, size: rect.size))
            context.restoreGState()
        }
        for (marker, rect) in zip(face.markers, parts.markers) {
            Glyphs.draw(marker, in: rect, context: context)
        }
        let iconColor = color.copy(alpha: color.alpha * 0.75) ?? color
        var icons = parts.icons.makeIterator()
        if face.hasWebAddress, let rect = icons.next() {
            Glyphs.drawWebAddress(in: rect, color: iconColor, context: context)
        }
        if face.hasNote, let rect = icons.next() {
            Glyphs.drawNote(in: rect, color: iconColor, context: context)
        }
        guard showsText else { return }
        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: parts.text.minX, y: parts.text.maxY)
        context.scaleBy(x: 1, y: -1)
        let frame = frame(face, style: style, color: color, area: parts.text.size)
        CTFrameDraw(frame, context)
        drawStrikethroughs(frame, context: context)
        context.restoreGState()
    }

    static func decode(_ image: NodeImage) -> CGImage? {
        CGImageSourceCreateWithData(image.data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// The text area of `face` in `box`, for an editor that has to sit exactly on it.
    static func textFrame(_ face: NodeFace, style: TextStyle, in box: CGRect) -> CGRect {
        layout(face, style: style, in: box).text
    }

    static func frame(_ title: String, style: TextStyle, color: CGColor?, boxSize: CGSize) -> CTFrame {
        frame(
            NodeFace(title: title), style: style, color: color,
            area: CGSize(width: boxSize.width - 2 * style.padding.width, height: boxSize.height - 2 * style.padding.height)
        )
    }

    /// Lines break at the same places as when the box was measured, because every
    /// line measured fits in the measured width and no wider line fitted then.
    static func frame(_ face: NodeFace, style: TextStyle, color: CGColor?, area: CGSize) -> CTFrame {
        CTFramesetterCreateFrame(
            CTFramesetterCreateWithAttributedString(text(face, style: style, color: color)),
            CFRange(), CGPath(rect: CGRect(origin: .zero, size: area), transform: nil), nil
        )
    }

    /// CoreText draws underlines but not strikethroughs: those are drawn here, through
    /// the middle of the lowercase letters of each run that has one.
    private static func drawStrikethroughs(_ frame: CTFrame, context: CGContext) {
        let lines = CTFrameGetLines(frame) as! [CTLine]
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(), &origins)
        for (line, origin) in zip(lines, origins) {
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let attributes = CTRunGetAttributes(run) as! [NSAttributedString.Key: Any]
                guard attributes[strikethrough] != nil else { continue }
                let font = attributes[NSAttributedString.Key(kCTFontAttributeName as String)] as! CTFont
                let start = origin.x + CTLineGetOffsetForStringIndex(line, CTRunGetStringRange(run).location, nil)
                let width = CGFloat(CTRunGetTypographicBounds(run, CFRange(), nil, nil, nil))
                let y = origin.y + CTFontGetXHeight(font) / 2
                let color = attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)]
                context.setStrokeColor(color.map { $0 as! CGColor } ?? CGColor(gray: 0, alpha: 1))
                context.setLineWidth(max(CTFontGetUnderlineThickness(font), 1))
                context.strokeLineSegments(between: [CGPoint(x: start, y: y), CGPoint(x: start + width, y: y)])
            }
        }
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

    /// CoreText's weights at the steps AppKit names, for CSS 100 to 900: thin is 200, black 900.
    private static let weightSteps: [CGFloat] = [-0.8, -0.6, -0.4, 0, 0.23, 0.3, 0.4, 0.56, 0.62]

    private static func weight(_ css: Int) -> CGFloat {
        weightSteps[min(max((css + 50) / 100, 1), 9) - 1]
    }

    /// The CSS weight whose step is nearest the font's weight.
    static func cssWeight(of font: CTFont) -> Int {
        let traits = CTFontCopyTraits(font) as! [CFString: Any]
        let weight = traits[kCTFontWeightTrait] as? CGFloat ?? 0
        let nearest = weightSteps.indices.min { abs(weightSteps[$0] - weight) < abs(weightSteps[$1] - weight) }!
        return (nearest + 1) * 100
    }

    /// A run's format takes the place of the style's font and color for that run.
    private static func text(_ face: NodeFace, style: TextStyle, color: CGColor?) -> NSAttributedString {
        var alignment: CTTextAlignment = switch style.alignment {
        case .left: .left
        case .center: .center
        case .right: .right
        }
        let paragraph = withUnsafeBytes(of: &alignment) { bytes in
            CTParagraphStyleCreate([CTParagraphStyleSetting(spec: .alignment, valueSize: bytes.count, value: bytes.baseAddress!)], 1)
        }
        func attributes(_ font: TextFont, _ color: CGColor?) -> [NSAttributedString.Key: Any] {
            var attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): Self.font(font),
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
            ]
            attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color
            return attributes
        }
        guard !face.titleRuns.isEmpty else {
            return NSAttributedString(string: face.title.isEmpty ? " " : face.title, attributes: attributes(style.font, color))
        }
        let text = NSMutableAttributedString()
        for run in face.titleRuns {
            let format = run.format
            var runAttributes = attributes(format.font(over: style.font), color.map { format.color?.cgColor ?? $0 })
            if format.underline == true {
                runAttributes[NSAttributedString.Key(kCTUnderlineStyleAttributeName as String)] = CTUnderlineStyle.single.rawValue
            }
            if format.strikethrough == true {
                runAttributes[strikethrough] = true
            }
            text.append(NSAttributedString(string: run.text, attributes: runAttributes))
        }
        return text
    }
}

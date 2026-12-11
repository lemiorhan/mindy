import CoreGraphics
import CoreText
import Foundation
import QuartzCore

/// The canvas as Core Animation layers, one for each node, so zooming scales what is
/// already drawn. Expects a host whose y grows downward, like a flipped NSView's layer.
public final class CanvasLayer: CALayer {
    private static let selectionColor = CGColor(red: 0.04, green: 0.52, blue: 1, alpha: 1)
    private static let highlightColor = CGColor(red: 1, green: 0.62, blue: 0.04, alpha: 1)
    private static let centerTitleColor = RGBAColor(red: 0.42, green: 0.45, blue: 0.5)
    private static let linkTextColor = RGBAColor(red: 0.25, green: 0.27, blue: 0.3)

    private(set) var boxes: [NodeID: CGRect] = [:]
    private(set) var nodeLayers: [NodeID: TextLayer] = [:]
    private(set) var centerTitleLayers: [NodeID: TextLayer] = [:]
    private(set) var linkTextLayers: [LinkID: TextLayer] = [:]
    private(set) var foldBadgeLayers: [NodeID: FoldBadgeLayer] = [:]
    /// The line, and the arrows at its two ends.
    private(set) var relationshipLayers: [LinkID: (line: CAShapeLayer, arrowhead: CAShapeLayer)] = [:]
    /// One layer for each way structural links are drawn, under the nodes.
    private(set) var structuralLinkLayers: [CAShapeLayer] = []
    let highlightLayer = CAShapeLayer()
    let selectionLayer = CAShapeLayer()
    let guideLayer = CAShapeLayer()
    let selectionRectangleLayer = CAShapeLayer()
    private var curves: [LinkID: Curve] = [:]
    private var textScale: (visible: CGRect, magnification: CGFloat, backingScale: CGFloat)?

    public convenience init(canvas: Canvas) {
        self.init()
        highlightLayer.fillColor = nil
        highlightLayer.strokeColor = Self.highlightColor
        highlightLayer.lineWidth = 3
        selectionLayer.fillColor = nil
        selectionLayer.strokeColor = Self.selectionColor
        selectionLayer.lineWidth = 2
        guideLayer.fillColor = nil
        guideLayer.strokeColor = Self.selectionColor
        guideLayer.lineWidth = 2
        selectionRectangleLayer.fillColor = Self.selectionColor.copy(alpha: 0.12)
        selectionRectangleLayer.strokeColor = Self.selectionColor
        selectionRectangleLayer.lineWidth = 1
        update(to: canvas)
    }

    /// Drawn in `DarkMode`'s colors from the next `update(to:)` on.
    public var isDark = false

    /// Whether the last `update(to:)` drew in `DarkMode`'s colors. A map whose canvas does
    /// not turn is drawn as it is even while `isDark`.
    public private(set) var drawsDark = false

    /// Keeps the layer of every node and center title whose text and look did not
    /// change, so after an edit only those are drawn again. Layers are stacked in the
    /// same order as a canvas layer built from scratch.
    public func update(to canvas: Canvas) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        boxes = canvas.boxes
        curves = canvas.structuralLinks.merging(canvas.relationshipLinks) { first, _ in first }
        drawsDark = isDark && DarkMode.turns(canvas: canvas.looks.background)
        let looks = drawsDark ? DarkMode.looks(canvas.looks) : canvas.looks
        structuralLinkLayers = Self.structuralLinkLayers(canvas, looks: looks)

        let previousNodeLayers = nodeLayers
        nodeLayers = [:]
        for id in canvas.order {
            let look = looks.nodes[id]!
            var face = NodeFace(canvas.map.nodes[id]!)
            if drawsDark {
                face = DarkMode.face(face, of: canvas.looks.nodes[id]!, on: canvas.looks.background)
            }
            let layer = reused(previousNodeLayers[id], face: face, look: look, frame: canvas.boxes[id]!)
                ?? TextLayer(face: face, look: look, frame: canvas.boxes[id]!)
            layer.hidesText = id == editing
            nodeLayers[id] = layer
        }

        relationshipLayers = [:]
        for link in canvas.map.links {
            guard let curve = canvas.relationshipLinks[link.id] else { continue }
            relationshipLayers[link.id] = Self.relationshipLayers(
                curve: curve, look: looks.links[link.id]!,
                ends: (canvas.sourceArrowheads[link.id]!, canvas.arrowheads[link.id]!)
            )
        }

        let previousCenterTitleLayers = centerTitleLayers
        centerTitleLayers = [:]
        let centerTitleColor = drawsDark ? DarkMode.text(Self.centerTitleColor, over: canvas.looks.background) : Self.centerTitleColor
        for id in canvas.order {
            guard let frame = canvas.centerTitles[id] else { continue }
            let title = canvas.map.nodes[id]!.centerTitle!
            let look = NodeLook(
                color: centerTitleColor, fill: nil, text: centerTitleColor, border: nil, borderWidth: 0,
                shape: .rect, textStyle: .centerTitle
            )
            centerTitleLayers[id] = reused(previousCenterTitleLayers[id], face: NodeFace(title: title), look: look, frame: frame)
                ?? TextLayer(text: title, look: look, frame: frame)
        }

        let previousLinkTextLayers = linkTextLayers
        linkTextLayers = [:]
        let linkTextColor = looks.background.textColor(otherwise: Self.linkTextColor)
        let linkTextLook = NodeLook(
            color: linkTextColor, fill: looks.background, text: linkTextColor, border: nil, borderWidth: 0,
            shape: .rect, textStyle: .linkText
        )
        for link in canvas.map.links {
            guard let frame = canvas.linkTexts[link.id], let text = link.text else { continue }
            linkTextLayers[link.id] = reused(previousLinkTextLayers[link.id], face: NodeFace(title: text), look: linkTextLook, frame: frame)
                ?? TextLayer(text: text, look: linkTextLook, frame: frame)
        }

        foldBadgeLayers = [:]
        for id in canvas.order {
            guard let badge = canvas.foldBadges[id] else { continue }
            foldBadgeLayers[id] = FoldBadgeLayer(count: badge.hiddenCount, color: looks.nodes[id]!.color, frame: badge.frame)
        }

        var stack: [CALayer] = structuralLinkLayers
        stack += canvas.order.map { nodeLayers[$0]! }
        stack += canvas.order.compactMap { foldBadgeLayers[$0] }
        stack += canvas.map.links.compactMap { relationshipLayers[$0.id] }.flatMap { [$0.line, $0.arrowhead] }
        stack += canvas.map.links.compactMap { linkTextLayers[$0.id] }
        stack += canvas.order.compactMap { centerTitleLayers[$0] }
        stack.append(highlightLayer)
        stack.append(selectionLayer)
        stack.append(guideLayer)
        stack.append(selectionRectangleLayer)
        sublayers = stack
        drawSelection()
        drawHighlight()
        CATransaction.commit()
        if let textScale {
            updateTextScale(visible: textScale.visible, magnification: textScale.magnification, backingScale: textScale.backingScale)
        }
    }

    private func reused(_ layer: TextLayer?, face: NodeFace, look: NodeLook, frame: CGRect) -> TextLayer? {
        guard let layer, layer.face == face, layer.look == look else { return nil }
        layer.frame = frame
        return layer
    }

    private struct Stroke: Hashable {
        let color: RGBAColor
        let width: Double
        let tapered: Bool
    }

    /// Links drawn the same way share a layer, in the order their first link has in the map.
    private static func structuralLinkLayers(_ canvas: Canvas, looks: Looks) -> [CAShapeLayer] {
        var paths: [Stroke: CGMutablePath] = [:]
        var order: [Stroke] = []
        for link in canvas.map.links {
            guard let curve = canvas.structuralLinks[link.id] else { continue }
            let look = looks.links[link.id]!
            let stroke = Stroke(color: look.color, width: look.width, tapered: look.tapered)
            if paths[stroke] == nil {
                paths[stroke] = CGMutablePath()
                order.append(stroke)
            }
            if stroke.tapered {
                let source = looks.nodes[link.source]!
                paths[stroke]!.addPath(curve.taperedPath(width: max(source.borderWidth, look.width) * 3))
            } else {
                paths[stroke]!.addPath(curve.path)
            }
        }
        return order.map { stroke in
            let layer = CAShapeLayer()
            layer.path = paths[stroke]
            if stroke.tapered {
                layer.fillColor = stroke.color.cgColor
                layer.strokeColor = nil
            } else {
                layer.fillColor = nil
                layer.strokeColor = stroke.color.cgColor
                layer.lineWidth = stroke.width
            }
            return layer
        }
    }

    private static func relationshipLayers(
        curve: Curve, look: LinkLook, ends: (source: Arrowhead, target: Arrowhead)
    ) -> (line: CAShapeLayer, arrowhead: CAShapeLayer) {
        let line = CAShapeLayer()
        line.path = curve.path
        line.fillColor = nil
        line.strokeColor = look.color.cgColor
        line.lineWidth = look.width
        switch look.pattern {
        case .solid: break
        case .dash: line.lineDashPattern = [6, 4]
        case .dot:
            line.lineDashPattern = [0, NSNumber(value: look.width * 2.5)]
            line.lineCap = .round
        }
        let arrows = CGMutablePath()
        for (shape, tip) in [(look.sourceArrow, ends.source), (look.targetArrow, ends.target)] {
            switch shape {
            case .none:
                break
            case .triangle:
                arrows.addLines(between: [tip.tip, tip.corner1, tip.corner2])
                arrows.closeSubpath()
            case .dot:
                let radius = Canvas.arrowHalfWidth * 0.8
                arrows.addEllipse(in: CGRect(x: tip.tip.x - radius, y: tip.tip.y - radius, width: 2 * radius, height: 2 * radius))
            }
        }
        let arrowhead = CAShapeLayer()
        arrowhead.path = arrows
        arrowhead.fillColor = look.color.cgColor
        return (line, arrowhead)
    }

    public var selection: Set<NodeID> = [] {
        didSet { drawSelection() }
    }

    public var linkSelection: Set<LinkID> = [] {
        didSet { drawSelection() }
    }

    /// Nodes Claude just added or changed, outlined outside the selection's outline.
    public var highlighted: Set<NodeID> = [] {
        didSet { drawHighlight() }
    }

    /// A line over everything: a link being drawn.
    public var guide: (start: CGPoint, end: CGPoint)? {
        didSet {
            guideLayer.path = guide.map { guide in
                let path = CGMutablePath()
                path.addLines(between: [guide.start, guide.end])
                return path
            }
        }
    }

    public var selectionRectangle: CGRect? {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionRectangleLayer.path = selectionRectangle.map { CGPath(rect: $0, transform: nil) }
            CATransaction.commit()
        }
    }

    /// The node whose text an editor on top of the canvas shows instead.
    public var editing: NodeID? {
        didSet {
            for (id, layer) in nodeLayers {
                layer.hidesText = id == editing
            }
        }
    }

    /// Where and how the node's text is drawn, for an editor that has to sit exactly on
    /// it. A run's format is over `font` and `color`.
    public func textArea(of id: NodeID) -> (frame: CGRect, font: TextFont, color: RGBAColor, alignment: TextAlignment)? {
        guard let layer = nodeLayers[id] else { return nil }
        let style = layer.look.textStyle
        return (NodeMeasurer.textFrame(layer.face, style: style, in: layer.frame), style.font, layer.look.text, style.alignment)
    }

    private func drawHighlight() {
        let path = CGMutablePath()
        for id in highlighted {
            guard let box = boxes[id] else { continue }
            path.addPath(CGPath(roundedRect: box.insetBy(dx: -6, dy: -6), cornerWidth: 10, cornerHeight: 10, transform: nil))
        }
        highlightLayer.path = path
    }

    private func drawSelection() {
        let path = CGMutablePath()
        for id in selection {
            guard let box = boxes[id] else { continue }
            path.addPath(CGPath(roundedRect: box.insetBy(dx: -3, dy: -3), cornerWidth: 8, cornerHeight: 8, transform: nil))
        }
        for id in linkSelection {
            guard let curve = curves[id] else { continue }
            path.addPath(curve.path)
        }
        selectionLayer.path = path
    }

    /// Text inside `visible` is drawn again at the scale the zoom needs. Text outside it
    /// keeps its bitmap, unless that bitmap is finer than the screen: otherwise zooming
    /// in and scrolling across a large map would leave every node at the zoomed scale.
    public func updateTextScale(visible: CGRect, magnification: CGFloat, backingScale: CGFloat) {
        textScale = (visible, magnification, backingScale)
        // In a window, a redrawn layer would otherwise animate its scale and fade in its new text.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in Array(nodeLayers.values) + Array(centerTitleLayers.values) + Array(linkTextLayers.values)
            + Array(foldBadgeLayers.values) as [CALayer] {
            let scale = layer.frame.intersects(visible) ? backingScale * magnification : min(layer.contentsScale, backingScale)
            if layer.contentsScale != scale {
                layer.contentsScale = scale
                layer.setNeedsDisplay()
            }
        }
        CATransaction.commit()
    }
}

/// A node's box and face, or a center title.
final class TextLayer: CALayer {
    static let cornerRadius: CGFloat = 6

    let face: NodeFace
    let look: NodeLook
    var text: String { face.title }
    /// Zooming redraws the layer, and decoding is slower than drawing.
    private lazy var image = face.image.flatMap(NodeMeasurer.decode)
    var hidesText = false {
        didSet {
            if hidesText != oldValue {
                setNeedsDisplay()
            }
        }
    }

    init(face: NodeFace, look: NodeLook, frame: CGRect) {
        self.face = face
        self.look = look
        super.init()
        self.frame = frame
        setNeedsDisplay()
    }

    convenience init(text: String, look: NodeLook, frame: CGRect) {
        self.init(face: NodeFace(title: text), look: look, frame: frame)
    }

    override init(layer: Any) {
        let other = layer as! TextLayer
        face = other.face
        look = other.look
        hidesText = other.hidesText
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("TextLayer is not decoded")
    }

    override func draw(in context: CGContext) {
        drawBox(in: context)
        NodeMeasurer.draw(
            face, style: look.textStyle, in: bounds, color: look.text.cgColor, showsText: !hidesText, image: image, context: context
        )
    }

    /// The border is drawn inside the box, so it does not reach past the box the layout measured.
    private func drawBox(in context: CGContext) {
        let inset = look.borderWidth / 2
        let rect = bounds.insetBy(dx: inset, dy: inset)
        if look.shape == .underline {
            guard let border = look.border, look.borderWidth > 0 else { return }
            context.setStrokeColor(border.cgColor)
            context.setLineWidth(look.borderWidth)
            context.strokeLineSegments(between: [CGPoint(x: bounds.minX, y: rect.maxY), CGPoint(x: bounds.maxX, y: rect.maxY)])
            return
        }
        let path: CGPath = switch look.shape {
        case .roundedRect: CGPath(roundedRect: rect, cornerWidth: Self.cornerRadius, cornerHeight: Self.cornerRadius, transform: nil)
        case .rect, .underline: CGPath(rect: rect, transform: nil)
        case .capsule:
            CGPath(roundedRect: rect, cornerWidth: min(rect.width, rect.height) / 2, cornerHeight: min(rect.width, rect.height) / 2, transform: nil)
        case .ellipse: CGPath(ellipseIn: rect, transform: nil)
        }
        if let fill = look.fill {
            context.addPath(path)
            context.setFillColor(fill.cgColor)
            context.fillPath()
        }
        if let border = look.border, look.borderWidth > 0 {
            context.addPath(path)
            context.setStrokeColor(border.cgColor)
            context.setLineWidth(look.borderWidth)
            context.strokePath()
        }
    }
}

/// How many nodes a folded node hides, in a capsule of the color that flowed to it.
final class FoldBadgeLayer: CALayer {
    let count: Int
    let color: RGBAColor

    init(count: Int, color: RGBAColor, frame: CGRect) {
        self.count = count
        self.color = color
        super.init()
        self.frame = frame
        setNeedsDisplay()
    }

    override init(layer: Any) {
        let other = layer as! FoldBadgeLayer
        count = other.count
        color = other.color
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("FoldBadgeLayer is not decoded")
    }

    override func draw(in context: CGContext) {
        let radius = bounds.height / 2
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(color.cgColor)
        context.fillPath()
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(count)", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): NodeMeasurer.font(TextFont(size: Canvas.badgeFontSize, weight: 600)),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): RGBAColor.white.cgColor,
        ]))
        let glyphs = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.textMatrix = .identity
        context.translateBy(x: bounds.midX - glyphs.midX, y: bounds.midY + glyphs.midY)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
    }
}

extension RGBAColor {
    /// Colors are sRGB, as in XMind's hex codes.
    public var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

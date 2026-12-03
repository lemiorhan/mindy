import CoreGraphics
import Foundation
import QuartzCore

/// The canvas as Core Animation layers, one for each node, so zooming scales what is
/// already drawn. Expects a host whose y grows downward, like a flipped NSView's layer.
public final class CanvasLayer: CALayer {
    /// Colors stand in for the theme until themes arrive (T10).
    private enum Colors {
        static let structuralLink = CGColor(red: 0.55, green: 0.6, blue: 0.68, alpha: 1)
        static let relationshipLink = CGColor(red: 0.85, green: 0.42, blue: 0.2, alpha: 1)
        static let centerFill = CGColor(red: 0.2, green: 0.29, blue: 0.43, alpha: 1)
        static let centerText = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        static let mainFill = CGColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 1)
        static let mainBorder = CGColor(red: 0.55, green: 0.62, blue: 0.72, alpha: 1)
        static let text = CGColor(red: 0.13, green: 0.15, blue: 0.18, alpha: 1)
        static let centerTitle = CGColor(red: 0.42, green: 0.45, blue: 0.5, alpha: 1)
        static let selection = CGColor(red: 0.04, green: 0.52, blue: 1, alpha: 1)
    }

    private(set) var boxes: [NodeID: CGRect] = [:]
    private(set) var nodeLayers: [NodeID: TextLayer] = [:]
    private(set) var centerTitleLayers: [NodeID: TextLayer] = [:]
    private(set) var relationshipLayers: [LinkID: (line: CAShapeLayer, arrowhead: CAShapeLayer)] = [:]
    let structuralLinkLayer = CAShapeLayer()
    let selectionLayer = CAShapeLayer()
    let guideLayer = CAShapeLayer()
    private var curves: [LinkID: Curve] = [:]
    private var textScale: (visible: CGRect, magnification: CGFloat, backingScale: CGFloat)?

    public convenience init(canvas: Canvas) {
        self.init()
        structuralLinkLayer.fillColor = nil
        structuralLinkLayer.strokeColor = Colors.structuralLink
        structuralLinkLayer.lineWidth = 1.5
        selectionLayer.fillColor = nil
        selectionLayer.strokeColor = Colors.selection
        selectionLayer.lineWidth = 2
        guideLayer.fillColor = nil
        guideLayer.strokeColor = Colors.selection
        guideLayer.lineWidth = 2
        update(to: canvas)
    }

    /// Keeps the layer of every node and center title whose text and look did not
    /// change, so after an edit only those are drawn again. Layers are stacked in the
    /// same order as a canvas layer built from scratch.
    public func update(to canvas: Canvas) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        boxes = canvas.boxes
        curves = canvas.structuralLinks.merging(canvas.relationshipLinks) { first, _ in first }
        dragged = nil

        let structuralPath = CGMutablePath()
        for curve in canvas.structuralLinks.values {
            structuralPath.addPath(curve.path)
        }
        structuralLinkLayer.path = structuralPath

        let previousNodeLayers = nodeLayers
        nodeLayers = [:]
        for id in canvas.order {
            let level = canvas.levels[id]!
            let layer = reused(previousNodeLayers[id], text: canvas.map.nodes[id]!.title, style: .node(level), frame: canvas.boxes[id]!)
                ?? Self.nodeLayer(text: canvas.map.nodes[id]!.title, level: level, frame: canvas.boxes[id]!)
            layer.hidesText = id == editing
            nodeLayers[id] = layer
        }

        relationshipLayers = [:]
        for link in canvas.map.links {
            guard let curve = canvas.relationshipLinks[link.id] else { continue }
            relationshipLayers[link.id] = Self.relationshipLayers(curve: curve, arrowhead: canvas.arrowheads[link.id]!)
        }

        let previousCenterTitleLayers = centerTitleLayers
        centerTitleLayers = [:]
        for id in canvas.order {
            guard let frame = canvas.centerTitles[id] else { continue }
            let title = canvas.map.nodes[id]!.centerTitle!
            centerTitleLayers[id] = reused(previousCenterTitleLayers[id], text: title, style: .centerTitle, frame: frame)
                ?? TextLayer(text: title, style: .centerTitle, color: Colors.centerTitle, frame: frame)
        }

        var stack: [CALayer] = [structuralLinkLayer]
        stack += canvas.order.map { nodeLayers[$0]! }
        stack += canvas.map.links.compactMap { relationshipLayers[$0.id] }.flatMap { [$0.line, $0.arrowhead] }
        stack += canvas.order.compactMap { centerTitleLayers[$0] }
        stack.append(selectionLayer)
        stack.append(guideLayer)
        sublayers = stack
        drawSelection()
        CATransaction.commit()
        if let textScale {
            updateTextScale(visible: textScale.visible, magnification: textScale.magnification, backingScale: textScale.backingScale)
        }
    }

    private func reused(_ layer: TextLayer?, text: String, style: NodeMeasurer.TextStyle, frame: CGRect) -> TextLayer? {
        guard let layer, layer.text == text, layer.textStyle == style else { return nil }
        layer.frame = frame
        return layer
    }

    private static func nodeLayer(text: String, level: Level, frame: CGRect) -> TextLayer {
        let layer = TextLayer(text: text, style: .node(level), color: level == .center ? Colors.centerText : Colors.text, frame: frame)
        layer.cornerRadius = 6
        switch level {
        case .center:
            layer.backgroundColor = Colors.centerFill
        case .main, .free:
            layer.backgroundColor = Colors.mainFill
            layer.borderColor = Colors.mainBorder
            layer.borderWidth = 1
        case .sub:
            break
        }
        return layer
    }

    private static func relationshipLayers(curve: Curve, arrowhead tip: Arrowhead) -> (line: CAShapeLayer, arrowhead: CAShapeLayer) {
        let line = CAShapeLayer()
        line.path = curve.path
        line.fillColor = nil
        line.strokeColor = Colors.relationshipLink
        line.lineWidth = 1
        line.lineDashPattern = [6, 4]
        let triangle = CGMutablePath()
        triangle.addLines(between: [tip.tip, tip.corner1, tip.corner2])
        triangle.closeSubpath()
        let arrowhead = CAShapeLayer()
        arrowhead.path = triangle
        arrowhead.fillColor = Colors.relationshipLink
        return (line, arrowhead)
    }

    public var selection: Set<NodeID> = [] {
        didSet { drawSelection() }
    }

    public var linkSelection: Set<LinkID> = [] {
        didSet { drawSelection() }
    }

    /// A line over everything: where a dragged node would go, or a link being drawn.
    public var guide: (start: CGPoint, end: CGPoint)? {
        didSet {
            guideLayer.path = guide.map { guide in
                let path = CGMutablePath()
                path.addLines(between: [guide.start, guide.end])
                return path
            }
        }
    }

    /// Shows a node moved by `offset` while it is dragged. `update(to:)` ends it, since
    /// the map the drag changes puts the node in its new place.
    public var dragged: (node: NodeID, offset: CGSize)? {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for id in [oldValue?.node, dragged?.node].compactMap({ $0 }) {
                if let box = box(of: id) {
                    nodeLayers[id]?.frame = box
                }
            }
            drawSelection()
            CATransaction.commit()
        }
    }

    private func box(of id: NodeID) -> CGRect? {
        guard let box = boxes[id] else { return nil }
        guard let dragged, dragged.node == id else { return box }
        return box.offsetBy(dx: dragged.offset.width, dy: dragged.offset.height)
    }

    /// The node whose text an editor on top of the canvas shows instead.
    public var editing: NodeID? {
        didSet {
            for (id, layer) in nodeLayers {
                layer.hidesText = id == editing
            }
        }
    }

    /// Where the node's text is drawn, for an editor that has to sit exactly on it.
    public func textArea(of id: NodeID) -> (frame: CGRect, fontSize: CGFloat, color: CGColor)? {
        guard let layer = nodeLayers[id] else { return nil }
        let padding = layer.textStyle.padding
        return (layer.frame.insetBy(dx: padding.width, dy: padding.height), layer.textStyle.fontSize, layer.color)
    }

    private func drawSelection() {
        let path = CGMutablePath()
        for id in selection {
            guard let box = box(of: id) else { continue }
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
        for layer in Array(nodeLayers.values) + Array(centerTitleLayers.values) {
            let scale = layer.frame.intersects(visible) ? backingScale * magnification : min(layer.contentsScale, backingScale)
            if layer.contentsScale != scale {
                layer.contentsScale = scale
                layer.setNeedsDisplay()
            }
        }
        CATransaction.commit()
    }
}

final class TextLayer: CALayer {
    let text: String
    let textStyle: NodeMeasurer.TextStyle
    let color: CGColor
    var hidesText = false {
        didSet {
            if hidesText != oldValue {
                setNeedsDisplay()
            }
        }
    }

    init(text: String, style: NodeMeasurer.TextStyle, color: CGColor, frame: CGRect) {
        self.text = text
        textStyle = style
        self.color = color
        super.init()
        self.frame = frame
        setNeedsDisplay()
    }

    override init(layer: Any) {
        let other = layer as! TextLayer
        text = other.text
        textStyle = other.textStyle
        color = other.color
        hidesText = other.hidesText
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("TextLayer is not decoded")
    }

    override func draw(in context: CGContext) {
        if !hidesText {
            NodeMeasurer.draw(text, style: textStyle, in: bounds, color: color, context: context)
        }
    }
}

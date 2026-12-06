import CoreGraphics

/// The whole canvas drawn small: each node a box in its fill, or in its flow color when
/// it has no fill, without text. y grows down here as on the canvas.
public struct Minimap: Sendable {
    public struct Box: Hashable, Sendable {
        public let frame: CGRect
        public let color: RGBAColor
    }

    /// In the canvas's drawing order, so a later node covers an earlier one here too.
    public let boxes: [Box]
    private let scale: CGFloat
    /// Where the canvas's origin lands.
    private let offset: CGPoint

    /// The canvas fills as much of `size` as it can, in its middle.
    public init(canvas: Canvas, size: CGSize) {
        let bounds = canvas.bounds.isNull ? CGRect.zero : canvas.bounds
        let scale: CGFloat = bounds.isEmpty ? 1 : min(size.width / bounds.width, size.height / bounds.height)
        let left: CGFloat = (size.width - bounds.width * scale) / 2
        let top: CGFloat = (size.height - bounds.height * scale) / 2
        let offset = CGPoint(x: left - bounds.minX * scale, y: top - bounds.minY * scale)
        self.scale = scale
        self.offset = offset
        boxes = canvas.order.map { id in
            let look = canvas.looks.nodes[id]!
            return Box(frame: Self.frame(of: canvas.boxes[id]!, scale: scale, offset: offset), color: look.fill ?? look.color)
        }
    }

    public func frame(of canvasRect: CGRect) -> CGRect {
        Self.frame(of: canvasRect, scale: scale, offset: offset)
    }

    public func canvasPoint(at point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - offset.x) / scale, y: (point.y - offset.y) / scale)
    }

    private static func frame(of rect: CGRect, scale: CGFloat, offset: CGPoint) -> CGRect {
        CGRect(x: rect.minX * scale + offset.x, y: rect.minY * scale + offset.y, width: rect.width * scale, height: rect.height * scale)
    }
}

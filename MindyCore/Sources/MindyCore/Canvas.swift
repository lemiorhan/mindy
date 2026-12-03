import CoreGraphics
import Foundation

/// A link's line. Elbows turn at the two control points, so every shape stays inside
/// the hull of the four points.
public struct Curve: Equatable, Sendable {
    public var start: CGPoint
    public var control1: CGPoint
    public var control2: CGPoint
    public var end: CGPoint
    public var shape: LinkShape = .curve

    static let elbowRadius: CGFloat = 8

    var hull: CGRect {
        [control1, control2, end].reduce(CGRect(origin: start, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    var path: CGPath {
        let path = CGMutablePath()
        path.move(to: start)
        switch shape {
        case .curve:
            path.addCurve(to: end, control1: control1, control2: control2)
        case .straight:
            path.addLine(to: end)
        case .elbow:
            path.addLines(between: [start, control1, control2, end])
        case .roundedElbow:
            let first = min(Self.elbowRadius, distance(start, control1) / 2, distance(control1, control2) / 2)
            let second = min(Self.elbowRadius, distance(control1, control2) / 2, distance(control2, end) / 2)
            if first > 0 {
                path.addArc(tangent1End: control1, tangent2End: control2, radius: first)
            }
            if second > 0 {
                path.addArc(tangent1End: control2, tangent2End: end, radius: second)
            }
            path.addLine(to: end)
        }
        return path
    }

    /// Filled instead of stroked: as wide as `width` at the start, a point at the end.
    func taperedPath(width: CGFloat) -> CGPath {
        let from = [control1, control2, end].first { $0 != start } ?? CGPoint(x: start.x + 1, y: start.y)
        let length = distance(start, from)
        let normal = CGPoint(x: -(from.y - start.y) / length * width / 2, y: (from.x - start.x) / length * width / 2)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: start.x + normal.x, y: start.y + normal.y))
        path.addCurve(to: end, control1: CGPoint(x: control1.x + normal.x / 2, y: control1.y + normal.y / 2), control2: control2)
        path.addCurve(
            to: CGPoint(x: start.x - normal.x, y: start.y - normal.y),
            control1: control2, control2: CGPoint(x: control1.x - normal.x / 2, y: control1.y - normal.y / 2)
        )
        path.closeSubpath()
        return path
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(b.x - a.x, b.y - a.y)
    }
}

public struct Arrowhead: Equatable, Sendable {
    public var tip: CGPoint
    public var corner1: CGPoint
    public var corner2: CGPoint
}

/// Where everything the canvas shows sits, with y growing downward. Nodes the
/// folding hides have no box, and a link is drawn only when both its ends have one.
public struct Canvas: Sendable {
    static let centerTitleGap: CGFloat = 6
    static let arrowLength: CGFloat = 10
    static let arrowHalfWidth: CGFloat = 5
    /// XMind's own default, from its renderer. Before it, XMind tries a curve of its
    /// own for a relationship without control points; Mindy does not.
    static let defaultControlPoint = ControlPoint.polar(amount: 0.33, angle: .pi / 6)

    public let map: MindMap
    public let looks: Looks
    public let boxes: [NodeID: CGRect]
    public let centerTitles: [NodeID: CGRect]
    public let structuralLinks: [LinkID: Curve]
    public let relationshipLinks: [LinkID: Curve]
    /// At the target end, and at the source end the same way round.
    public let arrowheads: [LinkID: Arrowhead]
    public let sourceArrowheads: [LinkID: Arrowhead]
    /// Holds every box, center title and curve. Null when the map is empty.
    public let bounds: CGRect
    /// Later nodes are drawn over earlier ones.
    let order: [NodeID]
    /// The nodes that lay their targets out below them.
    let downward: Set<NodeID>

    public init(map: MindMap, measurer: inout NodeMeasurer) {
        let looks = map.looks()
        let sizes = measurer.sizes(of: map, styles: looks.nodes.mapValues(\.textStyle))
        self.init(map: map, looks: looks, sizes: sizes, centerTitleSizes: measurer.centerTitleSizes(of: map))
    }

    init(map: MindMap, sizes: [NodeID: CGSize], centerTitleSizes: [NodeID: CGSize]) {
        self.init(map: map, looks: map.looks(), sizes: sizes, centerTitleSizes: centerTitleSizes)
    }

    private init(map: MindMap, looks: Looks, sizes: [NodeID: CGSize], centerTitleSizes: [NodeID: CGSize]) {
        let arrangement = map.arrangement(sizes: sizes)
        let boxes = arrangement.places.reduce(into: [NodeID: CGRect]()) { boxes, place in
            let size = sizes[place.key]!
            boxes[place.key] = CGRect(x: place.value.x - size.width / 2, y: place.value.y - size.height / 2, width: size.width, height: size.height)
        }
        var centerTitles: [NodeID: CGRect] = [:]
        for (id, size) in centerTitleSizes {
            guard let box = boxes[id] else { continue }
            centerTitles[id] = CGRect(x: box.midX - size.width / 2, y: box.minY - Self.centerTitleGap - size.height, width: size.width, height: size.height)
        }
        var structuralLinks: [LinkID: Curve] = [:]
        var relationshipLinks: [LinkID: Curve] = [:]
        var arrowheads: [LinkID: Arrowhead] = [:]
        var sourceArrowheads: [LinkID: Arrowhead] = [:]
        for link in map.links {
            guard let source = boxes[link.source], let target = boxes[link.target] else { continue }
            if link.isStructural {
                var curve = arrangement.downward.contains(link.source)
                    ? Self.downwardCurve(from: source, to: target)
                    : Self.structuralCurve(
                        from: source, to: target, fromCenter: map.nodes[link.source]!.isCenter,
                        sourceUnderlined: looks.nodes[link.source]!.shape == .underline,
                        targetUnderlined: looks.nodes[link.target]!.shape == .underline
                    )
                curve.shape = looks.links[link.id]!.shape
                structuralLinks[link.id] = curve
            } else {
                let curve = Self.relationshipCurve(link, from: source, to: target)
                relationshipLinks[link.id] = curve
                arrowheads[link.id] = Self.arrowhead(at: curve)
                sourceArrowheads[link.id] = Self.arrowhead(
                    at: Curve(start: curve.end, control1: curve.control2, control2: curve.control1, end: curve.start)
                )
            }
        }
        var bounds = (Array(boxes.values) + Array(centerTitles.values)).reduce(CGRect.null) { $0.union($1) }
        for curve in Array(structuralLinks.values) + Array(relationshipLinks.values) {
            bounds = bounds.union(curve.hull)
        }
        self.map = map
        self.looks = looks
        self.boxes = boxes
        self.centerTitles = centerTitles
        self.structuralLinks = structuralLinks
        self.relationshipLinks = relationshipLinks
        self.arrowheads = arrowheads
        self.sourceArrowheads = sourceArrowheads
        self.bounds = bounds
        order = boxes.keys.sorted { $0.value < $1.value }
        downward = arrangement.downward
    }

    /// The node drawn on top at `point`.
    public func node(at point: CGPoint) -> NodeID? {
        order.last(where: { boxes[$0]!.contains(point) })
    }

    /// From the side of the source that faces the target to the near side of the target.
    /// A link from a center starts at its middle, under its box. A link from or to an
    /// underlined node meets the underline's end.
    static func structuralCurve(
        from source: CGRect, to target: CGRect, fromCenter: Bool = false, sourceUnderlined: Bool = false,
        targetUnderlined: Bool = false
    ) -> Curve {
        let rightward = target.midX >= source.midX
        let start = CGPoint(
            x: fromCenter ? source.midX : rightward ? source.maxX : source.minX,
            y: sourceUnderlined && !fromCenter ? source.maxY : source.midY
        )
        let end = CGPoint(x: rightward ? target.minX : target.maxX, y: targetUnderlined ? target.maxY : target.midY)
        let middle = ((rightward ? source.maxX : source.minX) + end.x) / 2
        return Curve(start: start, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y), end: end)
    }

    /// From the bottom of the source to the top of a target the org-chart put below it.
    static func downwardCurve(from source: CGRect, to target: CGRect) -> Curve {
        let start = CGPoint(x: source.midX, y: source.maxY)
        let end = CGPoint(x: target.midX, y: target.minY)
        let middle = (start.y + end.y) / 2
        return Curve(start: start, control1: CGPoint(x: start.x, y: middle), control2: CGPoint(x: end.x, y: middle), end: end)
    }

    /// Follows XMind's renderer. An end with an offset control point leaves its node
    /// toward that point; any other end leaves toward the middle of the other node.
    static func relationshipCurve(_ link: Link, from source: CGRect, to target: CGRect) -> Curve {
        let sourceMiddle = CGPoint(x: source.midX, y: source.midY)
        let targetMiddle = CGPoint(x: target.midX, y: target.midY)
        let sourcePoint = link.sourceControlPoint ?? defaultControlPoint
        let targetPoint = link.targetControlPoint ?? defaultControlPoint
        let start = border(of: source, toward: offsetPoint(sourcePoint, from: sourceMiddle) ?? targetMiddle)
        let end = border(of: target, toward: offsetPoint(targetPoint, from: targetMiddle) ?? sourceMiddle)
        return Curve(
            start: start,
            control1: offsetPoint(sourcePoint, from: sourceMiddle) ?? polarPoint(sourcePoint, from: start, toward: end),
            control2: offsetPoint(targetPoint, from: targetMiddle) ?? polarPoint(targetPoint, from: end, toward: start),
            end: end
        )
    }

    private static func offsetPoint(_ point: ControlPoint, from middle: CGPoint) -> CGPoint? {
        guard case .offset(let offset) = point else { return nil }
        return CGPoint(x: middle.x + offset.x, y: middle.y + offset.y)
    }

    private static func polarPoint(_ point: ControlPoint, from start: CGPoint, toward end: CGPoint) -> CGPoint {
        guard case .polar(let amount, let angle) = point else { preconditionFailure("\(point) is not polar") }
        let dx = (end.x - start.x) * amount
        let dy = (end.y - start.y) * amount
        return CGPoint(x: start.x + dx * cos(angle) - dy * sin(angle), y: start.y + dx * sin(angle) + dy * cos(angle))
    }

    /// Where the ray from the middle of `box` through `point` leaves the box. A point
    /// at the middle counts as straight below it, as in XMind.
    static func border(of box: CGRect, toward point: CGPoint) -> CGPoint {
        let dx = point.x - box.midX
        var dy = point.y - box.midY
        if dx == 0 && dy == 0 {
            dy = 1
        }
        let scale = min(dx == 0 ? .infinity : box.width / 2 / abs(dx), dy == 0 ? .infinity : box.height / 2 / abs(dy))
        return CGPoint(x: box.midX + dx * scale, y: box.midY + dy * scale)
    }

    /// Points along the curve's direction at its end, which is the line from the last
    /// of its other points that differs from the end.
    static func arrowhead(at curve: Curve) -> Arrowhead {
        let from = [curve.control2, curve.control1, curve.start].first { $0 != curve.end } ?? CGPoint(x: curve.end.x, y: curve.end.y - 1)
        let length = hypot(curve.end.x - from.x, curve.end.y - from.y)
        let ux = (curve.end.x - from.x) / length
        let uy = (curve.end.y - from.y) / length
        let base = CGPoint(x: curve.end.x - ux * arrowLength, y: curve.end.y - uy * arrowLength)
        return Arrowhead(
            tip: curve.end,
            corner1: CGPoint(x: base.x + uy * arrowHalfWidth, y: base.y - ux * arrowHalfWidth),
            corner2: CGPoint(x: base.x - uy * arrowHalfWidth, y: base.y + ux * arrowHalfWidth)
        )
    }
}

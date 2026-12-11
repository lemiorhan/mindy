import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import MindyCore

private let nodeSize = CGSize(width: 100, height: 40)

/// A center at the origin and a free node at `place`, with a relationship link from the
/// center to the free node.
private func relationship(to place: CGPoint, _ source: ControlPoint?, _ target: ControlPoint?) -> MindMap {
    var map = MindMap()
    let center = map.addFreeNode(at: .zero)
    map.markCenter(center, places: [:])
    let other = map.addFreeNode(at: place)
    _ = try! map.drawLink(from: center, to: other)
    map.links[0].sourceControlPoint = source
    map.links[0].targetControlPoint = target
    return map
}

/// Every node is 100 by 40.
private func canvas(_ map: MindMap, centerTitleSizes: [NodeID: CGSize] = [:]) -> Canvas {
    Canvas(map: map, sizes: map.nodes.mapValues { _ in nodeSize }, centerTitleSizes: centerTitleSizes)
}

private func onlyRelationship(_ canvas: Canvas) throws -> (curve: Curve, arrowhead: Arrowhead) {
    try #require(canvas.relationshipLinks.count == 1)
    let (id, curve) = canvas.relationshipLinks.first!
    return (curve, try #require(canvas.arrowheads[id]))
}

private func close(_ a: CGPoint, _ b: CGPoint) -> Bool {
    abs(a.x - b.x) < 0.0001 && abs(a.y - b.y) < 0.0001
}

private func close(_ a: Curve, _ b: Curve) -> Bool {
    close(a.start, b.start) && close(a.control1, b.control1) && close(a.control2, b.control2) && close(a.end, b.end)
}

private func close(_ a: Arrowhead, tip: CGPoint, corners: (CGPoint, CGPoint)) -> Bool {
    close(a.tip, tip) && (
        (close(a.corner1, corners.0) && close(a.corner2, corners.1)) || (close(a.corner1, corners.1) && close(a.corner2, corners.0))
    )
}

@Suite("Canvas")
struct CanvasTests {
    @Test func eachVisibleNodeHasABoxAroundItsPlaceAndOnlyLinksBetweenTwoBoxesAreDrawn() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let right = map.tab(from: center)
        map.pin(right, at: CGPoint(x: 300, y: 100))
        let left = map.tab(from: center)
        map.pin(left, at: CGPoint(x: -300, y: 100))
        let hidden = map.tab(from: right)
        _ = try map.drawLink(from: hidden, to: left)
        map.setFolded(true, node: right)
        let linkTo = { (node: NodeID) in try #require(map.links.first { $0.target == node && $0.isStructural }).id }

        let canvas = canvas(map)

        #expect(canvas.boxes == [
            center: CGRect(x: -50, y: -20, width: 100, height: 40),
            right: CGRect(x: 250, y: 80, width: 100, height: 40),
            left: CGRect(x: -350, y: 80, width: 100, height: 40),
        ])
        #expect(canvas.structuralLinks == [
            try linkTo(right): Curve(start: CGPoint(x: 0, y: 0), control1: CGPoint(x: 150, y: 0), control2: CGPoint(x: 150, y: 100), end: CGPoint(x: 250, y: 100)),
            try linkTo(left): Curve(start: CGPoint(x: 0, y: 0), control1: CGPoint(x: -150, y: 0), control2: CGPoint(x: -150, y: 100), end: CGPoint(x: -250, y: 100)),
        ])
        #expect(canvas.relationshipLinks.isEmpty)
        #expect(canvas.arrowheads.isEmpty)
    }

    /// Points on a link from (0, 0) to (100, 100) whose control points turn it at x 50:
    /// on its first leg (25, 0), the corner (50, 0), its middle (50, 50) and the
    /// diagonal (25, 25).
    @Test(arguments: [
        (LinkShape.curve, [false, false, true, false]),
        (.straight, [false, false, true, true]),
        (.elbow, [true, true, true, false]),
        (.roundedElbow, [true, false, true, false]),
    ])
    func eachLinkShapeRunsThroughItsOwnPoints(shape: LinkShape, onLine: [Bool]) {
        let curve = Curve(
            start: .zero, control1: CGPoint(x: 50, y: 0), control2: CGPoint(x: 50, y: 100), end: CGPoint(x: 100, y: 100), shape: shape
        )
        let line = curve.path.copy(strokingWithWidth: 2, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
        let points = [CGPoint(x: 25, y: 0), CGPoint(x: 50, y: 0), CGPoint(x: 50, y: 50), CGPoint(x: 25, y: 25)]
        #expect(points.map { line.contains($0) } == onLine)
    }

    @Test func aTaperedLinkNarrowsFromItsWidthAtTheStartToAPointAtTheEnd() {
        let curve = Curve(start: .zero, control1: CGPoint(x: 50, y: 0), control2: CGPoint(x: 50, y: 0), end: CGPoint(x: 100, y: 0))
        let path = curve.taperedPath(width: 6)
        #expect(path.contains(CGPoint(x: 1, y: 2.5)))
        #expect(path.contains(CGPoint(x: 1, y: -2.5)))
        #expect(!path.contains(CGPoint(x: 1, y: 3.5)))
        #expect(!path.contains(CGPoint(x: 99, y: 1)))
    }

    /// The free node's box is (-50, -20, 100, 40) and the pinned one's (250, 80, 100, 40).
    @Test func aLinkLeavesAndMeetsAnUnderlinedNodeAtItsUnderline() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let pinned = map.tab(from: free)
        map.pin(pinned, at: CGPoint(x: 300, y: 100))
        let link = try #require(map.links.first { $0.isStructural }).id
        let boxed = try #require(canvas(map).structuralLinks[link])
        for id in [free, pinned] {
            var style = map.nodes[id]!.style
            style.shape = .underline
            map.setStyle(style, of: id)
        }
        let underlined = try #require(canvas(map).structuralLinks[link])
        #expect([boxed.start, boxed.end] == [CGPoint(x: 50, y: 0), CGPoint(x: 250, y: 100)])
        #expect([underlined.start, underlined.end] == [CGPoint(x: 50, y: 20), CGPoint(x: 250, y: 120)])
    }

    /// The source's box ends at y 20, and the org-chart starts the row 32 lower. The
    /// pinned target's box starts at y 180.
    @Test func aLinkFromAnOrgChartLeavesTheBottomOfItsSourceForTheTopOfItsTarget() throws {
        var map = MindMap()
        let source = map.addFreeNode(at: .zero)
        try map.setOwnLayout(.orgChart, of: source)
        let below = map.tab(from: source)
        let pinned = map.tab(from: source)
        map.pin(pinned, at: CGPoint(x: 300, y: 200))
        let linkTo = { (node: NodeID) in try #require(map.links.first { $0.target == node }).id }

        let canvas = canvas(map)

        #expect(canvas.boxes[below] == CGRect(x: -50, y: 52, width: 100, height: 40))
        #expect(canvas.structuralLinks == [
            try linkTo(below): Curve(start: CGPoint(x: 0, y: 20), control1: CGPoint(x: 0, y: 36), control2: CGPoint(x: 0, y: 36), end: CGPoint(x: 0, y: 52)),
            try linkTo(pinned): Curve(start: CGPoint(x: 0, y: 20), control1: CGPoint(x: 0, y: 100), control2: CGPoint(x: 300, y: 100), end: CGPoint(x: 300, y: 180)),
        ])
    }

    /// Expected values follow XMind's renderer: an offset is added to the middle of the
    /// end's node, and the curve leaves the node toward it.
    @Test func offsetControlPointsSitAtTheirOffsetFromTheMiddleOfTheirNode() throws {
        let map = relationship(to: CGPoint(x: 300, y: 0), .offset(CGPoint(x: 0, y: -100)), .offset(CGPoint(x: 0, y: -100)))
        let (curve, arrowhead) = try onlyRelationship(canvas(map))
        #expect(curve == Curve(start: CGPoint(x: 0, y: -20), control1: CGPoint(x: 0, y: -100), control2: CGPoint(x: 300, y: -100), end: CGPoint(x: 300, y: -20)))
        #expect(close(arrowhead, tip: CGPoint(x: 300, y: -20), corners: (CGPoint(x: 295, y: -30), CGPoint(x: 305, y: -30))))
    }

    /// A polar point scales the line between where the curve leaves both nodes and turns
    /// it clockwise on screen. Without a control point XMind uses amount 0.33 and 30°.
    @Test func polarControlPointsScaleAndTurnTheLineBetweenTheEnds() throws {
        let map = relationship(to: CGPoint(x: 300, y: 0), .polar(amount: 0.5, angle: .pi / 2), nil)
        let (curve, arrowhead) = try onlyRelationship(canvas(map))
        let expected = Curve(
            start: CGPoint(x: 50, y: 0),
            control1: CGPoint(x: 50, y: 100),
            control2: CGPoint(x: 250 - 66 * 0.8660254037844386, y: -33),
            end: CGPoint(x: 250, y: 0)
        )
        #expect(close(curve, expected), "\(curve)")
        let base = CGPoint(x: 250 - 8.660254037844386, y: -5)
        #expect(close(arrowhead, tip: CGPoint(x: 250, y: 0), corners: (
            CGPoint(x: base.x + 2.5, y: base.y - 4.330127018922193), CGPoint(x: base.x - 2.5, y: base.y + 4.330127018922193)
        )), "\(arrowhead)")
    }

    @Test func eachEndOfARelationshipResolvesItsOwnFormAgainstWhereTheOtherEndLeaves() throws {
        let map = relationship(to: CGPoint(x: 300, y: 0), .offset(CGPoint(x: 0, y: 100)), .polar(amount: 0.5, angle: 0))
        let (curve, _) = try onlyRelationship(canvas(map))
        #expect(close(curve, Curve(start: CGPoint(x: 0, y: 20), control1: CGPoint(x: 0, y: 100), control2: CGPoint(x: 125, y: 10), end: CGPoint(x: 250, y: 0))), "\(curve)")
    }

    @Test func aRelationshipEndWhoseControlPointIsTheMiddleOfItsNodeLeavesStraightDown() throws {
        let map = relationship(to: CGPoint(x: 300, y: 0), .offset(.zero), nil)
        let (curve, _) = try onlyRelationship(canvas(map))
        #expect(curve.start == CGPoint(x: 0, y: 20))
        #expect(curve.control1 == .zero)
    }

    @Test func anArrowheadOnACurveWithNoLengthPointsDown() {
        let point = CGPoint(x: 0, y: 20)
        let arrowhead = Canvas.arrowhead(at: Curve(start: point, control1: point, control2: point, end: point))
        #expect(close(arrowhead, tip: point, corners: (CGPoint(x: -5, y: 10), CGPoint(x: 5, y: 10))))
    }

    @Test func aCenterTitleSitsCenteredAboveItsCenter() {
        var map = MindMap()
        let center = map.addFreeNode(at: CGPoint(x: 10, y: 10))
        map.markCenter(center, places: [:])
        try! map.setCenterTitle("Plan", of: center)
        let canvas = canvas(map, centerTitleSizes: [center: CGSize(width: 60, height: 18)])
        #expect(canvas.centerTitles == [center: CGRect(x: -20, y: -10 - 6 - 18, width: 60, height: 18)])
    }

    /// The second node is drawn clear below the first, its box from y 25 to 65.
    @Test func aNodePutOverAnotherIsDrawnAndFoundClearOfIt() {
        var map = MindMap()
        let first = map.addFreeNode(at: .zero)
        let second = map.addFreeNode(at: CGPoint(x: 30, y: 0))
        let canvas = canvas(map)
        #expect(canvas.boxes[second] == CGRect(x: -20, y: 25, width: 100, height: 40))
        #expect(canvas.node(at: CGPoint(x: 10, y: 0)) == first)
        #expect(canvas.node(at: CGPoint(x: 10, y: 22)) == nil)
        #expect(canvas.node(at: CGPoint(x: 10, y: 30)) == second)
    }

    /// The center's box is (-50, -20, 100, 40) and the right node's (250, 80, 100, 40).
    @Test func aSelectionRectangleTouchesTheNodesOnScreenItReaches() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let right = map.tab(from: center)
        map.pin(right, at: CGPoint(x: 300, y: 100))
        let folded = map.tab(from: right)
        map.setFolded(true, node: right)
        let canvas = canvas(map)

        #expect(canvas.nodes(in: CGRect(x: -1000, y: -1000, width: 2000, height: 2000)) == [center, right])
        #expect(canvas.nodes(in: CGRect(x: 40, y: 10, width: 20, height: 5)) == [center])
        #expect(canvas.nodes(in: CGRect(x: 349, y: 119, width: 500, height: 500)) == [right])
        #expect(canvas.nodes(in: CGRect(x: 60, y: 30, width: 180, height: 40)).isEmpty)
        #expect(!canvas.nodes(in: .infinite).contains(folded))
    }

    @Test func theBoundsHoldEveryBoxCenterTitleAndCurve() {
        var map = relationship(to: CGPoint(x: 300, y: 0), .offset(CGPoint(x: 0, y: -100)), .offset(CGPoint(x: 400, y: 0)))
        let center = map.nodes.values.first(where: \.isCenter)!.id
        try! map.setCenterTitle("Plan", of: center)
        let canvas = canvas(map, centerTitleSizes: [center: CGSize(width: 300, height: 18)])
        #expect(canvas.bounds == CGRect(x: -150, y: -100, width: 850, height: 120))
        #expect(Canvas(map: MindMap(), sizes: [:], centerTitleSizes: [:]).bounds.isNull)
    }

    @Test func aFoldedNodeShowsHowManyNodesItHidesOnTheSideItsTargetsGo() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let right = map.tab(from: center)
        let left = map.tab(from: center)
        try map.setOwnLayout(.map(.unbalanced(rightCount: 1)), of: center)
        map.tab(from: map.tab(from: right))
        map.tab(from: right)
        map.tab(from: left)
        let chart = map.addFreeNode(at: CGPoint(x: 0, y: 600))
        try map.setOwnLayout(.orgChart, of: chart)
        map.tab(from: chart)
        let leftward = map.addFreeNode(at: CGPoint(x: 0, y: 1200))
        try map.setOwnLayout(.logicLeft, of: leftward)
        map.tab(from: leftward)
        let rightward = map.addFreeNode(at: CGPoint(x: 0, y: 1800))
        let turned = map.tab(from: rightward)
        try map.setOwnLayout(.logicLeft, of: turned)
        map.tab(from: turned)
        let hub = map.addFreeNode(at: CGPoint(x: 0, y: 2400))
        try map.setOwnLayout(.map(.balanced), of: hub)
        map.tab(from: hub)
        map.tab(from: hub)
        for id in [right, left, chart, leftward, turned, hub] {
            map.setFolded(true, node: id)
        }
        let canvas = canvas(map)
        let box = canvas.boxes
        try #require(box[left]!.midX < box[center]!.midX && box[right]!.midX > box[center]!.midX)
        try #require(box[turned]!.midX > box[rightward]!.midX)
        #expect(canvas.foldBadges == [
            right: FoldBadge(frame: CGRect(x: box[right]!.maxX + 4, y: box[right]!.midY - 8, width: 16, height: 16), hiddenCount: 3),
            left: FoldBadge(frame: CGRect(x: box[left]!.minX - 4 - 16, y: box[left]!.midY - 8, width: 16, height: 16), hiddenCount: 1),
            chart: FoldBadge(frame: CGRect(x: box[chart]!.midX - 8, y: box[chart]!.maxY + 4, width: 16, height: 16), hiddenCount: 1),
            leftward: FoldBadge(frame: CGRect(x: box[leftward]!.minX - 4 - 16, y: box[leftward]!.midY - 8, width: 16, height: 16), hiddenCount: 1),
            turned: FoldBadge(frame: CGRect(x: box[turned]!.minX - 4 - 16, y: box[turned]!.midY - 8, width: 16, height: 16), hiddenCount: 1),
            hub: FoldBadge(frame: CGRect(x: box[hub]!.maxX + 4, y: box[hub]!.midY - 8, width: 16, height: 16), hiddenCount: 2),
        ])
    }

    /// The shared node stays visible through the unfolded node that also gives it a link.
    @Test func aFoldedNodeThatHidesNothingHasNoBadge() throws {
        var map = MindMap()
        let leaf = map.addFreeNode(at: .zero)
        let folded = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        let open = map.addFreeNode(at: CGPoint(x: 400, y: 300))
        let shared = map.tab(from: folded)
        try map.setStructural(true, link: map.drawLink(from: open, to: shared), places: canvas(map).boxes.mapValues { CGPoint(x: $0.midX, y: $0.midY) })
        map.setFolded(true, node: leaf)
        map.setFolded(true, node: folded)
        let canvas = canvas(map)
        try #require(canvas.boxes[shared] != nil)
        #expect(canvas.foldBadges.isEmpty)
    }

    @Test func aBadgeWidensForEachDigitAfterTheFirst() {
        var map = MindMap()
        let folded = map.addFreeNode(at: .zero)
        for _ in 0..<12 {
            map.tab(from: folded)
        }
        map.setFolded(true, node: folded)
        #expect(canvas(map).foldBadges[folded] == FoldBadge(frame: CGRect(x: 54, y: -8, width: 16 + 6, height: 16), hiddenCount: 12))
    }

    @Test func aBadgeIsInsideTheBoundsAndAClickOnItFindsItsNode() throws {
        var map = MindMap()
        let folded = map.addFreeNode(at: .zero)
        map.tab(from: folded)
        map.setFolded(true, node: folded)
        let canvas = canvas(map)
        let badge = try #require(canvas.foldBadges[folded]).frame
        #expect(canvas.bounds == CGRect(x: -50, y: -20, width: 100 + 4 + 16, height: 40))
        #expect(canvas.foldBadge(at: CGPoint(x: badge.midX, y: badge.midY)) == folded)
        #expect(canvas.foldBadge(at: .zero) == nil)
    }

    /// The two nodes are level and their default control points turn the same way, so
    /// the line's middle is halfway between the nodes' borders: (50 + 250) / 2.
    @Test func aLinksTextSitsHalfwayAlongItsLineAndCountsAsTheLinkForClicksAndBounds() throws {
        var map = relationship(to: CGPoint(x: 300, y: 0), nil, nil)
        let link = map.links[0].id
        try map.setText("feeds", ofLink: link)
        let canvas = Canvas(
            map: map, sizes: map.nodes.mapValues { _ in nodeSize }, centerTitleSizes: [:],
            linkTextSizes: [link: CGSize(width: 600, height: 16)]
        )
        let text = try #require(canvas.linkTexts[link])
        #expect(abs(text.midX - 150) < 1e-9 && abs(text.midY) < 1e-9)
        #expect(text.size == CGSize(width: 600, height: 16))
        #expect(canvas.bounds.minX == text.minX)
        #expect(canvas.link(at: CGPoint(x: -140, y: 5), tolerance: 0) == link)
        #expect(canvas.part(from: []).linkTexts.isEmpty)
        #expect(canvas.part(from: Set(map.nodes.keys)).linkTexts == canvas.linkTexts)
    }

    @Test func aStructuralLinkOrALinkWithoutTextHasNoTextOnTheCanvas() throws {
        var map = relationship(to: CGPoint(x: 300, y: 0), nil, nil)
        let center = map.links[0].source
        map.tab(from: center)
        var measurer = NodeMeasurer()
        #expect(measurer.linkTextSizes(of: map).isEmpty)
        #expect(Canvas(map: map, measurer: &measurer).linkTexts.isEmpty)
        try map.setText("feeds", ofLink: map.links[0].id)
        #expect(Array(measurer.linkTextSizes(of: map).keys) == [map.links[0].id])
        #expect(Array(Canvas(map: map, measurer: &measurer).linkTexts.keys) == [map.links[0].id])
    }

    /// Every relationship is drawn only because none in the fixtures has an end that folding hides.
    @Test func everyFixtureShowsEveryNodeFoldingLeavesAndEveryRelationshipItHas() throws {
        let folder = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        let expected = try JSONDecoder().decode([String: Counts].self, from: Data(contentsOf: folder.appending(path: "counts.json")))
        #expect(!expected.isEmpty)
        #expect(expected.values.contains { $0.hidden > 0 })
        #expect(expected.values.contains { $0.relationships > 0 })
        for (name, counts) in expected {
            let map = try MindMap(xmind: Data(contentsOf: folder.appending(path: name)))
            let hidden = map.hiddenNodes()
            try #require(map.links.allSatisfy { $0.isStructural || (!hidden.contains($0.source) && !hidden.contains($0.target)) }, "\(name)")
            var measurer = NodeMeasurer()
            let canvas = Canvas(map: map, measurer: &measurer)
            #expect(canvas.boxes.count == counts.nodes - counts.hidden, "\(name)")
            #expect(canvas.relationshipLinks.count == counts.relationships, "\(name)")
        }
    }
}

/// A titled center at the origin; a node it gives a structural link to, pinned to the
/// right; and a free node below it, with a relationship link to the center.
private func layered() -> (map: MindMap, center: NodeID, right: NodeID, free: NodeID) {
    var map = MindMap()
    let center = map.addFreeNode(at: .zero)
    map.markCenter(center, places: [:])
    try! map.setCenterTitle("Plan", of: center)
    let right = map.tab(from: center)
    map.pin(right, at: CGPoint(x: 300, y: 100))
    let free = map.addFreeNode(at: CGPoint(x: 0, y: 200))
    _ = try! map.drawLink(from: free, to: center)
    map.setTitle("Center", of: center)
    map.setTitle("Right", of: right)
    map.setTitle("Free", of: free)
    return (map, center, right, free)
}

@Suite("Canvas layers")
struct CanvasLayerTests {
    @Test func everyNodeAndCenterTitleIsALayerOnItsBoxWithItsText() {
        let (map, center, right, free) = layered()
        let layer = CanvasLayer(canvas: canvas(map, centerTitleSizes: [center: CGSize(width: 60, height: 18)]))
        #expect(layer.nodeLayers.mapValues(\.frame) == [
            center: CGRect(x: -50, y: -20, width: 100, height: 40),
            right: CGRect(x: 250, y: 80, width: 100, height: 40),
            free: CGRect(x: -50, y: 180, width: 100, height: 40),
        ])
        #expect(layer.nodeLayers.mapValues(\.text) == [center: "Center", right: "Right", free: "Free"])
        #expect(layer.centerTitleLayers.mapValues(\.frame) == [center: CGRect(x: -30, y: -44, width: 60, height: 18)])
        #expect(layer.centerTitleLayers.mapValues(\.text) == [center: "Plan"])
        let sublayers = layer.sublayers ?? []
        for text in Array(layer.nodeLayers.values) + Array(layer.centerTitleLayers.values) {
            #expect(sublayers.contains(text))
        }
    }

    /// Its fill is the canvas's, so a node under it does not show through the text.
    @Test func aLinksTextIsALayerOverItsLineFilledWithTheCanvasBackground() throws {
        var map = relationship(to: CGPoint(x: 300, y: 0), nil, nil)
        let link = map.links[0].id
        try map.setText("feeds", ofLink: link)
        let frame = CGRect(x: 130, y: -8, width: 40, height: 16)
        let canvas = Canvas(
            map: map, sizes: map.nodes.mapValues { _ in nodeSize }, centerTitleSizes: [:],
            linkTextSizes: [link: frame.size]
        )
        let layer = CanvasLayer(canvas: canvas)
        let text = try #require(layer.linkTextLayers[link])
        #expect(text.text == "feeds")
        #expect(abs(text.frame.midX - frame.midX) < 1e-9 && abs(text.frame.midY - frame.midY) < 1e-9)
        #expect(text.look.fill == canvas.looks.background)
        let sublayers = try #require(layer.sublayers)
        let line = try #require(layer.relationshipLayers[link]).arrowhead
        #expect(try #require(sublayers.firstIndex(of: text)) > (try #require(sublayers.firstIndex(of: line))))
        for node in layer.nodeLayers.values {
            #expect(try #require(sublayers.firstIndex(of: text)) > (try #require(sublayers.firstIndex(of: node))))
        }
    }

    /// A map whose own canvas is dark does not turn in dark mode; a light one does. In
    /// both cases the text is drawn on a dark fill and must be light.
    @Test(arguments: [(RGBAColor(red: 0.1, green: 0.12, blue: 0.15), false), (RGBAColor(red: 1, green: 1, blue: 1), true)])
    func aLinksTextIsLightOnADarkCanvasAndDarkOnALightOne(background: RGBAColor, isDark: Bool) throws {
        var map = relationship(to: CGPoint(x: 300, y: 0), nil, nil)
        let link = map.links[0].id
        try map.setText("feeds", ofLink: link)
        map.setBackground(background)
        let canvas = Canvas(
            map: map, sizes: map.nodes.mapValues { _ in nodeSize }, centerTitleSizes: [:],
            linkTextSizes: [link: CGSize(width: 40, height: 16)]
        )
        let light = CanvasLayer(canvas: canvas)
        let lightText = try #require(light.linkTextLayers[link]).look
        let dark = CanvasLayer(canvas: canvas)
        dark.isDark = isDark
        dark.update(to: canvas)
        let darkText = try #require(dark.linkTextLayers[link]).look
        let brightness = { (color: RGBAColor) in 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue }
        for look in [lightText, darkText] {
            let fill = try #require(look.fill)
            #expect(abs(brightness(look.text) - brightness(fill)) > 0.5, "\(look)")
        }
        #expect(brightness(try #require(darkText.fill)) < 0.3)
        #expect(brightness(darkText.text) > 0.7)
    }

    /// The center title has no fill, so whatever is painted in its frame is its text.
    @Test func aRenderedCanvasPaintsEachNodeAndTheCenterTitleTextWhereTheyAreAndNothingBetween() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: CGPoint(x: 50, y: 50))
        map.markCenter(center, places: [:])
        try! map.setCenterTitle("Plan", of: center)
        map.addFreeNode(at: CGPoint(x: 250, y: 50))
        let context = try #require(CGContext(
            data: nil, width: 300, height: 70, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.translateBy(x: 0, y: 70)
        context.scaleBy(x: 1, y: -1)
        CanvasLayer(canvas: canvas(map, centerTitleSizes: [center: CGSize(width: 60, height: 18)])).render(in: context)
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let alpha = { (x: Int, y: Int) in pixels[y * context.bytesPerRow + x * 4 + 3] }
        #expect(alpha(5, 35) == 255)
        #expect(alpha(205, 35) == 255)
        #expect(alpha(150, 35) == 0)
        let inTitle = (6..<24).flatMap { y in (20..<80).map { x in alpha(x, y) } }
        let besideTitle = (6..<24).flatMap { y in (100..<300).map { x in alpha(x, y) } }
        #expect(inTitle.filter { $0 > 0 }.count > 20)
        #expect(besideTitle.allSatisfy { $0 == 0 })
    }

    /// The link leaves the center from the middle of its box, which hides the start.
    @Test func aStructuralLinkIsASolidStrokeInItsTargetsColorUnderTheNodes() throws {
        let (map, _, _, _) = layered()
        let layer = CanvasLayer(canvas: canvas(map))
        try #require(layer.structuralLinkLayers.count == 1)
        let links = layer.structuralLinkLayers[0]
        #expect(links.path?.boundingBox == CGRect(x: 0, y: 0, width: 250, height: 100))
        #expect(links.lineDashPattern == nil)
        #expect(links.strokeColor == CGColor(srgbRed: 0.89, green: 0.34, blue: 0.3, alpha: 1))
        #expect(layer.sublayers?.first == links)
    }

    /// Mindy's links are 1.5 wide, so a tapered one starts 4.5 wide.
    @Test func aTaperedLinkIsFilledInItsTargetsColor() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        _ = map.tab(from: center)
        var theme = Theme.mindy
        theme.taperedMainLinks = true
        map.updateTheme(theme)
        let canvas = canvas(map)
        let layer = CanvasLayer(canvas: canvas)
        try #require(layer.structuralLinkLayers.count == 1)
        let links = layer.structuralLinkLayers[0]
        let curve = try #require(canvas.structuralLinks.values.first)
        #expect(links.path == curve.taperedPath(width: 4.5))
        #expect(links.strokeColor == nil)
        #expect(links.fillColor == CGColor(srgbRed: 0.89, green: 0.34, blue: 0.3, alpha: 1))
    }

    @Test func aRelationshipLinkIsADashedLineEndingInAnArrowheadOverTheNodes() throws {
        let (map, _, _, _) = layered()
        let canvas = canvas(map)
        let (curve, arrowhead) = try onlyRelationship(canvas)
        let layer = CanvasLayer(canvas: canvas)
        try #require(layer.relationshipLayers.count == 1)
        let (line, head) = layer.relationshipLayers.values.first!
        #expect(line.path == curve.path)
        #expect(line.lineDashPattern == [6, 4])
        let triangle = CGMutablePath()
        triangle.addLines(between: [arrowhead.tip, arrowhead.corner1, arrowhead.corner2])
        #expect(head.path?.boundingBox == triangle.boundingBox)
        #expect(head.fillColor != nil)
        let sublayers = layer.sublayers ?? []
        let topNode = try #require(layer.nodeLayers.values.compactMap { sublayers.firstIndex(of: $0) }.max())
        let lineIndex = try #require(sublayers.firstIndex(of: line))
        let headIndex = try #require(sublayers.firstIndex(of: head))
        #expect(lineIndex > topNode)
        #expect(headIndex > topNode)
    }

    /// Dots on a line 2 wide are 5 apart, and a dot at an end is a disc on the end's tip.
    @Test func aDottedRelationshipWithADotAtEachEndIsDrawnSo() throws {
        var (map, _, _, _) = layered()
        let link = try #require(map.links.first { !$0.isStructural }).id
        map.setStyle(LinkStyle(width: 2, pattern: .dot, sourceArrow: .dot, targetArrow: .dot), ofLink: link)
        let canvas = canvas(map)
        let layer = CanvasLayer(canvas: canvas)
        let (line, ends) = try #require(layer.relationshipLayers[link])
        #expect(line.lineDashPattern == [0, 5])
        #expect(line.lineCap == .round)
        let sourceTip = try #require(canvas.sourceArrowheads[link]).tip
        let targetTip = try #require(canvas.arrowheads[link]).tip
        #expect(ends.path?.contains(sourceTip) == true)
        #expect(ends.path?.contains(targetTip) == true)
    }

    @Test func theSelectionRectangleIsDrawnOnTopOfEverything() {
        let (map, _, _, _) = layered()
        let layer = CanvasLayer(canvas: canvas(map))
        layer.selectionRectangle = CGRect(x: 10, y: 20, width: 30, height: 40)
        #expect(layer.selectionRectangleLayer.path?.boundingBox == CGRect(x: 10, y: 20, width: 30, height: 40))
        #expect(layer.sublayers?.last == layer.selectionRectangleLayer)
        layer.selectionRectangle = nil
        #expect(layer.selectionRectangleLayer.path == nil)
    }

    @Test func selectionOutlinesEachSelectedNodeOnTopOfEverythingButTheGuideAndTheSelectionRectangle() {
        let (map, center, right, _) = layered()
        let layer = CanvasLayer(canvas: canvas(map))
        layer.selection = [center]
        #expect(layer.selectionLayer.path?.boundingBox == CGRect(x: -53, y: -23, width: 106, height: 46))
        layer.selection = [center, right]
        #expect(layer.selectionLayer.path?.boundingBox == CGRect(x: -53, y: -23, width: 406, height: 146))
        layer.selection = []
        #expect(layer.selectionLayer.path?.isEmpty == true)
        #expect(layer.sublayers.map { Array($0.suffix(3)) } == [layer.selectionLayer, layer.guideLayer, layer.selectionRectangleLayer])
    }

    @Test func aHighlightOutlinesEachNodeOutsideTheSelectionAndFollowsItsBoxWhenTheMapChanges() {
        let (map, center, right, _) = layered()
        let layer = CanvasLayer(canvas: canvas(map))
        layer.highlighted = [center]
        #expect(layer.highlightLayer.path?.boundingBox == CGRect(x: -56, y: -26, width: 112, height: 52))
        #expect(layer.sublayers.map { Array($0.suffix(4)) }
            == [layer.highlightLayer, layer.selectionLayer, layer.guideLayer, layer.selectionRectangleLayer])

        layer.highlighted = [right]
        var moved = map
        moved.pin(right, at: CGPoint(x: 500, y: 300))
        layer.update(to: canvas(moved))
        #expect(layer.highlightLayer.path?.boundingBox == CGRect(x: 444, y: 274, width: 112, height: 52))
        layer.highlighted = []
        #expect(layer.highlightLayer.path?.isEmpty == true)
    }

    /// Text drawn at a scale finer than the screen costs memory with the square of the
    /// scale, so only what is on screen keeps it.
    @Test func zoomingRedrawsVisibleTextAtTheZoomedScaleAndBringsTheRestDownToTheScreens() throws {
        let (map, center, _, free) = layered()
        let layer = CanvasLayer(canvas: canvas(map, centerTitleSizes: [center: CGSize(width: 60, height: 18)]))
        let centerText = try #require(layer.nodeLayers[center])
        let title = try #require(layer.centerTitleLayers[center])
        let freeText = try #require(layer.nodeLayers[free])
        let texts = [centerText, title, freeText]
        let drawn = {
            texts.forEach { $0.displayIfNeeded() }
            #expect(texts.allSatisfy { !$0.needsDisplay() })
        }
        let aroundCenter = CGRect(x: -60, y: -50, width: 120, height: 80)
        let aroundFree = CGRect(x: -60, y: 170, width: 120, height: 60)

        drawn()
        layer.updateTextScale(visible: aroundCenter, magnification: 3, backingScale: 2)
        #expect(texts.map(\.contentsScale) == [6, 6, 1])
        #expect(texts.map { $0.needsDisplay() } == [true, true, false])

        drawn()
        layer.updateTextScale(visible: aroundFree, magnification: 3, backingScale: 2)
        #expect(texts.map(\.contentsScale) == [2, 2, 6])
        #expect(texts.map { $0.needsDisplay() } == [true, true, true])

        drawn()
        layer.updateTextScale(visible: aroundFree, magnification: 0.5, backingScale: 2)
        #expect(texts.map(\.contentsScale) == [2, 2, 1])
        #expect(texts.map { $0.needsDisplay() } == [false, false, true])
    }
}

@Suite("Node text")
struct NodeTextTests {
    /// The oracle breaks the text at the widest width a node allows, without the
    /// measured size: drawing must break it at the same places and show all of it.
    @Test func drawnTextBreaksIntoTheLinesItWasMeasuredWith() {
        var rng = SplitMix64(seed: 6)
        var measurer = NodeMeasurer()
        var wrapped = 0
        var withNewlines = 0
        let courier = NodeMeasurer.TextStyle(font: TextFont(family: "Courier", size: 15), alignment: .left, padding: CGSize(width: 3, height: 2))
        let styles = [mindyText(.center), mindyText(.main), mindyText(.sub), mindyText(.free), .centerTitle, courier]
        for _ in 0..<300 {
            let words = (0..<rng.below(40)).map { _ in String(repeating: "mw", count: 1 + rng.below(6)) + (rng.below(12) == 0 ? "\n" : " ") }
            let title = words.joined()
            let style = rng.pick(styles)!
            let drawn = NodeMeasurer.frame(title, style: style, color: nil, boxSize: measurer.size(of: title, style: style))
            let oracle = CTFramesetterCreateFrame(
                CTFramesetterCreateWithAttributedString(NSAttributedString(
                    string: title.isEmpty ? " " : title,
                    attributes: [NSAttributedString.Key(kCTFontAttributeName as String): style.font.family.map { CTFontCreateWithName($0 as CFString, style.font.size, nil) }
                        ?? CTFontCreateUIFontForLanguage(.system, style.font.size, nil)!]
                )),
                CFRange(), CGPath(rect: CGRect(x: 0, y: 0, width: NodeMeasurer.maxTextWidth, height: 100_000), transform: nil), nil
            )
            let lines = { (frame: CTFrame) in (CTFrameGetLines(frame) as! [CTLine]).map { CTLineGetStringRange($0).location } }
            #expect(lines(drawn) == lines(oracle), "\(title.debugDescription) as \(style)")
            #expect(CTFrameGetVisibleStringRange(drawn).length == max(1, title.utf16.count), "\(title.debugDescription) as \(style)")
            if lines(oracle).count > 1 && !title.contains("\n") { wrapped += 1 }
            if title.contains("\n") { withNewlines += 1 }
        }
        #expect(wrapped > 20)
        #expect(withNewlines > 20)
    }
}

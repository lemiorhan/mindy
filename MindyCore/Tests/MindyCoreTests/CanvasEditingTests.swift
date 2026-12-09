import CoreGraphics
import Testing
@testable import MindyCore

/// Every node is 100 by 40. Beside a source at x 0, the layout puts a target's box from
/// x 82 to 182 on the right and from -182 to -82 on the left: half the source's width,
/// a gap of 32, then the target. Stacked targets are 10 apart.
private func canvas(_ map: MindMap) -> Canvas {
    Canvas(map: map, sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }, centerTitleSizes: [:])
}

@Suite("Canvas editing geometry")
struct CanvasEditingTests {
    /// A free node at the origin with three targets on its right: a from y -70 to -30,
    /// b from -20 to 20, c from 30 to 70.
    private func freeNodeWithThreeTargets() -> (MindMap, free: NodeID, a: NodeID, b: NodeID, c: NodeID) {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let a = map.tab(from: free)
        let b = map.tab(from: free)
        let c = map.tab(from: free)
        return (map, free, a, b, c)
    }

    @Test func theBoxesTheseTestsAssumeAreWhereTheLayoutPutsThem() {
        let (map, _, a, b, c) = freeNodeWithThreeTargets()
        let boxes = canvas(map).boxes
        #expect(boxes[a] == CGRect(x: 82, y: -70, width: 100, height: 40))
        #expect(boxes[b] == CGRect(x: 82, y: -20, width: 100, height: 40))
        #expect(boxes[c] == CGRect(x: 82, y: 30, width: 100, height: 40))
    }

    @Test func draggingTheLastTargetFindsAGapAboveBetweenAndBelowTheOtherTwo() {
        let (map, free, _, _, c) = freeNodeWithThreeTargets()
        let canvas = canvas(map)
        let slot = { (y: CGFloat) in canvas.reorderSlot(for: c, at: CGPoint(x: 132, y: y)) }

        #expect(slot(-89) == ReorderSlot(source: free, index: 0, rightCount: nil, lineStart: CGPoint(x: 82, y: -75), lineEnd: CGPoint(x: 182, y: -75)))
        #expect(slot(-51)?.index == 0)
        #expect(slot(-50) == ReorderSlot(source: free, index: 1, rightCount: nil, lineStart: CGPoint(x: 82, y: -25), lineEnd: CGPoint(x: 182, y: -25)))
        #expect(slot(-1)?.index == 1)
        #expect(slot(0) == ReorderSlot(source: free, index: 2, rightCount: nil, lineStart: CGPoint(x: 82, y: 25), lineEnd: CGPoint(x: 182, y: 25)))
        #expect(slot(39)?.index == 2)
        #expect(slot(-91) == nil)
        #expect(slot(41) == nil)
        #expect(canvas.reorderSlot(for: c, at: CGPoint(x: 81, y: -25)) == nil)
        #expect(canvas.reorderSlot(for: c, at: CGPoint(x: 183, y: -25)) == nil)
        #expect(canvas.reorderSlot(for: free, at: CGPoint(x: 132, y: -25)) == nil)
    }

    /// c's box is from y 30 to 70, so its middle is (132, 50).
    @Test func oneDroppedNodeTakesTheGapItIsOverAndElsewhereIsPinnedWhereItWasDropped() {
        let (map, free, a, b, c) = freeNodeWithThreeTargets()
        let canvas = canvas(map)

        let reordered = canvas.drop([c], offset: CGSize(width: 0, height: -80), at: CGPoint(x: 132, y: -30))
        #expect(reordered.actionName == "Reorder")
        #expect(reordered.map.structuralTargets(of: free) == [a, c, b])
        #expect(reordered.map.nodes[c]?.position == nil)

        let moved = canvas.drop([c], offset: CGSize(width: 268, height: 350), at: CGPoint(x: 400, y: 400))
        #expect(moved.actionName == "Move")
        #expect(moved.map.nodes[c]?.position == CGPoint(x: 400, y: 400))
        #expect(moved.map.structuralTargets(of: free) == [a, b, c])
    }

    /// The second node is drawn at y 45, clear below the first, though its position is
    /// at y 0. Dragged 200 right, it is pinned 200 right of where it was drawn.
    @Test func aNodeDrawnClearOfAnotherIsMovedFromWhereItWasDrawn() {
        var map = MindMap()
        map.addFreeNode(at: .zero)
        let second = map.addFreeNode(at: CGPoint(x: 30, y: 0))
        let moved = canvas(map).drop([second], offset: CGSize(width: 200, height: 0), at: CGPoint(x: 230, y: 45))
        #expect(moved.map.nodes[second]?.position == CGPoint(x: 230, y: 45))
    }

    /// a1 is laid out beside a and b1 is pinned at (500, 0), so a and b keep the boxes
    /// the three-target map gives them.
    @Test func severalDroppedNodesAreAllPinnedTheSameWayExceptOneLaidOutUnderAnother() {
        var (map, free, a, b, c) = freeNodeWithThreeTargets()
        let a1 = map.tab(from: a)
        let b1 = map.tab(from: b)
        map.pin(b1, at: CGPoint(x: 500, y: 0))
        let canvas = canvas(map)
        #expect(canvas.boxes[a] == CGRect(x: 82, y: -70, width: 100, height: 40))
        #expect(canvas.boxes[b] == CGRect(x: 82, y: -20, width: 100, height: 40))
        let offset = CGSize(width: 10, height: 20)

        let underA = canvas.drop([a, a1, b1], offset: offset, at: CGPoint(x: 1000, y: 1000))
        #expect(underA.actionName == "Move")
        #expect(underA.map.nodes[a]?.position == CGPoint(x: 142, y: -30))
        #expect(underA.map.nodes[a1]?.position == nil)
        #expect(underA.map.nodes[b1]?.position == CGPoint(x: 510, y: 20))
        #expect(underA.map.nodes[b]?.position == nil)
        #expect(underA.map.nodes[free]?.position == .zero)

        let pinnedUnderB = canvas.drop([b, b1], offset: offset, at: CGPoint(x: 1000, y: 1000))
        #expect(pinnedUnderB.map.nodes[b]?.position == CGPoint(x: 142, y: 20))
        #expect(pinnedUnderB.map.nodes[b1]?.position == CGPoint(x: 510, y: 20))

        let overAGap = canvas.drop([a, c], offset: offset, at: CGPoint(x: 132, y: 0))
        #expect(overAGap.actionName == "Move")
        #expect(overAGap.map.structuralTargets(of: free) == [a, b, c])
        #expect(overAGap.map.nodes[c]?.position == CGPoint(x: 142, y: 70))
    }

    @Test func droppingIntoASlotPutsTheNodeWhereTheLineIs() {
        let (map, free, a, b, c) = freeNodeWithThreeTargets()
        let canvas = canvas(map)
        var moved = map
        let top = canvas.reorderSlot(for: c, at: CGPoint(x: 132, y: -80))!
        moved.reorder(c, under: top.source, to: top.index)
        #expect(moved.structuralTargets(of: free) == [c, a, b])

        moved = map
        let middle = canvas.reorderSlot(for: a, at: CGPoint(x: 132, y: 10))!
        moved.reorder(a, under: middle.source, to: middle.index)
        #expect(moved.structuralTargets(of: free) == [b, a, c])
    }

    @Test func aPinnedTargetIsNotPartOfTheStack() {
        var (map, free, a, b, c) = freeNodeWithThreeTargets()
        map.pin(b, at: CGPoint(x: 400, y: 400))
        let canvas = canvas(map)
        #expect(canvas.boxes[a] == CGRect(x: 82, y: -45, width: 100, height: 40))
        #expect(canvas.boxes[c] == CGRect(x: 82, y: 5, width: 100, height: 40))

        #expect(canvas.reorderSlot(for: c, at: CGPoint(x: 132, y: -50)) == ReorderSlot(source: free, index: 0, rightCount: nil, lineStart: CGPoint(x: 82, y: -50), lineEnd: CGPoint(x: 182, y: -50)))
        #expect(canvas.reorderSlot(for: c, at: CGPoint(x: 132, y: -20)) == ReorderSlot(source: free, index: 1, rightCount: nil, lineStart: CGPoint(x: 82, y: 0), lineEnd: CGPoint(x: 182, y: 0)))
        #expect(canvas.reorderSlot(for: c, at: CGPoint(x: 400, y: 400)) == nil)
    }

    /// A center lays out as a map: a and b go right, top down, and the rest go left in
    /// reverse, so d is above c. Each side is 90 tall: one box from -45 to -5, the other
    /// from 5 to 45. A dropped there crosses to the other side, which leaves b alone on
    /// the right.
    @Test func onTheLeftOfAMapTheOrderRunsUpward() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        let c = map.tab(from: center)
        let d = map.tab(from: center)
        let canvas = canvas(map)
        #expect(canvas.boxes[d] == CGRect(x: -182, y: -45, width: 100, height: 40))
        #expect(canvas.boxes[c] == CGRect(x: -182, y: 5, width: 100, height: 40))

        let slot = { (y: CGFloat) in canvas.reorderSlot(for: a, at: CGPoint(x: -132, y: y)) }
        #expect(slot(-60) == ReorderSlot(source: center, index: 3, rightCount: 1, lineStart: CGPoint(x: -182, y: -50), lineEnd: CGPoint(x: -82, y: -50)))
        #expect(slot(0) == ReorderSlot(source: center, index: 2, rightCount: 1, lineStart: CGPoint(x: -182, y: 0), lineEnd: CGPoint(x: -82, y: 0)))
        #expect(slot(40) == ReorderSlot(source: center, index: 1, rightCount: 1, lineStart: CGPoint(x: -182, y: 50), lineEnd: CGPoint(x: -82, y: 50)))

        var moved = map
        moved.reorder(a, under: center, to: 3)
        #expect(moved.structuralTargets(of: center) == [b, c, d, a])
        #expect(map.structuralTargets(of: center) == [a, b, c, d])
    }

    /// a and b stand on the right and c alone on the left, from y -20 to 20. Dropped
    /// above c, a goes after c in the order, which on the left runs upward.
    @Test func aNodeDroppedAboveTheOnlyNodeOnAMapsLeftEndsUpAboveIt() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        let c = map.tab(from: center)
        let before = canvas(map)
        #expect(before.boxes[c] == CGRect(x: -182, y: -20, width: 100, height: 40))

        let slot = before.reorderSlot(for: a, at: CGPoint(x: -132, y: -10))
        #expect(slot == ReorderSlot(source: center, index: 2, rightCount: 1, lineStart: CGPoint(x: -182, y: -25), lineEnd: CGPoint(x: -82, y: -25)))
        map.reorder(a, under: center, to: slot!.index, rightCount: slot!.rightCount)
        let after = canvas(map)
        #expect(map.structuralTargets(of: center) == [b, c, a])
        #expect(after.boxes[a]!.midX < 0 && after.boxes[a]!.midY < after.boxes[c]!.midY)
    }

    /// Two maps alike but for their balance, each with a and b on the right and d above
    /// c on the left; b's box runs from y 5 to 45. Dropping a under b keeps it on the
    /// right, which leaves the balanced map as it was and the unbalanced one with a and b
    /// on its right.
    @Test func aDropInAnUnbalancedMapGivesTheRightCountAndOneInABalancedMapOnlyWhenItCrossesSides() {
        var balanced = MindMap()
        let center = balanced.addFreeNode(at: .zero)
        balanced.markCenter(center, places: [:])
        let a = balanced.tab(from: center)
        (0..<3).forEach { _ in balanced.tab(from: center) }
        var unbalanced = balanced
        unbalanced.nodes[center]!.ownLayout = .map(.unbalanced(rightCount: 2))
        let underB = CGPoint(x: 132, y: 40)

        let balancedCanvas = canvas(balanced)
        let unbalancedCanvas = canvas(unbalanced)
        #expect(balancedCanvas.boxes == unbalancedCanvas.boxes)
        #expect(balancedCanvas.rightCount(of: center) == 2)
        #expect(balancedCanvas.reorderSlot(for: a, at: underB) == ReorderSlot(source: center, index: 1, rightCount: nil, lineStart: CGPoint(x: 82, y: 50), lineEnd: CGPoint(x: 182, y: 50)))
        #expect(unbalancedCanvas.reorderSlot(for: a, at: underB) == ReorderSlot(source: center, index: 1, rightCount: 2, lineStart: CGPoint(x: 82, y: 50), lineEnd: CGPoint(x: 182, y: 50)))
    }

    /// An org-chart lays a, b and c out in a row 52 below the root's middle, 10 apart: a
    /// from x -160 to -60, b from -50 to 50, c from 60 to 160. The slots are the gaps in
    /// that row, and their lines run from the top of the row to its bottom.
    @Test func belowAnOrgChartTheSlotsAreTheGapsInTheRow() throws {
        var map = MindMap()
        let root = map.addFreeNode(at: .zero)
        try map.setOwnLayout(.orgChart, of: root)
        let a = map.tab(from: root)
        map.tab(from: root)
        let c = map.tab(from: root)
        let canvas = canvas(map)
        #expect(canvas.boxes[a] == CGRect(x: -160, y: 52, width: 100, height: 40))
        #expect(canvas.boxes[c] == CGRect(x: 60, y: 52, width: 100, height: 40))
        let slot = { (x: CGFloat, y: CGFloat) in canvas.reorderSlot(for: c, at: CGPoint(x: x, y: y)) }

        #expect(slot(-200, 72) == ReorderSlot(source: root, index: 0, rightCount: nil, lineStart: CGPoint(x: -165, y: 52), lineEnd: CGPoint(x: -165, y: 92)))
        #expect(slot(-109, 60) == ReorderSlot(source: root, index: 1, rightCount: nil, lineStart: CGPoint(x: -55, y: 52), lineEnd: CGPoint(x: -55, y: 92)))
        #expect(slot(1, 90) == ReorderSlot(source: root, index: 2, rightCount: nil, lineStart: CGPoint(x: 55, y: 52), lineEnd: CGPoint(x: 55, y: 92)))
        #expect(slot(-111, 72)?.index == 0)
        #expect(slot(99, 72)?.index == 2)
        #expect(slot(101, 72) == nil)
        #expect(slot(-211, 72) == nil)
        #expect(slot(0, 93) == nil)
        #expect(slot(0, 51) == nil)
    }

    /// The node takes a slot only among the targets of the source it is dragged under.
    @Test func aNodeWithTwoSourcesHasSlotsUnderEach() throws {
        var map = MindMap()
        let left = map.addFreeNode(at: .zero)
        let right = map.addFreeNode(at: CGPoint(x: 1000, y: 0))
        let shared = map.tab(from: left)
        let other = map.tab(from: right)
        let link = try map.drawLink(from: right, to: shared)
        try map.setStructural(true, link: link, places: [shared: CGPoint(x: 132, y: 0), right: CGPoint(x: 1000, y: 0), left: .zero])
        let canvas = canvas(map)
        #expect(canvas.boxes[other] == CGRect(x: 1082, y: -20, width: 100, height: 40))

        #expect(canvas.reorderSlot(for: shared, at: CGPoint(x: 1132, y: -30)) == ReorderSlot(source: right, index: 0, rightCount: nil, lineStart: CGPoint(x: 1082, y: -25), lineEnd: CGPoint(x: 1182, y: -25)))
        #expect(canvas.reorderSlot(for: shared, at: CGPoint(x: 1132, y: 30)) == ReorderSlot(source: right, index: 1, rightCount: nil, lineStart: CGPoint(x: 1082, y: 25), lineEnd: CGPoint(x: 1182, y: 25)))
        #expect(canvas.reorderSlot(for: shared, at: CGPoint(x: 132, y: 0)) == nil)
    }

    @Test func placesAreTheMiddlesOfTheBoxes() {
        let (map, free, a, _, c) = freeNodeWithThreeTargets()
        let places = canvas(map).places
        #expect(places.count == 4)
        #expect(places[free] == .zero)
        #expect(places[a] == CGPoint(x: 132, y: -50))
        #expect(places[c] == CGPoint(x: 132, y: 50))
    }

    /// Two free nodes side by side, with a relationship link between them. The default
    /// control points bend it into an S, so a quarter of the way along it is off the
    /// straight line, and its mirror image across that line is off the curve.
    @Test func aClickNearALinkFindsItAndAClickFurtherAwayDoesNot() throws {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let b = map.addFreeNode(at: CGPoint(x: 400, y: 0))
        let link = try map.drawLink(from: a, to: b)
        let canvas = canvas(map)
        let curve = try #require(canvas.relationshipLinks[link])
        let quarter = CGPoint(
            x: (27 * curve.start.x + 27 * curve.control1.x + 9 * curve.control2.x + curve.end.x) / 64,
            y: (27 * curve.start.y + 27 * curve.control1.y + 9 * curve.control2.y + curve.end.y) / 64
        )
        #expect(abs(quarter.y) > 10)
        #expect(canvas.link(at: quarter, tolerance: 4) == link)
        #expect(canvas.link(at: CGPoint(x: quarter.x, y: quarter.y + 3), tolerance: 4) == link)
        #expect(canvas.link(at: CGPoint(x: quarter.x, y: quarter.y + 6), tolerance: 4) == nil)
        #expect(canvas.link(at: CGPoint(x: quarter.x, y: -quarter.y), tolerance: 4) == nil)
    }

    @Test func whereLinksOverlapTheOneDrawnOnTopIsFound() throws {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let child = map.tab(from: a)
        let structural = map.links[0].id
        let b = map.addFreeNode(at: CGPoint(x: 400, y: 0))
        let everywhere = CGPoint(x: 200, y: 0)
        #expect(canvas(map).link(at: everywhere, tolerance: 2000) == structural)

        let first = try map.drawLink(from: a, to: b)
        #expect(canvas(map).link(at: everywhere, tolerance: 2000) == first)
        let second = try map.drawLink(from: child, to: b)
        #expect(canvas(map).link(at: everywhere, tolerance: 2000) == second)
    }
}

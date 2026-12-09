import Foundation
import QuartzCore
import Testing
@testable import MindyCore

extension LargestArchiveMapCosts {
/// While a node is dragged, every mouse move shows the map as dropping the node there
/// would leave it: the edit, the canvas built again and the layers following it. These
/// print what one such step costs on the largest archive map, in the debug build
/// `swift test` makes, for the note in docs/plan.md, T16. They have no time limit.
@Suite("Drag preview cost")
struct DragPreviewCostTests {
    /// The center and the main node with the most nodes under them, so the most boxes
    /// move. The map has several centers, and the order of `nodes` changes from run to
    /// run, so the first center found would be a different one each time.
    private static func heaviest(in map: MindMap) throws -> (center: NodeID, mainNode: NodeID) {
        func size(_ id: NodeID) -> Int {
            1 + map.structuralTargets(of: id).map(size).reduce(0, +)
        }
        func heavier(_ a: NodeID, _ b: NodeID) -> Bool {
            (size(a), b.value) < (size(b), a.value)
        }
        let center = try #require(map.nodes.values.filter(\.isCenter).map(\.id).max(by: heavier))
        return (center, try #require(map.structuralTargets(of: center).max(by: heavier)))
    }

    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func measuresAPinPreview() throws {
        let largest = try LargestArchiveMapCosts.largestArchiveMap()
        let (_, dragged) = try Self.heaviest(in: largest)
        var measurer = NodeMeasurer()
        let canvas = Canvas(map: largest, measurer: &measurer)
        let layer = CanvasLayer(canvas: canvas)
        let start = try #require(canvas.boxes[dragged])
        var durations: [Duration] = []
        var shown = canvas
        for step in 1...21 {
            durations.append(ContinuousClock().measure {
                var map = largest
                map.pin(dragged, at: CGPoint(x: start.midX + CGFloat(step * 7), y: start.midY + CGFloat(step * 5)))
                shown = Canvas(map: map, measurer: &measurer)
                layer.update(to: shown)
            })
        }
        print("DRAG PREVIEW COST: \(largest.nodes.count) nodes; a pin preview is shown in \(median(durations)) (median of \(durations.count)), slowest \(durations.max()!)")
        #expect(shown.boxes[dragged]?.midX == start.midX + 21 * 7)
    }

    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func measuresAReorderPreview() throws {
        let largest = try LargestArchiveMapCosts.largestArchiveMap()
        let (center, dragged) = try Self.heaviest(in: largest)
        let count = largest.structuralTargets(of: center).count
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: Canvas(map: largest, measurer: &measurer))
        var durations: [Duration] = []
        var shown = largest
        for step in 0..<21 {
            durations.append(ContinuousClock().measure {
                var map = largest
                map.reorder(dragged, under: center, to: step % count)
                layer.update(to: Canvas(map: map, measurer: &measurer))
                shown = map
            })
        }
        print("DRAG PREVIEW COST: a reorder preview among \(count) main nodes is shown in \(median(durations)) (median of \(durations.count)), slowest \(durations.max()!)")
        #expect(shown.structuralTargets(of: center).firstIndex(of: dragged) == 20 % count)
    }

    /// Twenty main nodes of the heaviest center, as a selection rectangle might take
    /// them. Each is pinned on its own, and each pin keeps the sides of the maps.
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func measuresAPreviewOfTwentyNodes() throws {
        let largest = try LargestArchiveMapCosts.largestArchiveMap()
        let (center, _) = try Self.heaviest(in: largest)
        let dragged = Set(largest.structuralTargets(of: center).prefix(20))
        try #require(dragged.count == 20)
        var measurer = NodeMeasurer()
        let canvas = Canvas(map: largest, measurer: &measurer)
        let layer = CanvasLayer(canvas: canvas)
        var durations: [Duration] = []
        var shown = largest
        for step in 1...21 {
            durations.append(ContinuousClock().measure {
                shown = canvas.drop(dragged, offset: CGSize(width: step * 7, height: step * 5), at: .zero).map
                layer.update(to: Canvas(map: shown, measurer: &measurer))
            })
        }
        print("DRAG PREVIEW COST: a preview of \(dragged.count) dragged nodes is shown in \(median(durations)) (median of \(durations.count)), slowest \(durations.max()!)")
        #expect(dragged.allSatisfy { shown.nodes[$0]?.position == CGPoint(x: canvas.boxes[$0]!.midX + 147, y: canvas.boxes[$0]!.midY + 105) })
    }
}
}

private func median(_ durations: [Duration]) -> Duration {
    durations.sorted()[durations.count / 2]
}

import Darwin
import Foundation
import QuartzCore
import Testing
@testable import MindyCore

private func physicalFootprint() throws -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    try #require(result == KERN_SUCCESS)
    return Int(info.phys_footprint)
}

private func median(_ durations: [Duration]) -> Duration {
    durations.sorted()[durations.count / 2]
}

/// Tests that time work on the new-format archive map with the most nodes. Run beside
/// each other they slow each other down past the layout's 16 ms limit, so they run one
/// at a time.
@Suite(.serialized)
enum LargestArchiveMapCosts {
    static func largestArchiveMap() throws -> MindMap {
        let archive = URL(filePath: try #require(archivePath), directoryHint: .isDirectory)
        let files = try newFormatFiles(in: archive)
        #expect(!files.isEmpty)
        var largest = MindMap()
        for path in files {
            let map = try MindMap(xmind: Data(contentsOf: archive.appending(path: path)))
            if map.nodes.count > largest.nodes.count {
                largest = map
            }
        }
        return largest
    }
}

extension LargestArchiveMapCosts {
/// Undo keeps the whole map as it was before each change (docs/plan.md, "Mimari").
/// These measure what one change costs, in the debug build `swift test` makes, and
/// print it for the note in docs/plan.md, T8.
@Suite("Undo cost")
struct UndoCostTests {
    /// Tab changes both the nodes and the links.
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func measuresTheTimeAndMemoryOfStepsMadeByTab() throws {
        let largest = try LargestArchiveMapCosts.largestArchiveMap()
        let center = try #require(largest.nodes.values.first { $0.isCenter }).id
        let steps = 50
        var kept: [MindMap] = []
        kept.reserveCapacity(steps)
        var current = largest
        var durations: [Duration] = []
        let before = try physicalFootprint()
        for _ in 0..<steps {
            kept.append(current)
            durations.append(ContinuousClock().measure {
                _ = current.tab(from: center)
            })
        }
        let after = try withExtendedLifetime(kept) { try physicalFootprint() }
        let perStep = (after - before) / steps
        print("UNDO COST: \(largest.nodes.count) nodes, \(largest.links.count) links; Tab copies in \(median(durations)) (median of \(steps)); each kept step adds \(perStep / 1024) KiB")
        #expect(median(durations) < .milliseconds(16))
    }

    /// What the app does after every change: the canvas is built again and the layers
    /// follow it. Only the edited node's layer is new, and drawing it is not measured.
    /// It has no time limit. What it measured is in docs/plan.md, T8.
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func measuresATitleChangeShownAgain() throws {
        let largest = try LargestArchiveMapCosts.largestArchiveMap()
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: Canvas(map: largest, measurer: &measurer))
        let edited = try #require(largest.links.first { $0.isStructural }).target
        var map = largest
        var durations: [Duration] = []
        for round in 0..<11 {
            map.setTitle("Edited title \(round)", of: edited)
            durations.append(ContinuousClock().measure {
                layer.update(to: Canvas(map: map, measurer: &measurer))
            })
        }
        print("UNDO COST: a title change is shown again in \(median(durations)) (median of \(durations.count))")
        #expect(layer.nodeLayers[edited]?.text == "Edited title 10")
    }
}
}

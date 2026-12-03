import CoreGraphics
import QuartzCore
import Testing
@testable import MindyCore

/// What a canvas layer shows, and in which order its layers are stacked.
private struct Shown: Equatable {
    struct NodeLayer: Equatable {
        let frame: CGRect
        let text: String
        let style: NodeMeasurer.TextStyle
        let hidesText: Bool
        let background: CGColor?
        let borderWidth: CGFloat
    }

    let nodes: [NodeID: NodeLayer]
    let centerTitles: [NodeID: NodeLayer]
    let relationships: [LinkID: [CGPath?]]
    let structuralPath: CGPath?
    let selectionPath: CGPath?
    let guidePath: CGPath?
    let stack: [String]

    init(_ layer: CanvasLayer) {
        let describe = { (text: TextLayer) in
            NodeLayer(frame: text.frame, text: text.text, style: text.textStyle, hidesText: text.hidesText, background: text.backgroundColor, borderWidth: text.borderWidth)
        }
        nodes = layer.nodeLayers.mapValues(describe)
        centerTitles = layer.centerTitleLayers.mapValues(describe)
        relationships = layer.relationshipLayers.mapValues { [$0.line.path, $0.arrowhead.path] }
        structuralPath = layer.structuralLinkLayer.path
        selectionPath = layer.selectionLayer.path
        guidePath = layer.guideLayer.path
        var names: [ObjectIdentifier: String] = [ObjectIdentifier(layer.structuralLinkLayer): "structural", ObjectIdentifier(layer.selectionLayer): "selection", ObjectIdentifier(layer.guideLayer): "guide"]
        for (id, text) in layer.nodeLayers {
            names[ObjectIdentifier(text)] = "node \(id.value)"
        }
        for (id, text) in layer.centerTitleLayers {
            names[ObjectIdentifier(text)] = "center title \(id.value)"
        }
        for (id, pair) in layer.relationshipLayers {
            names[ObjectIdentifier(pair.line)] = "line \(id.value)"
            names[ObjectIdentifier(pair.arrowhead)] = "arrowhead \(id.value)"
        }
        stack = (layer.sublayers ?? []).map { names[ObjectIdentifier($0)] ?? "unknown" }
    }
}

private func freshCanvas(_ map: MindMap, _ measurer: inout NodeMeasurer) -> Canvas {
    Canvas(map: map, measurer: &measurer)
}

@Suite("Canvas layer update")
struct CanvasLayerUpdateTests {
    /// Titles and center titles change too, which the random edits alone never do.
    @Test func afterEveryEditTheUpdatedLayerShowsWhatALayerBuiltFromScratchShows() throws {
        let titles = ["", "a", "a longer title", "two\nlines", "ğüşıöç"]
        var measurer = NodeMeasurer()
        var titleChanges = 0
        var reusedLayers = 0
        for seed in UInt64(1)...30 {
            var rng = SplitMix64(seed: seed)
            var events = Events()
            var map = MindMap()
            let layer = CanvasLayer(canvas: freshCanvas(map, &measurer))
            for _ in 0..<60 {
                let before = layer.nodeLayers
                do {
                    try randomEdit(&map, &rng, &events)
                } catch {}
                if let id = rng.pick(Array(map.nodes.keys)), rng.below(3) == 0 {
                    map.setTitle(rng.pick(titles)!, of: id)
                    titleChanges += 1
                }
                if let id = rng.pick(Array(map.nodes.keys)), map.nodes[id]!.isCenter, rng.below(3) == 0 {
                    try map.setCenterTitle(rng.pick(titles), of: id)
                }
                layer.selection = Set(map.nodes.keys.filter { _ in rng.below(4) == 0 })
                layer.linkSelection = Set(map.links.map(\.id).filter { _ in rng.below(4) == 0 })
                if let id = rng.pick(Array(map.nodes.keys)), rng.below(4) == 0 {
                    layer.dragged = (id, CGSize(width: 30, height: -20))
                }
                layer.editing = rng.pick(Array(map.nodes.keys))
                let canvas = freshCanvas(map, &measurer)
                layer.update(to: canvas)
                let scratch = CanvasLayer(canvas: canvas)
                scratch.selection = layer.selection
                scratch.linkSelection = layer.linkSelection
                scratch.editing = layer.editing
                #expect(Shown(layer) == Shown(scratch), "seed \(seed)")
                reusedLayers += layer.nodeLayers.filter { before[$0.key] === $0.value }.count
            }
        }
        #expect(titleChanges > 100)
        #expect(reusedLayers > 1000)
    }

    @Test func aNodeWhoseTitleAndLevelStayKeepsItsLayerAndIsNotDrawnAgainEvenWhenItMoves() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let child = map.tab(from: free)
        let other = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        map.setTitle("Free", of: free)
        map.setTitle("Child", of: child)
        map.setTitle("Other", of: other)
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: freshCanvas(map, &measurer))
        let freeLayer = try #require(layer.nodeLayers[free])
        let childLayer = try #require(layer.nodeLayers[child])
        let otherLayer = try #require(layer.nodeLayers[other])
        layer.nodeLayers.values.forEach { $0.displayIfNeeded() }

        map.pin(free, at: CGPoint(x: 50, y: 20))
        map.setTitle("Renamed", of: other)
        layer.update(to: freshCanvas(map, &measurer))

        #expect(layer.nodeLayers[free] === freeLayer)
        #expect(layer.nodeLayers[child] === childLayer)
        #expect(!freeLayer.needsDisplay())
        #expect(!childLayer.needsDisplay())
        #expect(freeLayer.frame.midX == 50 && freeLayer.frame.midY == 20)
        #expect(layer.nodeLayers[other] !== otherLayer)
        #expect(layer.nodeLayers[other]?.text == "Renamed")
    }

    @Test func theEditedNodeHidesItsTextEvenAfterItsTitleChanges() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let other = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: freshCanvas(map, &measurer))
        layer.editing = free
        #expect(layer.nodeLayers[free]?.hidesText == true)
        #expect(layer.nodeLayers[other]?.hidesText == false)

        map.setTitle("Typed", of: free)
        layer.update(to: freshCanvas(map, &measurer))
        #expect(layer.nodeLayers[free]?.hidesText == true)
        #expect(layer.textArea(of: free)?.frame == layer.nodeLayers[free]!.frame.insetBy(dx: 14, dy: 8))
        #expect(layer.textArea(of: free)?.fontSize == 16)

        layer.editing = nil
        #expect(layer.nodeLayers[free]?.hidesText == false)
    }

    @Test func aDraggedNodeAndItsSelectionRingMoveUntilTheDragEnds() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let other = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: freshCanvas(map, &measurer))
        layer.selection = [free]
        let box = try #require(layer.nodeLayers[free]?.frame)
        let ring = try #require(layer.selectionLayer.path?.boundingBoxOfPath)
        let otherBox = try #require(layer.nodeLayers[other]?.frame)

        layer.dragged = (free, CGSize(width: 40, height: -15))
        #expect(layer.nodeLayers[free]?.frame == box.offsetBy(dx: 40, dy: -15))
        #expect(layer.selectionLayer.path?.boundingBoxOfPath == ring.offsetBy(dx: 40, dy: -15))
        #expect(layer.nodeLayers[other]?.frame == otherBox)

        layer.dragged = (other, CGSize(width: 5, height: 5))
        #expect(layer.nodeLayers[free]?.frame == box)
        #expect(layer.nodeLayers[other]?.frame == otherBox.offsetBy(dx: 5, dy: 5))

        layer.dragged = nil
        #expect(layer.nodeLayers[other]?.frame == otherBox)

        layer.dragged = (free, CGSize(width: 40, height: -15))
        layer.update(to: freshCanvas(map, &measurer))
        #expect(layer.dragged == nil)
        #expect(layer.nodeLayers[free]?.frame == box)
        #expect(layer.selectionLayer.path?.boundingBoxOfPath == ring)
    }

    @Test func aSelectedLinkIsDrawnOverInTheSelectionColor() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        map.tab(from: free)
        let other = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        let relationship = try map.drawLink(from: free, to: other)
        var measurer = NodeMeasurer()
        let canvas = freshCanvas(map, &measurer)
        let layer = CanvasLayer(canvas: canvas)

        layer.linkSelection = [relationship]
        #expect(layer.selectionLayer.path == canvas.relationshipLinks[relationship]?.path)
        layer.linkSelection = [map.links[0].id]
        #expect(layer.selectionLayer.path == canvas.structuralLinks[map.links[0].id]?.path)
        layer.linkSelection = []
        #expect(layer.selectionLayer.path?.isEmpty == true)
    }

    @Test func theGuideIsAStraightLineBetweenItsEnds() {
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: freshCanvas(MindMap(), &measurer))
        layer.guide = (CGPoint(x: 10, y: 20), CGPoint(x: 110, y: 20))
        var elements: [String] = []
        layer.guideLayer.path?.applyWithBlock { element in
            let point = element.pointee.points[0]
            elements.append("\(element.pointee.type == .moveToPoint ? "move" : element.pointee.type == .addLineToPoint ? "line" : "other") \(point.x) \(point.y)")
        }
        #expect(elements == ["move 10.0 20.0", "line 110.0 20.0"])
        layer.guide = nil
        #expect(layer.guideLayer.path == nil)
    }

    @Test func aNodeWhoseTextIsHiddenDrawsNothing() {
        let layer = TextLayer(text: "Hello", style: .node(.sub), color: CGColor(gray: 0, alpha: 1), frame: CGRect(x: 0, y: 0, width: 80, height: 30))
        let inkedPixels = { () -> Int in
            var data = [UInt8](repeating: 0, count: 80 * 30 * 4)
            let context = CGContext(data: &data, width: 80, height: 30, bitsPerComponent: 8, bytesPerRow: 80 * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            layer.draw(in: context)
            return stride(from: 3, to: data.count, by: 4).filter { data[$0] != 0 }.count
        }
        #expect(inkedPixels() > 20)
        layer.hidesText = true
        #expect(inkedPixels() == 0)
    }

    /// A node made while zoomed in is drawn at the zoomed scale at once, not first at the
    /// screen's and then again.
    @Test func aNewNodeTakesTheTextScaleOfWhereItAppears() throws {
        var map = MindMap()
        map.addFreeNode(at: .zero)
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: freshCanvas(map, &measurer))
        layer.updateTextScale(visible: CGRect(x: -200, y: -200, width: 400, height: 400), magnification: 3, backingScale: 2)

        let inside = map.addFreeNode(at: CGPoint(x: 50, y: 50))
        let outside = map.addFreeNode(at: CGPoint(x: 1000, y: 1000))
        layer.update(to: freshCanvas(map, &measurer))
        #expect(layer.nodeLayers[inside]?.contentsScale == 6)
        #expect(layer.nodeLayers[outside]?.contentsScale == 1)
    }
}

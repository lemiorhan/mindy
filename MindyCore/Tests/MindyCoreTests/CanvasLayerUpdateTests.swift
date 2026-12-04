import CoreGraphics
import CoreText
import QuartzCore
import Testing
@testable import MindyCore

/// What a canvas layer shows, and in which order its layers are stacked.
private struct Shown: Equatable {
    struct NodeLayer: Equatable {
        let frame: CGRect
        let face: NodeFace
        let look: NodeLook
        let hidesText: Bool
    }

    struct BadgeLayer: Equatable {
        let frame: CGRect
        let count: Int
        let color: RGBAColor
    }

    struct ShapeLayer: Equatable {
        let path: CGPath?
        let stroke: CGColor?
        let fill: CGColor?
        let lineWidth: CGFloat
        let dashes: [NSNumber]?

        init(_ layer: CAShapeLayer) {
            path = layer.path
            stroke = layer.strokeColor
            fill = layer.fillColor
            lineWidth = layer.lineWidth
            dashes = layer.lineDashPattern
        }
    }

    let nodes: [NodeID: NodeLayer]
    let centerTitles: [NodeID: NodeLayer]
    let foldBadges: [NodeID: BadgeLayer]
    let relationships: [LinkID: [ShapeLayer]]
    let structuralLinks: [ShapeLayer]
    let selectionPath: CGPath?
    let guidePath: CGPath?
    let stack: [String]

    init(_ layer: CanvasLayer) {
        let describe = { (text: TextLayer) in
            NodeLayer(frame: text.frame, face: text.face, look: text.look, hidesText: text.hidesText)
        }
        nodes = layer.nodeLayers.mapValues(describe)
        centerTitles = layer.centerTitleLayers.mapValues(describe)
        foldBadges = layer.foldBadgeLayers.mapValues { BadgeLayer(frame: $0.frame, count: $0.count, color: $0.color) }
        relationships = layer.relationshipLayers.mapValues { [ShapeLayer($0.line), ShapeLayer($0.arrowhead)] }
        structuralLinks = layer.structuralLinkLayers.map(ShapeLayer.init)
        selectionPath = layer.selectionLayer.path
        guidePath = layer.guideLayer.path
        var names: [ObjectIdentifier: String] = [ObjectIdentifier(layer.selectionLayer): "selection", ObjectIdentifier(layer.guideLayer): "guide"]
        for (index, links) in layer.structuralLinkLayers.enumerated() {
            names[ObjectIdentifier(links)] = "structural \(index)"
        }
        for (id, text) in layer.nodeLayers {
            names[ObjectIdentifier(text)] = "node \(id.value)"
        }
        for (id, text) in layer.centerTitleLayers {
            names[ObjectIdentifier(text)] = "center title \(id.value)"
        }
        for (id, badge) in layer.foldBadgeLayers {
            names[ObjectIdentifier(badge)] = "fold badge \(id.value)"
        }
        for (id, pair) in layer.relationshipLayers {
            names[ObjectIdentifier(pair.line)] = "line \(id.value)"
            names[ObjectIdentifier(pair.arrowhead)] = "arrowhead \(id.value)"
        }
        stack = (layer.sublayers ?? []).map { names[ObjectIdentifier($0)] ?? "unknown" }
    }
}

private let subText = NodeMeasurer.TextStyle(font: TextFont(size: 13), alignment: .center, padding: CGSize(width: 4, height: 3))

/// Every pixel of the layer drawn into a bitmap of its size, as RGBA.
private func drawn(_ layer: TextLayer) -> [[UInt8]] {
    let width = Int(layer.bounds.width)
    let height = Int(layer.bounds.height)
    var data = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    layer.draw(in: context)
    return stride(from: 0, to: data.count, by: 4).map { Array(data[$0..<$0 + 4]) }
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
        let colors = [nil, RGBAColor(red: 1, green: 0, blue: 0), RGBAColor(red: 0, green: 0.5, blue: 0)]
        var titleChanges = 0
        var colorChanges = 0
        var contentChanges = 0
        var badges = 0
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
                if let id = rng.pick(Array(map.nodes.keys)), rng.below(4) == 0 {
                    map.setColor(rng.pick(colors)!, of: id)
                    colorChanges += 1
                }
                if let id = rng.pick(Array(map.nodes.keys)), rng.below(3) == 0 {
                    switch rng.below(4) {
                    case 0: map.toggleMarker(rng.pick(Marker.all)!, of: id)
                    case 1: map.setWebAddress(rng.below(2) == 0 ? nil : "https://example.com", of: id)
                    case 2: map.setNote(rng.below(2) == 0 ? nil : "note", of: id)
                    default: map.setTitle([TitleRun(text: "a"), TitleRun(text: "b", format: TextFormat(underline: rng.below(2) == 0))], of: id)
                    }
                    contentChanges += 1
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
                badges += layer.foldBadgeLayers.count
            }
        }
        #expect(titleChanges > 100)
        #expect(colorChanges > 100)
        #expect(contentChanges > 100)
        #expect(badges > 100)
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
        #expect(layer.textArea(of: free)?.font.size == 16)

        layer.editing = nil
        #expect(layer.nodeLayers[free]?.hidesText == false)
    }

    /// The font is 16, so a marker's square is ceil(16 × 1.2) = 20, with a gap of 4 after it.
    @Test func theEditorSitsOnTheTextAfterTheMarkers() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        map.toggleMarker(Marker(id: "flag-red")!, of: free)
        var measurer = NodeMeasurer()
        let layer = CanvasLayer(canvas: freshCanvas(map, &measurer))
        let box = try #require(layer.nodeLayers[free]?.frame)
        let area = try #require(layer.textArea(of: free)?.frame)
        #expect(area.minX == box.minX + 14 + 20 + 4)
        #expect(area.width == box.width - 2 * 14 - 20 - 4)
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

    @Test func aNodeWithoutABoxWhoseTextIsHiddenDrawsNothing() {
        let look = NodeLook(color: .black, fill: nil, text: .black, border: nil, borderWidth: 0, shape: .roundedRect, textStyle: subText)
        let layer = TextLayer(text: "Hello", look: look, frame: CGRect(x: 0, y: 0, width: 80, height: 30))
        #expect(drawn(layer).filter { $0[3] != 0 }.count > 20)
        layer.hidesText = true
        #expect(drawn(layer).allSatisfy { $0[3] == 0 })
    }

    /// The editor sits on the box, so the box stays.
    @Test func aNodeWhoseTextIsHiddenStillDrawsItsBox() {
        let red = RGBAColor(red: 1, green: 0, blue: 0)
        let look = NodeLook(color: red, fill: red, text: .black, border: nil, borderWidth: 0, shape: .rect, textStyle: subText)
        let layer = TextLayer(text: "Hello", look: look, frame: CGRect(x: 0, y: 0, width: 80, height: 30))
        #expect(drawn(layer).contains { $0 != [255, 0, 0, 255] })
        layer.hidesText = true
        #expect(drawn(layer).allSatisfy { $0 == [255, 0, 0, 255] })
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

import CoreGraphics
import Foundation
import Testing
@testable import MindyCore

private func newCenter(_ map: inout MindMap) -> NodeID {
    let id = map.addFreeNode(at: .zero)
    map.markCenter(id, places: [:])
    return id
}

private func node(_ map: inout MindMap, _ title: String, note: String? = nil) -> NodeID {
    let id = map.addFreeNode(at: .zero)
    map.setTitle(title, of: id)
    map.setNote(note, of: id)
    return id
}

private func connect(_ map: inout MindMap, _ source: NodeID, _ target: NodeID) throws {
    let link = try map.drawLink(from: source, to: target)
    try map.setStructural(true, link: link, places: [target: CGPoint(x: 7, y: 7)])
}

@Suite("Navigation")
struct NavigationTests {
    // MARK: Search

    @Test func searchIgnoresCaseAccentsAndTheDotOnATurkishI() {
        var map = MindMap()
        let light = node(&map, "Işık")
        let city = node(&map, "Plan", note: "İstanbul ofisi")
        let call = node(&map, "Çağrı merkezi")
        let sugar = node(&map, "ŞEKER")
        _ = node(&map, "Other")

        #expect(map.search("isik") == [light])
        #expect(map.search("ISIK") == [light])
        #expect(map.search("ıstanbul") == [city])
        #expect(map.search("cagri") == [call])
        #expect(map.search("seker") == [sugar])
        #expect(map.search("  ofisi ") == [city])
        #expect(map.search("plan") == [city])
    }

    @Test func anEmptySearchFindsNothing() {
        var map = MindMap()
        _ = node(&map, "Plan")
        #expect(map.search("").isEmpty)
        #expect(map.search(" \n").isEmpty)
    }

    @Test func searchFindsNodesInTheOrderTheyWereMade() {
        var map = MindMap()
        let ids = (0..<12).map { node(&map, "Plan \($0)") }
        #expect(map.search("plan") == ids)
    }

    @Test func searchFindsANodeAFoldHides() throws {
        var map = MindMap()
        let center = newCenter(&map)
        let main = map.tab(from: center)
        let sub = map.tab(from: main)
        map.setTitle("Işık", of: sub)
        map.setFolded(true, node: main)
        try #require(map.hiddenNodes() == [sub])
        #expect(map.search("isik") == [sub])
    }

    // MARK: Reveal

    @Test func revealUnfoldsEveryFoldAboveTheNodeAndKeepsTheOthers() throws {
        var map = MindMap()
        let center = newCenter(&map)
        let outer = map.tab(from: center)
        let inner = map.tab(from: outer)
        let found = map.tab(from: inner)
        let below = map.tab(from: found)
        let elsewhere = map.tab(from: center)
        let elsewhereChild = map.tab(from: elsewhere)
        for id in [outer, inner, found, elsewhere] {
            map.setFolded(true, node: id)
        }
        try #require(map.hiddenNodes() == [inner, found, below, elsewhereChild])

        map.reveal(found)

        #expect(!map.nodes[outer]!.isFolded)
        #expect(!map.nodes[inner]!.isFolded)
        #expect(map.nodes[found]!.isFolded)
        #expect(map.nodes[elsewhere]!.isFolded)
        #expect(map.hiddenNodes() == [below, elsewhereChild])
    }

    /// Two folded nodes each hide the node. Unfolding one would show it, and reveal
    /// unfolds both.
    @Test func revealUnfoldsTheFoldsOnEveryPathToANodeWithTwoSources() throws {
        var map = MindMap()
        let center = newCenter(&map)
        let first = map.tab(from: center)
        let second = map.tab(from: center)
        let found = map.tab(from: first)
        try connect(&map, second, found)
        map.setFolded(true, node: first)
        map.setFolded(true, node: second)
        try #require(map.hiddenNodes() == [found])

        map.reveal(found)

        #expect(!map.nodes[first]!.isFolded)
        #expect(!map.nodes[second]!.isFolded)
        #expect(map.hiddenNodes().isEmpty)
    }

    @Test func revealLeavesANodeNoFoldHidesAsItIs() throws {
        var map = MindMap()
        let center = newCenter(&map)
        let open = map.tab(from: center)
        let folded = map.tab(from: center)
        let found = map.tab(from: open)
        try connect(&map, folded, found)
        map.setFolded(true, node: folded)
        try #require(map.hiddenNodes().isEmpty)
        let before = map

        map.reveal(found)

        #expect(map == before)
    }

    // MARK: Center list

    @Test func theCenterListShowsCentersInTheOrderTheyWereMadeWithTheirCenterTitles() throws {
        var map = MindMap()
        let centers = (0..<8).map { _ in newCenter(&map) }
        for (index, id) in centers.enumerated() {
            map.setTitle("Root \(index)", of: id)
        }
        try map.setCenterTitle("Sheet three", of: centers[3])
        _ = node(&map, "Free")

        #expect(map.centerList().map(\.id) == centers)
        #expect(map.centerList().map(\.title) == ["Root 0", "Root 1", "Root 2", "Sheet three", "Root 4", "Root 5", "Root 6", "Root 7"])
    }

    @Test func anXMindFilesCentersAreListedInItsSheetsOrder() throws {
        let sheets = ["Zeta", "Alpha", "Mu", "Beta"].enumerated().map { index, title in
            #"{"id": "s\#(index)", "title": "\#(title)", "rootTopic": {"id": "r\#(index)", "title": "Root"}}"#
        }
        let data = try archive(["content.json": Data("[\(sheets.joined(separator: ","))]".utf8)])
        let map = try XMindImport(data: data).map
        #expect(map.centerList().map(\.title) == ["Zeta", "Alpha", "Mu", "Beta"])
    }

    // MARK: Minimap

    /// Two 100 × 40 boxes, centered at (0, 0) and (300, 100), cover 400 × 140 from
    /// (-50, -20). In 200 × 200 the scale is 0.5, and the 200 × 70 drawing sits 65 down.
    @Test func theMinimapFitsTheCanvasInItsMiddle() {
        var map = MindMap()
        let left = map.addFreeNode(at: .zero)
        let right = map.addFreeNode(at: CGPoint(x: 300, y: 100))
        let size = CGSize(width: 100, height: 40)
        let canvas = Canvas(map: map, sizes: [left: size, right: size], centerTitleSizes: [:])

        let minimap = Minimap(canvas: canvas, size: CGSize(width: 200, height: 200))

        #expect(minimap.boxes.map(\.frame) == [CGRect(x: 0, y: 65, width: 50, height: 20), CGRect(x: 150, y: 115, width: 50, height: 20)])
        #expect(minimap.frame(of: CGRect(x: 0, y: 0, width: 200, height: 100)) == CGRect(x: 25, y: 75, width: 100, height: 50))
        #expect(minimap.canvasPoint(at: CGPoint(x: 100, y: 100)) == CGPoint(x: 150, y: 50))
    }

    @Test func anEmptyMapsMinimapHasNoBoxesAndFiniteFrames() {
        var measurer = NodeMeasurer()
        let minimap = Minimap(canvas: Canvas(map: MindMap(), measurer: &measurer), size: CGSize(width: 200, height: 200))
        #expect(minimap.boxes.isEmpty)
        #expect(minimap.frame(of: CGRect(x: 0, y: 0, width: 10, height: 10)) == CGRect(x: 100, y: 100, width: 10, height: 10))
    }

    /// Mindy's theme fills a center and a free node, and leaves a sub node unfilled, in
    /// the first palette color that flows from its main node.
    @Test func aMinimapBoxTakesItsNodesFillOrItsFlowColorWhenUnfilled() {
        var map = MindMap()
        let center = newCenter(&map)
        let sub = map.tab(from: map.tab(from: center))
        let free = map.addFreeNode(at: CGPoint(x: 0, y: 400))
        var measurer = NodeMeasurer()
        let canvas = Canvas(map: map, measurer: &measurer)

        let minimap = Minimap(canvas: canvas, size: CGSize(width: 300, height: 300))

        let color = { (id: NodeID) in minimap.boxes.first { $0.frame == minimap.frame(of: canvas.boxes[id]!) }?.color }
        #expect(color(center) == RGBAColor(red: 0.2, green: 0.29, blue: 0.43))
        #expect(color(sub) == RGBAColor(red: 0.89, green: 0.34, blue: 0.3))
        #expect(color(free) == RGBAColor(red: 0.93, green: 0.95, blue: 0.98))
    }
}

import CoreGraphics
import Testing
@testable import MindyCore

private func centerWithMain(_ map: inout MindMap) -> (center: NodeID, main: NodeID) {
    let center = map.addFreeNode(at: .zero)
    map.markCenter(center, places: [:])
    return (center, map.tab(from: center))
}

private func structuralLink(to target: NodeID, in map: MindMap) throws -> LinkID {
    try #require(map.links.first { $0.isStructural && $0.target == target }).id
}

@Suite("Looks")
struct LooksTests {
    /// The main node's fill is the palette's red, (0.89, 0.34, 0.3), on which white
    /// passes the contrast rule. Underlined, its text stands on the white background,
    /// where only black does.
    @Test func anUnderlinedNodesTextContrastsWithTheBackgroundNotWithItsFill() {
        var map = MindMap()
        let (_, main) = centerWithMain(&map)
        #expect(map.looks().nodes[main]?.text == .white)
        var style = map.nodes[main]!.style
        style.shape = .underline
        map.setStyle(style, of: main)
        #expect(map.looks().nodes[main]?.text == .black)
    }

    /// Mindy's own links are curves 1.5 wide.
    @Test func aNodesOwnLinkWidthAndShapeAreThoseOfTheLinksItGivesAndTheCanvasDrawsThem() throws {
        var map = MindMap()
        let (_, main) = centerWithMain(&map)
        let sub = map.tab(from: main)
        var style = map.nodes[main]!.style
        style.linkWidth = 4
        style.linkShape = .elbow
        map.setStyle(style, of: main)
        let (toMain, toSub) = try (structuralLink(to: main, in: map), structuralLink(to: sub, in: map))
        let looks = map.looks()
        #expect(looks.links[toMain].map { [$0.width] } == [1.5])
        #expect(looks.links[toMain]?.shape == .curve)
        #expect(looks.links[toSub].map { [$0.width] } == [4])
        #expect(looks.links[toSub]?.shape == .elbow)
        let canvas = Canvas(map: map, sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }, centerTitleSizes: [:])
        #expect(canvas.structuralLinks[toMain]?.shape == .curve)
        #expect(canvas.structuralLinks[toSub]?.shape == .elbow)
    }

    @Test func onlyTheLinksACenterGivesTaper() throws {
        var map = MindMap()
        let (_, main) = centerWithMain(&map)
        let sub = map.tab(from: main)
        var theme = Theme.mindy
        theme.taperedMainLinks = true
        map.updateTheme(theme)
        let looks = map.looks()
        #expect(try looks.links[structuralLink(to: main, in: map)]?.tapered == true)
        #expect(try looks.links[structuralLink(to: sub, in: map)]?.tapered == false)
    }

    @Test func theMapsOwnBackgroundTakesThePlaceOfItsThemes() {
        var map = MindMap()
        let red = RGBAColor(red: 1, green: 0, blue: 0)
        #expect(map.looks().background == Theme.mindy.background)
        map.setBackground(red)
        #expect(map.looks().background == red)
    }

    /// The two free nodes chose different themes, so the node both give a link to uses
    /// the map's, Mindy's, and with two sources it takes the theme's sub color. The links
    /// to it are drawn in that color, not in the sub color of their sources' themes.
    @Test func aLinkIsDrawnInTheColorOfItsTargetsTheme() throws {
        var map = MindMap()
        let first = map.addFreeNode(at: .zero)
        let second = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        let shared = map.tab(from: first)
        let link = try map.drawLink(from: second, to: shared)
        try map.setStructural(true, link: link, places: [shared: CGPoint(x: 200, y: 150)])
        for (id, color) in [(first, RGBAColor(red: 0, green: 1, blue: 0)), (second, RGBAColor(red: 0, green: 0, blue: 1))] {
            var theme = flowTheme("\(id.value)", palette: nil, subColorFlows: false)
            theme.sub.color = color
            try map.setOwnTheme(theme, of: id)
        }
        let looks = map.looks()
        #expect(try looks.links[structuralLink(to: shared, in: map)]?.color == Theme.mindy.sub.color)
        #expect(looks.links[link]?.color == Theme.mindy.sub.color)
    }

    /// Mindy's own theme sets free nodes in 16 and sub nodes in 13 points.
    @Test func aNodeIsSetInTheFontOfTheThemeItUses() throws {
        var map = MindMap()
        let plain = map.addFreeNode(at: .zero)
        let plainSub = map.tab(from: plain)
        let themed = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        let themedSub = map.tab(from: themed)
        var big = flowTheme("big", palette: nil, subColorFlows: true)
        big.free.font.size = 30
        big.sub.font.size = 22
        try map.setOwnTheme(big, of: themed)
        let sizes = map.textStyles().mapValues(\.font.size)
        #expect([sizes[plain], sizes[plainSub], sizes[themed], sizes[themedSub]] == [16, 13, 30, 22])
    }

    /// Measuring and drawing use the same text style, the node's own font included.
    @Test func aNodeIsMeasuredInTheTextStyleItIsDrawnIn() {
        var map = MindMap()
        let (center, main) = centerWithMain(&map)
        var style = map.nodes[main]!.style
        style.fontFamily = "Courier"
        style.fontSize = 30
        style.fontWeight = 700
        style.italic = true
        style.alignment = .right
        map.setStyle(style, of: main)
        let looks = map.looks()
        let styles = map.textStyles()
        #expect(styles[main]?.font == TextFont(family: "Courier", size: 30, weight: 700, italic: true))
        #expect(styles[main]?.alignment == .right)
        #expect(styles[main] == looks.nodes[main]?.textStyle)
        #expect(styles[center] == looks.nodes[center]?.textStyle)
    }
}

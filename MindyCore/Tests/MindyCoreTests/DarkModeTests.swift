import CoreGraphics
import Foundation
import Testing
@testable import MindyCore

private let white = RGBAColor(red: 1, green: 1, blue: 1)
private let black = RGBAColor(red: 0, green: 0, blue: 0)
private let red = RGBAColor(red: 1, green: 0, blue: 0)

/// The expected colors are worked out by hand: a gray of lightness L turns into
/// 0.12 + 0.8 × (1 − L), with its hue and saturation kept.
private func near(_ color: RGBAColor?, _ red: Double, _ green: Double, _ blue: Double) -> Bool {
    guard let color else { return false }
    return abs(color.red - red) < 0.001 && abs(color.green - green) < 0.001 && abs(color.blue - blue) < 0.001
}

/// Counts, over every new-format archive map, the texts and links that could be told from
/// what they stand on in light and can hardly be in dark, and prints them for the note in
/// docs/plan.md, T18. A text needs a contrast of 3 and a link 1.5.
@Suite("Dark mode over the XMind archive")
struct DarkModeArchiveTests {
    @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
    func countsTheTextsAndLinksDarkModeMakesHardToSee() throws {
        let archive = URL(filePath: try #require(archivePath), directoryHint: .isDirectory)
        let files = try newFormatFiles(in: archive)
        try #require(!files.isEmpty)
        var (texts, lostTexts, links, lostLinks, turned) = (0, 0, 0, 0, 0)
        for path in files {
            let looks = try MindMap(xmind: Data(contentsOf: archive.appending(path: path))).looks()
            guard DarkMode.turns(canvas: looks.background) else { continue }
            turned += 1
            let dark = DarkMode.looks(looks)
            for (id, look) in looks.nodes {
                texts += 1
                let before = look.text.contrast(with: DarkMode.background(of: look, on: looks.background))
                let after = dark.nodes[id]!.text.contrast(with: DarkMode.background(of: dark.nodes[id]!, on: dark.background))
                if before >= 3, after < 3 { lostTexts += 1 }
            }
            for (id, look) in looks.links {
                links += 1
                if look.color.contrast(with: looks.background) >= 1.5, dark.links[id]!.color.contrast(with: dark.background) < 1.5 {
                    lostLinks += 1
                }
            }
        }
        print("DARK MODE: \(turned) of \(files.count) maps turn; in them \(lostTexts) of \(texts) texts and \(lostLinks) of \(links) links lose their contrast")
        #expect(texts > 0)
    }
}

@Suite("Dark mode")
struct DarkModeTests {
    @Test func graysTurnAroundAndVividColorsStay() {
        #expect(near(DarkMode.color(white), 0.12, 0.12, 0.12))
        #expect(near(DarkMode.color(black), 0.92, 0.92, 0.92))
        #expect(near(DarkMode.color(RGBAColor(red: 0.9, green: 0.9, blue: 0.9)), 0.2, 0.2, 0.2))
        #expect(DarkMode.color(red) == red)
        #expect(DarkMode.color(RGBAColor(red: 0.95, green: 0.6, blue: 0.22)) == RGBAColor(red: 0.95, green: 0.6, blue: 0.22))
    }

    @Test func onlyAMapWithALightGrayCanvasTurns() {
        #expect(DarkMode.turns(canvas: white))
        #expect(DarkMode.turns(canvas: RGBAColor(red: 0.95, green: 0.96, blue: 0.9)))
        #expect(!DarkMode.turns(canvas: RGBAColor(red: 0.2, green: 0.2, blue: 0.2)))
        #expect(!DarkMode.turns(canvas: RGBAColor(red: 1, green: 0.95, blue: 0.6)))
    }

    @Test func aLayerDrawsAMapWithADarkCanvasAsItIs() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        map.setBackground(RGBAColor(red: 0.2, green: 0.2, blue: 0.2))
        let canvas = Canvas(map: map, sizes: [free: CGSize(width: 100, height: 40)], centerTitleSizes: [:])
        let layer = CanvasLayer(canvas: canvas)
        let light = try #require(layer.nodeLayers[free]?.look)
        layer.isDark = true
        layer.update(to: canvas)
        #expect(layer.nodeLayers[free]?.look == light)
        #expect(!layer.drawsDark)
    }

    /// Dark blue has lightness 0.25 and full saturation, so it turns into lightness 0.72:
    /// its highest channel 1 and its lowest 0.44.
    @Test func aTextTurnsExactlyWhenWhatItStandsOnTurns() {
        #expect(near(DarkMode.text(black, over: white), 0.92, 0.92, 0.92))
        #expect(near(DarkMode.text(RGBAColor(red: 0, green: 0, blue: 0.5), over: white), 0.44, 0.44, 1))
        #expect(DarkMode.text(white, over: red) == white)
        #expect(DarkMode.text(black, over: RGBAColor(red: 0.95, green: 0.6, blue: 0.22)) == black)
    }

    @Test func aNodesTextAndTitleRunsTurnWithItsFillOrWithTheCanvasWhenItHasNone() {
        let plain = NodeLook(color: red, fill: nil, text: black, border: black, borderWidth: 1, shape: .rect, textStyle: .centerTitle)
        let filled = NodeLook(color: red, fill: red, text: black, border: nil, borderWidth: 1, shape: .rect, textStyle: .centerTitle)
        let pale = NodeLook(color: red, fill: white, text: black, border: nil, borderWidth: 1, shape: .rect, textStyle: .centerTitle)
        let looks = DarkMode.looks(Looks(
            nodes: [NodeID(value: 1): plain, NodeID(value: 2): filled, NodeID(value: 3): pale],
            links: [:], background: white
        ))
        #expect(near(looks.background, 0.12, 0.12, 0.12))
        #expect(near(looks.nodes[NodeID(value: 1)]?.text, 0.92, 0.92, 0.92))
        #expect(near(looks.nodes[NodeID(value: 1)]?.border, 0.92, 0.92, 0.92))
        #expect(looks.nodes[NodeID(value: 1)]?.color == red)
        #expect(looks.nodes[NodeID(value: 2)]?.text == black)
        #expect(looks.nodes[NodeID(value: 2)]?.fill == red)
        #expect(near(looks.nodes[NodeID(value: 3)]?.fill, 0.12, 0.12, 0.12))
        #expect(near(looks.nodes[NodeID(value: 3)]?.text, 0.92, 0.92, 0.92))

        var face = NodeFace(title: "ab")
        face.titleRuns = [TitleRun(text: "a", format: TextFormat(color: black)), TitleRun(text: "b")]
        #expect(near(DarkMode.face(face, of: plain, on: white).titleRuns[0].format.color, 0.92, 0.92, 0.92))
        #expect(DarkMode.face(face, of: plain, on: white).titleRuns[1].format.color == nil)
        #expect(DarkMode.face(face, of: filled, on: white).titleRuns[0].format.color == black)
    }

    @Test func aTitleEditorReadsTheMapsOwnColorsBackAndKeepsAColorChosenWhileDark() {
        let shownBlack = RGBAColor(red: 0.92, green: 0.92, blue: 0.92)
        let gray = RGBAColor(red: 0.3, green: 0.3, blue: 0.3)
        #expect(DarkMode.readBack(shownBlack, run: black, textColor: gray, over: white) == black)
        #expect(DarkMode.readBack(DarkMode.text(gray, over: white), run: nil, textColor: gray, over: white) == gray)
        #expect(DarkMode.readBack(red, run: black, textColor: gray, over: white) == red)
        #expect(DarkMode.readBack(black, run: black, textColor: gray, over: red) == black)
    }

    @Test func aLayerDrawsTheDarkColorsOnlyWhileItIsDark() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        map.setTitle([TitleRun(text: "a", format: TextFormat(color: black)), TitleRun(text: "b")], of: free)
        let canvas = Canvas(map: map, sizes: [free: CGSize(width: 100, height: 40)], centerTitleSizes: [:])
        let layer = CanvasLayer(canvas: canvas)
        let light = try #require(layer.nodeLayers[free]?.look.text)
        layer.isDark = true
        layer.update(to: canvas)
        #expect(layer.drawsDark)
        #expect(layer.nodeLayers[free]?.look.text == DarkMode.text(light, over: canvas.looks.background))
        #expect(layer.nodeLayers[free]?.look.text != light)
        #expect(near(layer.nodeLayers[free]?.face.titleRuns.first?.format.color, 0.92, 0.92, 0.92))
        layer.isDark = false
        layer.update(to: canvas)
        #expect(!layer.drawsDark)
        #expect(layer.nodeLayers[free]?.look.text == light)
        #expect(layer.nodeLayers[free]?.face.titleRuns.first?.format.color == black)
    }
}

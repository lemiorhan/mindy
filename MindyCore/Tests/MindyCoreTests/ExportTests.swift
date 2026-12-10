import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import QuartzCore
import Testing
@testable import MindyCore

private let nodeSize = CGSize(width: 100, height: 40)

private func fixedSizes(_ map: MindMap, _ size: CGSize = nodeSize) -> Canvas {
    Canvas(map: map, sizes: map.nodes.mapValues { _ in size }, centerTitleSizes: [:])
}

private func newCenter(_ map: inout MindMap, _ title: String, at place: CGPoint = .zero) -> NodeID {
    let id = map.addFreeNode(at: place)
    map.markCenter(id, places: [:])
    map.setTitle(title, of: id)
    return id
}

private func tab(_ map: inout MindMap, from source: NodeID, _ title: String) -> NodeID {
    let id = map.tab(from: source)
    map.setTitle(title, of: id)
    return id
}

private func connect(_ map: inout MindMap, _ source: NodeID, _ target: NodeID) throws {
    let link = try map.drawLink(from: source, to: target)
    try map.setStructural(true, link: link, places: [target: CGPoint(x: 7, y: 7)])
}

private func text(of pdf: Data) throws -> String {
    try #require(PDFDocument(data: pdf)?.string)
}

/// A PNG's pixels as 8-bit sRGB, with y growing downward like the canvas's.
private struct Pixels {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(png: Data) throws {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == "public.png")
        self.init(image: try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

    static func dpi(ofPNG png: Data) throws -> (width: Double, height: Double) {
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return (try #require(properties[kCGImagePropertyDPIWidth] as? Double), try #require(properties[kCGImagePropertyDPIHeight] as? Double))
    }

    /// The PDF's first page, two pixels a point.
    init(pdf: Data) throws {
        let provider = try #require(CGDataProvider(data: pdf as CFData))
        let page = try #require(CGPDFDocument(provider)?.page(at: 1))
        let box = page.getBoxRect(.mediaBox)
        let context = try #require(CGContext(
            data: nil, width: Int(box.width * 2), height: Int(box.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.scaleBy(x: 2, y: 2)
        context.drawPDFPage(page)
        self.init(image: try #require(context.makeImage()))
    }

    init(image: CGImage) {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        self.bytes = bytes
    }

    func isColor(_ color: RGBAColor, at x: Int, _ y: Int) -> Bool {
        guard (0..<width).contains(x), (0..<height).contains(y) else { return false }
        let start = (y * width + x) * 4
        return zip(bytes[start..<start + 3], [color.red, color.green, color.blue])
            .allSatisfy { abs(Int($0) - Int(($1 * 255).rounded())) <= 2 }
    }

    /// A thin line's own pixel is blended with what is around it.
    func hasColor(_ color: RGBAColor, near x: Int, _ y: Int) -> Bool {
        (x - 1...x + 1).contains { x in (y - 1...y + 1).contains { y in isColor(color, at: x, y) } }
    }
}

@Suite("Export")
struct ExportTests {
    @Test func aPDFKeepsEveryTitleAndLinkTextTheCanvasShowsAsTextAndLeavesOutWhatAFoldHides() throws {
        var map = MindMap()
        let center = newCenter(&map, "Budget plan")
        try map.setCenterTitle("Sheet one", of: center)
        let costs = map.tab(from: center)
        map.setTitle([TitleRun(text: "Costs ", format: TextFormat(fontWeight: 700)), TitleRun(text: "and Işık")], of: costs)
        let rent = tab(&map, from: costs, "Rent")
        let tax = tab(&map, from: center, "Tax")
        _ = tab(&map, from: tax, "VAT")
        map.setFolded(true, node: tax)
        let paidFrom = try map.drawLink(from: rent, to: tax)
        try map.setText("Paid from", ofLink: paidFrom)
        let free = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        map.setTitle("Loose note", of: free)
        var measurer = NodeMeasurer()

        let pdf = try text(of: try #require(CanvasExport(canvas: Canvas(map: map, measurer: &measurer))).pdfData())

        for title in ["Sheet one", "Budget plan", "Costs and Işık", "Rent", "Tax", "Loose note", "Paid from"] {
            #expect(pdf.contains(title), "\(title)")
        }
        #expect(!pdf.contains("VAT"))
    }

    @Test func aMapWithNothingOnItHasNoExport() {
        #expect(CanvasExport(canvas: fixedSizes(MindMap())) == nil)
    }

    // MARK: The selected part

    /// "Hidden" sits under a folded node, and "Shared" is shown through "Other". The
    /// links from "Hidden" to "Shared" are not drawn, so "Shared" is not reached from
    /// "Picked".
    @Test func theSelectedPartReachesOnlyThroughDrawnStructuralLinks() throws {
        var map = MindMap()
        let center = newCenter(&map, "Center")
        let picked = tab(&map, from: center, "Picked")
        let other = tab(&map, from: center, "Other")
        let folded = tab(&map, from: picked, "Folded")
        let hidden = tab(&map, from: folded, "Hidden")
        let shared = tab(&map, from: other, "Shared")
        try connect(&map, hidden, shared)
        let spare = tab(&map, from: center, "Spare")
        _ = tab(&map, from: spare, "Under spare")
        map.setFolded(true, node: folded)
        map.setFolded(true, node: spare)
        let inside = try map.drawLink(from: folded, to: picked)
        let outward = try map.drawLink(from: picked, to: other)
        let canvas = fixedSizes(map)
        try #require(canvas.boxes[shared] != nil && canvas.foldBadges[spare] != nil)

        let part = canvas.part(from: [picked])

        #expect(Set(part.boxes.keys) == [picked, folded])
        #expect(part.order == [picked, folded].sorted { $0.value < $1.value })
        #expect(Set(part.structuralLinks.keys) == Set(map.links.filter { $0.source == picked && $0.target == folded }.map(\.id)))
        #expect(Set(part.relationshipLinks.keys) == [inside])
        #expect(Set(part.arrowheads.keys) == [inside])
        #expect(Set(part.sourceArrowheads.keys) == [inside])
        #expect(Set(part.foldBadges.keys) == [folded])
        #expect(canvas.relationshipLinks[outward] != nil)
    }

    @Test func theSelectedPartKeepsTheCenterTitlesOfTheCentersInIt() throws {
        var map = MindMap()
        let first = newCenter(&map, "First")
        let second = newCenter(&map, "Second", at: CGPoint(x: 1000, y: 0))
        let canvas = Canvas(map: map, sizes: map.nodes.mapValues { _ in nodeSize }, centerTitleSizes: [first: nodeSize, second: nodeSize])

        #expect(Set(canvas.part(from: [second]).centerTitles.keys) == [second])
    }

    @Test func theSelectedPartIsAsLargeAsWhatItDraws() {
        var map = MindMap()
        let left = map.addFreeNode(at: .zero)
        _ = map.addFreeNode(at: CGPoint(x: 1000, y: 0))

        #expect(fixedSizes(map).part(from: [left]).bounds == CGRect(x: -50, y: -20, width: 100, height: 40))
    }

    // MARK: Size

    /// The node is 100 × 40 points, and the margin 20 on each side.
    @Test func aPNGHasTwoPixelsAPointAndAPDFPageOnePointAPoint() throws {
        var map = MindMap()
        _ = map.addFreeNode(at: .zero)
        let export = try #require(CanvasExport(canvas: fixedSizes(map)))

        let png = try Pixels(png: try export.pngData())
        let page = try #require(PDFDocument(data: export.pdfData())?.page(at: 0)).bounds(for: .mediaBox)

        #expect((png.width, png.height) == (280, 160))
        #expect(page.size == CGSize(width: 140, height: 80))
        let dpi = try Pixels.dpi(ofPNG: try export.pngData())
        #expect(dpi.width == 144 && dpi.height == 144)
    }

    /// 20040 × 140 points with the margin. At 16384 / 20040 the height is 114.46 pixels,
    /// at 14400 / 20040 it is 100.6 points.
    @Test func aLongMapIsScaledDownToTheLongestSideAPNGAndAPDFPageCanHave() throws {
        var map = MindMap()
        _ = map.addFreeNode(at: .zero)
        let export = try #require(CanvasExport(canvas: fixedSizes(map, CGSize(width: 20000, height: 100))))

        let png = try Pixels(png: try export.pngData())
        let page = try #require(PDFDocument(data: export.pdfData())?.page(at: 0)).bounds(for: .mediaBox)

        #expect((png.width, png.height) == (16384, 115))
        #expect(page.width == 14400)
        #expect(abs(page.height - 100.599) < 0.01)
        // 72 × 16384 / 20040
        #expect(abs(try Pixels.dpi(ofPNG: try export.pngData()).width - 58.865) < 0.01)
    }

    // MARK: What is drawn

    /// "Free" sits below the center, so a picture drawn upside down swaps them. The
    /// arrowhead is drawn after the fold badge, whose drawing turns the context over.
    @Test func aPNGDrawsTheNodesTheBackgroundAndTheLinksWhereTheCanvasHasThem() throws {
        var map = MindMap()
        let center = newCenter(&map, "Plan")
        let main = tab(&map, from: center, "Costs")
        _ = tab(&map, from: main, "Rent")
        map.setFolded(true, node: main)
        let free = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        let link = try map.drawLink(from: free, to: center)
        let canvas = fixedSizes(map)
        try #require(canvas.foldBadges[main] != nil)
        try #require(canvas.looks.links[link]?.targetArrow == .triangle)
        let area = canvas.bounds.insetBy(dx: -20, dy: -20)
        let png = try Pixels(png: try #require(CanvasExport(canvas: canvas)).pngData())
        func pixel(_ point: CGPoint) -> (Int, Int) {
            (Int(((point.x - area.minX) * 2).rounded(.down)), Int(((point.y - area.minY) * 2).rounded(.down)))
        }
        func inside(_ box: CGRect) -> (Int, Int) {
            pixel(CGPoint(x: box.minX + 8, y: box.minY + 8))
        }
        let arrow = canvas.arrowheads[link]!
        let arrowMiddle = CGPoint(x: (arrow.tip.x + arrow.corner1.x + arrow.corner2.x) / 3, y: (arrow.tip.y + arrow.corner1.y + arrow.corner2.y) / 3)
        let structural = map.links.first { $0.isStructural && $0.source == center }!.id
        let curve = canvas.structuralLinks[structural]!
        try #require(curve.shape == .curve && canvas.looks.links[structural]?.tapered == false)
        let curveMiddle = CGPoint(
            x: (curve.start.x + 3 * curve.control1.x + 3 * curve.control2.x + curve.end.x) / 8,
            y: (curve.start.y + 3 * curve.control1.y + 3 * curve.control2.y + curve.end.y) / 8
        )

        #expect(png.isColor(canvas.looks.background, at: 0, 0))
        #expect(png.isColor(RGBAColor(red: 0.2, green: 0.29, blue: 0.43), at: inside(canvas.boxes[center]!).0, inside(canvas.boxes[center]!).1))
        #expect(png.isColor(RGBAColor(red: 0.93, green: 0.95, blue: 0.98), at: inside(canvas.boxes[free]!).0, inside(canvas.boxes[free]!).1))
        #expect(png.isColor(canvas.looks.links[link]!.color, at: pixel(arrowMiddle).0, pixel(arrowMiddle).1))
        #expect(png.hasColor(canvas.looks.links[structural]!.color, near: pixel(curveMiddle).0, pixel(curveMiddle).1))
    }

    /// Text taken out of a PDF does not tell whether the page is upside down.
    @Test func aPDFDrawsTheNodesWhereTheCanvasHasThem() throws {
        var map = MindMap()
        let center = newCenter(&map, "Plan")
        let free = map.addFreeNode(at: CGPoint(x: 0, y: 300))
        let canvas = fixedSizes(map)
        let area = canvas.bounds.insetBy(dx: -20, dy: -20)
        let page = try Pixels(pdf: try #require(CanvasExport(canvas: canvas)).pdfData())
        func inside(_ box: CGRect) -> (Int, Int) {
            (Int((box.minX + 8 - area.minX) * 2), Int((box.minY + 8 - area.minY) * 2))
        }

        #expect(page.isColor(canvas.looks.background, at: 0, 0))
        #expect(page.isColor(RGBAColor(red: 0.2, green: 0.29, blue: 0.43), at: inside(canvas.boxes[center]!).0, inside(canvas.boxes[center]!).1))
        #expect(page.isColor(RGBAColor(red: 0.93, green: 0.95, blue: 0.98), at: inside(canvas.boxes[free]!).0, inside(canvas.boxes[free]!).1))
    }

    /// Core Animation's own drawing of the link layers is what the export has to match:
    /// a wide structural link, a dashed relationship and a dotted one, whose dots are
    /// zero-length dashes that only a round cap shows.
    @Test func linksAreExportedAsCoreAnimationDrawsThem() throws {
        var map = MindMap()
        let center = newCenter(&map, "Plan")
        let first = tab(&map, from: center, "First")
        let second = tab(&map, from: center, "Second")
        let third = tab(&map, from: center, "Third")
        let dashed = try map.drawLink(from: first, to: second)
        let dotted = try map.drawLink(from: second, to: third)
        let structural = map.links.firstIndex { $0.isStructural && $0.target == first }!
        map.links[structural].style.width = 6
        let dot = map.links.firstIndex { $0.id == dotted }!
        map.links[dot].style.pattern = .dot
        map.links[dot].style.width = 3
        let canvas = fixedSizes(map)
        try #require(canvas.looks.links[dashed]?.pattern == .dash)
        let layer = CanvasLayer(canvas: canvas)
        layer.sublayers = layer.sublayers!.filter { $0 is CAShapeLayer && $0 !== layer.selectionLayer && $0 !== layer.guideLayer }
        let area = canvas.bounds.insetBy(dx: -20, dy: -20)
        func alphas(_ draw: (CGContext) -> Void) throws -> [UInt8] {
            let width = Int(area.width * 2), height = Int(area.height * 2)
            let context = try #require(CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 2, y: -2)
            context.translateBy(x: -area.minX, y: -area.minY)
            draw(context)
            let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            return (0..<width * height).map { pixels[$0 * 4 + 3] }
        }

        let byCoreAnimation = try alphas { layer.render(in: $0) }
        let byExport = try alphas { layer.drawForExport(in: $0) }

        let drawn = byCoreAnimation.filter { $0 > 0 }.count
        let different = zip(byCoreAnimation, byExport).filter { abs(Int($0) - Int($1)) > 64 }.count
        #expect(drawn > 1000)
        #expect(different * 100 < drawn, "\(different) of \(drawn) drawn pixels differ")
    }

    @Test func theSelectionIsNotDrawn() throws {
        var map = MindMap()
        let node = map.addFreeNode(at: .zero)
        let canvas = fixedSizes(map)
        let export = try #require(CanvasExport(canvas: canvas))
        let layer = CanvasLayer(canvas: canvas)
        layer.selection = [node]
        layer.guide = (CGPoint(x: -50, y: -30), CGPoint(x: 50, y: -30))
        let context = CGContext(
            data: nil, width: 280, height: 160, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.translateBy(x: 0, y: 160)
        context.scaleBy(x: 2, y: -2)
        context.translateBy(x: -export.area.minX, y: -export.area.minY)

        layer.drawForExport(in: context)

        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = context.bytesPerRow
        for (y, drawing) in [(-23, "selection"), (-30, "guide")] {
            let row = (y - Int(export.area.minY)) * 2
            #expect((0..<280).allSatisfy { pixels[row * bytesPerRow + $0 * 4 + 3] == 0 }, "\(drawing)")
        }
    }

    @Test func aLayerOfAKindTheExportDoesNotKnowStopsIt() async {
        await #expect(processExitsWith: .failure) {
            var map = MindMap()
            _ = map.addFreeNode(at: .zero)
            let layer = CanvasLayer(canvas: Canvas(map: map, sizes: map.nodes.mapValues { _ in CGSize(width: 100, height: 40) }, centerTitleSizes: [:]))
            layer.addSublayer(CALayer())
            let context = CGContext(
                data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            layer.drawForExport(in: context)
        }
    }
}

extension LargestArchiveMapCosts {
    /// What exporting the largest archive map costs, in the debug build `swift test`
    /// makes. It has no time limit. What it measured is in docs/plan.md, T13.
    @Suite("Export cost")
    struct ExportCostTests {
        @Test(.enabled(if: archivePath != nil, "Set MINDY_XMIND_ARCHIVE to the XMind archive folder"))
        func measuresExportingTheLargestMap() throws {
            let largest = try LargestArchiveMapCosts.largestArchiveMap()
            var measurer = NodeMeasurer()
            let export = try #require(CanvasExport(canvas: Canvas(map: largest, measurer: &measurer)))
            var png = Data()
            var pdf = Data()
            let pngTime = try ContinuousClock().measure { png = try export.pngData() }
            let pdfTime = ContinuousClock().measure { pdf = export.pdfData() }
            let pixels = try Pixels(png: png)
            let page = try #require(PDFDocument(data: pdf)?.page(at: 0)).bounds(for: .mediaBox)
            print("EXPORT COST: \(largest.nodes.count) nodes; PNG \(pixels.width) × \(pixels.height) px, \(png.count / 1024) KiB in \(pngTime); PDF \(Int(page.width)) × \(Int(page.height)) pt, \(pdf.count / 1024) KiB in \(pdfTime)")
            #expect(max(pixels.width, pixels.height) == 16384)
            #expect(max(page.width, page.height) <= 14400)
        }
    }
}

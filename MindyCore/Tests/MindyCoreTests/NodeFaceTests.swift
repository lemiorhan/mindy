import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import MindyCore

private let style = NodeMeasurer.TextStyle(font: TextFont(size: 13), alignment: .center, padding: CGSize(width: 10, height: 6))
/// ceil(13 × 1.2)
private let side: CGFloat = 16

private func face(
    _ title: String = "Plan", runs: [TitleRun] = [], markers: [String] = [], webAddress: Bool = false, note: Bool = false,
    image: NodeImage? = nil
) -> NodeFace {
    var face = NodeFace(title: title)
    face.titleRuns = runs
    face.markers = markers.map { Marker(id: $0)! }
    face.hasWebAddress = webAddress
    face.hasNote = note
    face.image = image
    return face
}

private struct Bitmap: Hashable {
    let width: Int
    let height: Int
    let data: [UInt8]

    /// Drawn in a context whose y grows downward, so pixel (x, y) is at point (x, y).
    init(width: Int, height: Int, draw: (CGContext) -> Void) {
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        draw(context)
        self.width = width
        self.height = height
        self.data = data
    }

    subscript(x: Int, y: Int) -> [UInt8] {
        let start = (y * width + x) * 4
        return Array(data[start..<start + 4])
    }

    func pixels(in rect: CGRect) -> [[UInt8]] {
        (Int(rect.minY)..<Int(rect.maxY)).flatMap { y in (Int(rect.minX)..<Int(rect.maxX)).map { x in self[x, y] } }
    }

    /// For each row of `rect`, how many of its pixels are inked.
    func inkPerRow(in rect: CGRect) -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: (Int(rect.minY)..<Int(rect.maxY)).map { y in
            (y, (Int(rect.minX)..<Int(rect.maxX)).count { x in self[x, y][3] > 128 })
        })
    }
}

private func isRed(_ pixel: [UInt8]) -> Bool {
    pixel[0] > 150 && pixel[1] < 110 && pixel[2] < 110 && pixel[3] > 200
}

private func isBlue(_ pixel: [UInt8]) -> Bool {
    pixel[0] < 60 && pixel[1] < 60 && pixel[2] > 200 && pixel[3] > 200
}

private func drawn(_ face: NodeFace, showsText: Bool = true) -> (Bitmap, FaceLayout) {
    var measurer = NodeMeasurer()
    let box = CGRect(origin: .zero, size: measurer.size(of: face, style: style))
    let bitmap = Bitmap(width: Int(box.width), height: Int(box.height)) { context in
        NodeMeasurer.draw(face, style: style, in: box, color: CGColor(gray: 0, alpha: 1), showsText: showsText, context: context)
    }
    return (bitmap, NodeMeasurer.layout(face, style: style, in: box))
}

/// Red over blue.
private func redOverBluePNG(width: Int = 4, height: Int = 4) -> Data {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
    context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: height / 2, width: width, height: height - height / 2))
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

@Suite("Node face")
struct NodeFaceTests {
    /// One measurer measures every face, so a size it cached for the bare title would show here.
    @Test func markersAndIconsWidenTheBoxByTheirSquaresAndTheGapsBetween() {
        var measurer = NodeMeasurer()
        let plain = measurer.size(of: face(), style: style)
        #expect(measurer.size(of: face(note: true), style: style) == CGSize(width: plain.width + side + 4, height: max(plain.height, side + 12)))
        #expect(measurer.size(of: face(markers: ["priority-1", "flag-red"]), style: style).width == plain.width + 2 * side + 2 + 4)
        #expect(
            measurer.size(of: face(markers: ["priority-1", "flag-red"], webAddress: true, note: true), style: style).width
                == plain.width + 2 * (2 * side + 2 + 4)
        )
    }

    @Test func anImageSitsAboveTheRowAndWidensTheBoxOnlyWhereItIsWider() {
        var measurer = NodeMeasurer()
        let plain = measurer.size(of: face(), style: style)
        let wide = NodeImage(data: Data(), size: CGSize(width: 200, height: 50))
        #expect(measurer.size(of: face(image: wide), style: style) == CGSize(width: 200 + 20, height: plain.height + 50 + 4))
        let narrow = NodeImage(data: Data(), size: CGSize(width: 10, height: 30))
        #expect(measurer.size(of: face(image: narrow), style: style) == CGSize(width: plain.width, height: plain.height + 30 + 4))
    }

    @Test func aRunIsMeasuredInItsOwnFont() {
        var measurer = NodeMeasurer()
        let plain = measurer.size(of: face(), style: style)
        let large = measurer.size(of: face(runs: [TitleRun(text: "Plan", format: TextFormat(fontSize: 26))]), style: style)
        #expect(large.width - 20 > 1.8 * (plain.width - 20))
        #expect(large.height - 12 > 1.8 * (plain.height - 12))
    }

    @Test func theImageIsOnTopAndTheTextSitsBetweenTheMarkersAndTheIcons() {
        var measurer = NodeMeasurer()
        let plain = measurer.size(of: face(), style: style)
        let textHeight = plain.height - 12
        let marked = face(markers: ["star-red"], note: true, image: NodeImage(data: Data(), size: CGSize(width: 10, height: 30)))
        let box = CGRect(origin: CGPoint(x: 100, y: 200), size: measurer.size(of: marked, style: style))
        let rowTop = 200 + 6 + 30 + 4 as CGFloat
        let rowHeight = max(textHeight, side)
        let text = CGRect(x: 100 + 10 + side + 4, y: rowTop + (rowHeight - textHeight) / 2, width: plain.width - 20, height: textHeight)
        let glyphTop = rowTop + (rowHeight - side) / 2
        #expect(NodeMeasurer.layout(marked, style: style, in: box) == FaceLayout(
            image: CGRect(x: box.midX - 5, y: 206, width: 10, height: 30),
            markers: [CGRect(x: 110, y: glyphTop, width: side, height: side)],
            text: text,
            icons: [CGRect(x: text.maxX + 4, y: glyphTop, width: side, height: side)]
        ))
        #expect(NodeMeasurer.textFrame(marked, style: style, in: box) == text)
    }

    @Test func theImageMarkersIconsAndTextAreDrawnWhereTheLayoutPutsThem() throws {
        let image = NodeImage(data: redOverBluePNG(), size: CGSize(width: 20, height: 20))
        let (bitmap, parts) = drawn(face(markers: ["priority-1"], note: true, image: image))
        let picture = try #require(parts.image)
        #expect(isRed(bitmap[Int(picture.midX), Int(picture.minY) + 2]))
        #expect(isBlue(bitmap[Int(picture.midX), Int(picture.maxY) - 2]))
        let marker = bitmap.pixels(in: parts.markers[0])
        #expect(marker.count(where: isRed) > marker.count / 3)
        #expect(bitmap.pixels(in: parts.icons[0]).contains { $0[3] > 128 })
        #expect(bitmap.pixels(in: parts.text).contains { $0[3] > 128 })

        let (hidden, _) = drawn(face(markers: ["priority-1"], note: true, image: image), showsText: false)
        #expect(hidden.pixels(in: parts.text).allSatisfy { $0[3] == 0 })
        #expect(hidden.pixels(in: parts.markers[0]) == marker)
    }

    @Test func aRunIsDrawnInItsColorWithItsUnderlineAndItsStrikethrough() throws {
        let red = RGBAColor(red: 1, green: 0, blue: 0)
        let (plain, plainParts) = drawn(face())
        #expect(!plain.pixels(in: plainParts.text).contains(where: isRed))
        let (colored, coloredParts) = drawn(face(runs: [TitleRun(text: "Pl"), TitleRun(text: "an", format: TextFormat(color: red))]))
        #expect(colored.pixels(in: coloredParts.text).contains(where: isRed))

        let textWidth = Int(plainParts.text.width)
        let fullRows = { (bitmap: Bitmap, text: CGRect) in
            bitmap.inkPerRow(in: text).filter { $0.value >= textWidth * 9 / 10 }.keys.sorted()
        }
        #expect(fullRows(plain, plainParts.text).isEmpty)
        let (underlined, underlinedParts) = drawn(face(runs: [TitleRun(text: "Plan", format: TextFormat(underline: true))]))
        let underline = try #require(fullRows(underlined, underlinedParts.text).first)
        let (struck, struckParts) = drawn(face(runs: [TitleRun(text: "Plan", format: TextFormat(color: red, strikethrough: true))]))
        let strikethrough = try #require(fullRows(struck, struckParts.text).first)
        #expect(strikethrough < underline - 2)
        #expect(isRed(struck[Int(struckParts.text.midX), strikethrough]))
    }

    @Test func anImageFileTakesItsSizeInPixelsAndShrinksOnlyToFit() {
        let wide = redOverBluePNG(width: 40, height: 10)
        #expect(NodeImage(data: wide)?.size == CGSize(width: 40, height: 10))
        #expect(NodeImage(data: wide, maxSide: 20)?.size == CGSize(width: 20, height: 5))
        #expect(NodeImage(data: wide, maxSide: 100)?.size == CGSize(width: 40, height: 10))
        #expect(NodeImage(data: Data("not an image".utf8)) == nil)
    }

    /// 9 priorities, 10 task steps, and flags and stars in 10 colors.
    @Test func everyMarkerIsDrawnAndNoTwoAlike() {
        #expect(Marker.all.count == 9 + 10 + 10 + 10)
        let drawings = Marker.all.map { marker in
            Bitmap(width: 24, height: 24) { Glyphs.draw(marker, in: CGRect(x: 0, y: 0, width: 24, height: 24), context: $0) }
        }
        #expect(drawings.allSatisfy { $0.data.contains { $0 != 0 } })
        #expect(Set(drawings).count == Marker.all.count)
    }
}

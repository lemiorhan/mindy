import CoreGraphics
import Foundation
import ImageIO
import QuartzCore
import UniformTypeIdentifiers

/// The canvas as a PDF or a PNG, drawn as the window draws it, without the selection.
/// The PDF keeps the text as text, so it can be searched and copied.
public struct CanvasExport {
    static let margin: CGFloat = 20
    /// Acrobat's pages are at most 200 inches a side. The PDF is vector, so scaling it down loses nothing.
    static let longestPDFSide: CGFloat = 14400
    /// Two pixels a point, like a Retina screen, unless the long side would pass `longestPNGSide`.
    static let pngScale: CGFloat = 2
    static let longestPNGSide = 16384

    public let canvas: Canvas
    /// The canvas area drawn: everything on it, and a margin.
    let area: CGRect

    /// Nil when the canvas has nothing to draw.
    public init?(canvas: Canvas) {
        guard !canvas.bounds.isNull else { return nil }
        self.canvas = canvas
        area = canvas.bounds.insetBy(dx: -Self.margin, dy: -Self.margin)
    }

    public func pdfData() -> Data {
        let scale = min(1, Self.longestPDFSide / max(area.width, area.height))
        var page = CGRect(x: 0, y: 0, width: area.width * scale, height: area.height * scale)
        let data = NSMutableData()
        let context = CGContext(consumer: CGDataConsumer(data: data as CFMutableData)!, mediaBox: &page, nil)!
        context.beginPDFPage(nil)
        draw(in: context, size: page.size, scale: scale)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    public struct NotEnoughMemory: LocalizedError {
        public var errorDescription: String? { "There is not enough memory to export this map as a PNG." }
    }

    /// The bitmap is up to `longestPNGSide` pixels square, 4 bytes a pixel, and may not fit in memory.
    public func pngData() throws(NotEnoughMemory) -> Data {
        let scale = min(Self.pngScale, CGFloat(Self.longestPNGSide) / max(area.width, area.height))
        let width = min(Self.longestPNGSide, Int((area.width * scale).rounded(.up)))
        let height = min(Self.longestPNGSide, Int((area.height * scale).rounded(.up)))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw NotEnoughMemory() }
        draw(in: context, size: CGSize(width: width, height: height), scale: scale)
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil)!
        // A point is 1/72 inch, so a viewer that reads the DPI shows the PNG at the canvas's size.
        let dpi = 72 * scale
        CGImageDestinationAddImage(
            destination, context.makeImage()!, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { throw NotEnoughMemory() }
        return data as Data
    }

    /// Core Graphics' y grows upward, and the canvas's downward.
    private func draw(in context: CGContext, size: CGSize, scale: CGFloat) {
        context.setFillColor(canvas.looks.background.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        CanvasLayer(canvas: canvas).drawForExport(in: context)
    }
}

extension CanvasLayer {
    /// Draws each layer the way Core Animation would, so the export cannot drift from
    /// what the window shows. A layer of a kind it does not know stops it, rather than
    /// going missing from every export.
    func drawForExport(in context: CGContext) {
        for layer in sublayers ?? [] where layer !== selectionLayer && layer !== guideLayer {
            context.saveGState()
            switch layer {
            case let shape as CAShapeLayer:
                Self.draw(shape, in: context)
            case is TextLayer, is FoldBadgeLayer:
                context.translateBy(x: layer.frame.minX, y: layer.frame.minY)
                layer.draw(in: context)
            default:
                preconditionFailure("\(type(of: layer)) is not drawn into exports")
            }
            context.restoreGState()
        }
    }

    private static func draw(_ shape: CAShapeLayer, in context: CGContext) {
        guard let path = shape.path else { return }
        if let fill = shape.fillColor {
            context.addPath(path)
            context.setFillColor(fill)
            context.fillPath()
        }
        if let stroke = shape.strokeColor {
            context.addPath(path)
            context.setStrokeColor(stroke)
            context.setLineWidth(shape.lineWidth)
            context.setLineCap(shape.lineCap == .round ? .round : .butt)
            if let dash = shape.lineDashPattern {
                context.setLineDash(phase: shape.lineDashPhase, lengths: dash.map { CGFloat($0.doubleValue) })
            }
            context.strokePath()
        }
    }
}

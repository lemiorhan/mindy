import CoreGraphics
import CoreText
import Foundation

/// Mindy's own drawings of the markers, and of the icons that show a node has a web
/// address or a note. Each fills a square, in a context whose y grows downward.
public enum Glyphs {
    /// Indexed by the names in `Marker.colors`.
    static let colors: [String: RGBAColor] = [
        "red": RGBAColor(red: 0.89, green: 0.24, blue: 0.22),
        "orange": RGBAColor(red: 0.95, green: 0.55, blue: 0.15),
        "yellow": RGBAColor(red: 0.97, green: 0.78, blue: 0.18),
        "dark-blue": RGBAColor(red: 0.12, green: 0.26, blue: 0.55),
        "purple": RGBAColor(red: 0.55, green: 0.32, blue: 0.77),
        "green": RGBAColor(red: 0.30, green: 0.68, blue: 0.31),
        "blue": RGBAColor(red: 0.17, green: 0.50, blue: 0.92),
        "gray": RGBAColor(red: 0.60, green: 0.60, blue: 0.60),
        "dark-green": RGBAColor(red: 0.11, green: 0.42, blue: 0.21),
        "dark-gray": RGBAColor(red: 0.33, green: 0.33, blue: 0.33),
    ]
    static let priorityColors = ["red", "orange", "yellow", "green", "blue", "dark-blue", "purple", "gray", "dark-gray"]
    static let taskColor = RGBAColor(red: 0.17, green: 0.55, blue: 0.80)

    public static func draw(_ marker: Marker, in rect: CGRect, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        switch marker.family {
        case .priority: priority(Int(marker.name) ?? 1, in: rect, context)
        case .task: task(marker.name, in: rect, context)
        case .flag: flag(colors[marker.name]!, in: rect, context)
        case .star: star(colors[marker.name]!, in: rect, context)
        }
    }

    private static func circle(in rect: CGRect, inset: CGFloat) -> CGRect {
        rect.insetBy(dx: rect.width * inset, dy: rect.height * inset)
    }

    private static func priority(_ number: Int, in rect: CGRect, _ context: CGContext) {
        let name = priorityColors[min(max(number, 1), 9) - 1]
        context.setFillColor(colors[name]!.cgColor)
        context.fillEllipse(in: circle(in: rect, inset: 0.04))
        let ink = name == "yellow" ? RGBAColor(red: 0.2, green: 0.2, blue: 0.2) : .white
        let font = NodeMeasurer.font(TextFont(size: rect.height * 0.62, weight: 700))
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(number)", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink.cgColor,
        ]))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.textMatrix = .identity
        context.translateBy(x: rect.midX - bounds.midX, y: rect.midY + bounds.midY)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
    }

    /// The share of the task done, from Marker.taskSteps; pause is drawn apart.
    private static let progress: [String: CGFloat] = [
        "start": 0, "oct": 1.0 / 8, "quarter": 2.0 / 8, "3oct": 3.0 / 8, "half": 4.0 / 8, "5oct": 5.0 / 8,
        "3quar": 6.0 / 8, "7oct": 7.0 / 8, "done": 1,
    ]

    private static func task(_ step: String, in rect: CGRect, _ context: CGContext) {
        let ring = circle(in: rect, inset: 0.1)
        let color = taskColor.cgColor
        let center = CGPoint(x: ring.midX, y: ring.midY)
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(rect.width * 0.09)
        if step == "done" {
            context.fillEllipse(in: ring)
            context.setStrokeColor(RGBAColor.white.cgColor)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addLines(between: [
                CGPoint(x: ring.minX + ring.width * 0.27, y: ring.midY + ring.height * 0.02),
                CGPoint(x: ring.minX + ring.width * 0.44, y: ring.minY + ring.height * 0.7),
                CGPoint(x: ring.minX + ring.width * 0.74, y: ring.minY + ring.height * 0.32),
            ])
            context.strokePath()
            return
        }
        context.strokeEllipse(in: ring)
        if step == "pause" {
            let bar = CGSize(width: ring.width * 0.14, height: ring.height * 0.44)
            for x in [ring.midX - ring.width * 0.13, ring.midX + ring.width * 0.13] {
                context.fill(CGRect(x: x - bar.width / 2, y: ring.midY - bar.height / 2, width: bar.width, height: bar.height))
            }
            return
        }
        let share = progress[step] ?? 0
        guard share > 0 else { return }
        context.move(to: center)
        context.addArc(center: center, radius: ring.width * 0.36, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * share, clockwise: false)
        context.closePath()
        context.fillPath()
    }

    private static func flag(_ color: RGBAColor, in rect: CGRect, _ context: CGContext) {
        let unit = rect.width
        let pole = CGRect(x: rect.minX + unit * 0.2, y: rect.minY + unit * 0.08, width: unit * 0.09, height: unit * 0.86)
        context.setFillColor(RGBAColor(red: 0.35, green: 0.35, blue: 0.35).cgColor)
        context.fill(pole)
        context.setFillColor(color.cgColor)
        context.addLines(between: [
            CGPoint(x: pole.maxX, y: rect.minY + unit * 0.1),
            CGPoint(x: rect.minX + unit * 0.9, y: rect.minY + unit * 0.1),
            CGPoint(x: rect.minX + unit * 0.72, y: rect.minY + unit * 0.32),
            CGPoint(x: rect.minX + unit * 0.9, y: rect.minY + unit * 0.54),
            CGPoint(x: pole.maxX, y: rect.minY + unit * 0.54),
        ])
        context.closePath()
        context.fillPath()
    }

    private static func star(_ color: RGBAColor, in rect: CGRect, _ context: CGContext) {
        let center = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let points = (0..<10).map { index in
            let radius = rect.width * (index.isMultiple(of: 2) ? 0.48 : 0.2)
            let angle = -CGFloat.pi / 2 + CGFloat(index) * .pi / 5
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        context.setFillColor(color.cgColor)
        context.addLines(between: points)
        context.closePath()
        context.fillPath()
    }

    /// A globe.
    static func drawWebAddress(in rect: CGRect, color: CGColor, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        let globe = circle(in: rect, inset: 0.12)
        context.setStrokeColor(color)
        context.setLineWidth(rect.width * 0.08)
        context.strokeEllipse(in: globe)
        context.strokeEllipse(in: globe.insetBy(dx: globe.width * 0.3, dy: 0))
        context.strokeLineSegments(between: [
            CGPoint(x: globe.minX, y: globe.midY), CGPoint(x: globe.maxX, y: globe.midY),
        ])
    }

    /// A page with lines on it.
    static func drawNote(in rect: CGRect, color: CGColor, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        let page = CGRect(x: rect.minX + rect.width * 0.18, y: rect.minY + rect.height * 0.1, width: rect.width * 0.64, height: rect.height * 0.8)
        context.setStrokeColor(color)
        context.setLineWidth(rect.width * 0.08)
        context.stroke(page)
        for share in [0.3, 0.5, 0.7] as [CGFloat] {
            let y = page.minY + page.height * share
            context.strokeLineSegments(between: [
                CGPoint(x: page.minX + page.width * 0.2, y: y), CGPoint(x: page.maxX - page.width * 0.2, y: y),
            ])
        }
    }
}

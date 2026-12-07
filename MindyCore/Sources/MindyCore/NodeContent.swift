import CoreGraphics
import Foundation
import ImageIO

/// What a node carries besides its title and style.
struct NodeContent: Equatable, Sendable {
    var titleRuns: [TitleRun] = []
    var image: NodeImage?
    var webAddress: String?
    var note: String?
    var markers: [Marker] = []

    /// Never changed once made, so copies of a node share it.
    final class Box: Equatable, Sendable {
        let value: NodeContent

        init(_ value: NodeContent) {
            self.value = value
        }

        static func == (lhs: Box, rhs: Box) -> Bool {
            lhs === rhs || lhs.value == rhs.value
        }
    }
}

extension Node {
    /// A map comes from whoever wrote it. A web page or a mail address opens on a
    /// click. Any other scheme can start an app or open a file, so the app asks first.
    public var webAddressOpensWithoutAsking: Bool {
        guard let scheme = webAddress.flatMap(URL.init(string:))?.scheme?.lowercased() else { return false }
        return ["http", "https", "mailto"].contains(scheme)
    }
}

/// A picture drawn above a node's title.
public struct NodeImage: Equatable, Sendable {
    /// The file's bytes, in whatever format it came in.
    public var data: Data
    /// The size it is drawn at, in points.
    public var size: CGSize

    public init(data: Data, size: CGSize) {
        self.data = data
        self.size = size
    }

    /// At its own size in pixels, made smaller to fit `maxSide` if it does not. A side
    /// stays at least 1, since a Mindy file refuses an image with no area.
    /// Nil when the data is not an image.
    public init?(data: Data, maxSide: CGFloat = .infinity) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double,
              width > 0, height > 0
        else { return nil }
        let scale = min(1, maxSide / max(width, height))
        self.init(data: data, size: CGSize(width: max(1, (width * scale).rounded()), height: max(1, (height * scale).rounded())))
    }
}

/// A small sign drawn before a node's title. Mindy draws four of XMind's marker
/// families and keeps XMind's ids for them.
public struct Marker: Hashable, Sendable {
    public enum Family: String, CaseIterable, Sendable {
        case priority, task, flag, star
    }

    public let id: String

    private init(known id: String) {
        self.id = id
    }

    public init?(id: String) {
        guard Self.all.contains(where: { $0.id == id }) else { return nil }
        self.id = id
    }

    public var family: Family {
        Family(rawValue: String(id.prefix { $0 != "-" }))!
    }

    /// What follows the family in the id: a number, a step of a task or a color.
    public var name: String {
        String(id.drop { $0 != "-" }.dropFirst())
    }

    static let colors = ["red", "orange", "yellow", "dark-blue", "purple", "green", "blue", "gray", "dark-green", "dark-gray"]
    static let taskSteps = ["start", "oct", "quarter", "3oct", "half", "5oct", "3quar", "7oct", "done", "pause"]

    /// In the order the marker picker shows them.
    public static let all: [Marker] =
        (1...9).map { Marker(known: "priority-\($0)") }
        + taskSteps.map { Marker(known: "task-\($0)") }
        + colors.map { Marker(known: "flag-\($0)") }
        + colors.map { Marker(known: "star-\($0)") }
}

/// The format a part of a title has instead of its node's. Nil is the node's.
public struct TextFormat: Hashable, Sendable {
    public var fontFamily: String?
    public var fontSize: Double?
    public var fontWeight: Int?
    public var italic: Bool?
    public var color: RGBAColor?
    public var underline: Bool?
    public var strikethrough: Bool?

    public init(
        fontFamily: String? = nil, fontSize: Double? = nil, fontWeight: Int? = nil, italic: Bool? = nil,
        color: RGBAColor? = nil, underline: Bool? = nil, strikethrough: Bool? = nil
    ) {
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.italic = italic
        self.color = color
        self.underline = underline
        self.strikethrough = strikethrough
    }
}

/// A part of a title in one format.
public struct TitleRun: Hashable, Sendable {
    public var text: String
    public var format: TextFormat

    public init(text: String, format: TextFormat = TextFormat()) {
        self.text = text
        self.format = format
    }

    /// Neighbours in the same format become one run, and empty runs go. A title
    /// in one format has no runs.
    static func normalized(_ runs: [TitleRun]) -> [TitleRun] {
        var merged: [TitleRun] = []
        for run in runs where !run.text.isEmpty {
            if merged.last?.format == run.format {
                merged[merged.count - 1].text += run.text
            } else {
                merged.append(run)
            }
        }
        return merged.count == 1 && merged[0].format == TextFormat() ? [] : merged
    }
}

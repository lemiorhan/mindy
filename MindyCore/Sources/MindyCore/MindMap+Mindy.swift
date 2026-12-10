import CryptoKit
import Foundation
import ZIPFoundation

public enum MindyReadError: Error, Equatable, Sendable {
    case notAZip
    case noMap
    case newerVersion(Int)
    case unreadableMap(String)
    case brokenMap(String)

    public var message: String {
        switch self {
        case .notAZip:
            "This file isn't a Mindy file: it isn't a zip archive."
        case .noMap:
            "This Mindy file has no map.json."
        case .newerVersion(let version):
            "This file was saved in version \(version) of the Mindy format, which this Mindy can't read. Update Mindy to open it."
        case .unreadableMap(let reason):
            "The map.json in this Mindy file can't be read: \(reason)"
        case .brokenMap(let reason):
            "The map in this Mindy file is broken: \(reason)"
        }
    }
}

extension MindMap {
    static let mindyVersion = 1
    static let mindyMapEntry = "map.json"

    public init(mindy data: Data) throws(MindyReadError) {
        let archive: Archive
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw .notAZip
        }
        guard let entry = archive[Self.mindyMapEntry] else { throw .noMap }
        var json = Data()
        let version: Int
        do {
            _ = try archive.extract(entry) { json.append($0) }
            version = try JSONDecoder().decode(MindyVersion.self, from: json).version
        } catch {
            throw .unreadableMap(Self.reason(error))
        }
        guard version <= Self.mindyVersion else { throw .newerVersion(version) }
        let file: MindyFile
        do {
            file = try JSONDecoder().decode(MindyFile.self, from: json)
        } catch {
            throw .unreadableMap(Self.reason(error))
        }
        if let problem = file.nodes.lazy.compactMap(\.shapeProblem).first {
            throw .unreadableMap(problem)
        }
        var images: [String: Data] = [:]
        for name in Set(file.nodes.compactMap(\.image?.file)) {
            guard let entry = archive[name] else {
                throw .brokenMap("the image \(name) isn't in the file.")
            }
            var data = Data()
            do {
                _ = try archive.extract(entry) { data.append($0) }
            } catch {
                throw .brokenMap("the image \(name) can't be read: \(Self.reason(error))")
            }
            images[name] = data
        }
        let nodes = file.nodes.map { $0.node(images: images) }
        let links = file.links.map(\.link)
        if let problem = Self.problem(nodes: nodes, links: links) {
            throw .brokenMap(problem)
        }
        var themes: [ThemeID: Theme] = [Theme.mindy.id: .mindy]
        if let written = file.themes {
            themes = [:]
            for theme in written.map(\.theme) {
                guard themes.updateValue(theme, forKey: theme.id) == nil else {
                    throw .brokenMap("two themes have the id \(theme.id.value).")
                }
            }
        }
        let defaultTheme = file.defaultTheme.map(ThemeID.init) ?? Theme.mindy.id
        guard themes[defaultTheme] != nil else {
            throw .brokenMap("the map's theme \(defaultTheme.value) isn't in the map.")
        }
        if let node = nodes.first(where: { $0.ownTheme.map { themes[$0] == nil } ?? false }) {
            throw .brokenMap("node \(node.id.value) uses theme \(node.ownTheme!.value), which isn't in the map.")
        }
        self.init(nodes: nodes, links: links)
        self.themes = themes
        self.defaultTheme = defaultTheme
        background = file.background?.color
        mainNodesUsePalette = file.mainNodesUsePalette
        dropUnusedThemes()
    }

    /// A zip holding map.json and each image once, named by its SHA-256. Nodes are
    /// written in id order, so the same map always writes the same map.json.
    public func mindyData() throws -> Data {
        let file = MindyFile(
            version: Self.mindyVersion,
            nodes: nodes.values.sorted { $0.id.value < $1.id.value }.map(MindyNode.init),
            links: links.map(MindyLink.init),
            themes: themes.values.sorted { $0.id.value < $1.id.value }.map(MindyTheme.init),
            defaultTheme: defaultTheme.value,
            background: background.map(MindyColor.init),
            mainNodesUsePalette: mainNodesUsePalette
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        let json = try encoder.encode(file)
        let archive = try Archive(accessMode: .create)
        try archive.addEntry(with: Self.mindyMapEntry, type: .file, uncompressedSize: Int64(json.count), compressionMethod: .deflate) { position, size in
            json.subdata(in: Int(position)..<Int(position) + size)
        }
        var written: Set<String> = []
        for image in nodes.values.compactMap(\.image) {
            let name = MindyImage.file(of: image.data)
            guard written.insert(name).inserted else { continue }
            try archive.addEntry(with: name, type: .file, uncompressedSize: Int64(image.data.count), compressionMethod: .none) { position, size in
                image.data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        return archive.data!
    }

    /// The first rule a read map breaks, if any: the derived rules are defined only on a
    /// map that keeps them.
    private static func problem(nodes: [Node], links: [Link]) -> String? {
        var nodeIDs: Set<NodeID> = []
        for node in nodes where !nodeIDs.insert(node.id).inserted {
            return "two nodes have the id \(node.id.value)."
        }
        var linkIDs: Set<LinkID> = []
        for link in links where !linkIDs.insert(link.id).inserted {
            return "two links have the id \(link.id.value)."
        }
        var sourceCounts: [NodeID: Int] = [:]
        var structuralTargets: [NodeID: [NodeID]] = [:]
        for link in links {
            guard nodeIDs.contains(link.source), nodeIDs.contains(link.target) else {
                return "link \(link.id.value) has an end that isn't in the map."
            }
            guard link.source != link.target else {
                return "link \(link.id.value) goes from a node to itself."
            }
            guard link.isStructural else { continue }
            guard link.text == nil else {
                return "structural link \(link.id.value) has text."
            }
            guard !structuralTargets[link.source, default: []].contains(link.target) else {
                return "two structural links go from node \(link.source.value) to node \(link.target.value)."
            }
            structuralTargets[link.source, default: []].append(link.target)
            sourceCounts[link.target, default: 0] += 1
        }
        for node in nodes {
            let sources = sourceCounts[node.id, default: 0]
            if node.isCenter && sources > 0 {
                return "center node \(node.id.value) receives a structural link."
            }
            if sources == 0 && node.position == nil {
                return "node \(node.id.value) receives no structural link but has no position."
            }
            if sources > 1 && node.position == nil {
                return "node \(node.id.value) receives several structural links but has no position."
            }
            if !node.isCenter && node.centerTitle != nil {
                return "node \(node.id.value) isn't a center but has a center title."
            }
            if sources > 0 && node.ownTheme != nil {
                return "node \(node.id.value) receives a structural link but has its own theme."
            }
        }
        var ready = nodes.map(\.id).filter { sourceCounts[$0] == nil }
        var unvisited = nodes.count
        while let id = ready.popLast() {
            unvisited -= 1
            for target in structuralTargets[id, default: []] {
                sourceCounts[target]! -= 1
                if sourceCounts[target] == 0 { ready.append(target) }
            }
        }
        return unvisited > 0 ? "the structural links form a cycle." : nil
    }
}

extension Theme {
    /// The theme as the .mindy format writes it, with its keys sorted: two themes with
    /// the same content give the same text.
    var canonicalJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try! encoder.encode(MindyTheme(self)), as: UTF8.self)
    }
}

private struct MindyVersion: Decodable {
    let version: Int
}

/// A file without themes is drawn in Mindy's own theme.
private struct MindyFile: Codable {
    let version: Int
    let nodes: [MindyNode]
    let links: [MindyLink]
    let themes: [MindyTheme]?
    let defaultTheme: String?
    let background: MindyColor?
    let mainNodesUsePalette: Bool?
}

/// Fields left at their default are not written: no `false`, no `null`.
private struct MindyNode: Codable {
    let id: Int
    let title: String
    let color: MindyColor?
    let style: MindyNodeStyle?
    let position: MindyPoint?
    let isCenter: Bool?
    let centerTitle: String?
    let ownTheme: String?
    let isFolded: Bool?
    let ownLayout: MindyLayout?
    /// Written only for an unbalanced map.
    let rightCount: Int?
    let titleRuns: [MindyTitleRun]?
    let image: MindyImage?
    let webAddress: String?
    let note: String?
    let markers: [String]?

    init(_ node: Node) {
        id = node.id.value
        title = node.title
        color = node.color.map(MindyColor.init)
        style = node.style == NodeStyle() ? nil : MindyNodeStyle(node.style)
        position = node.position.map(MindyPoint.init)
        isCenter = node.isCenter ? true : nil
        centerTitle = node.centerTitle
        ownTheme = node.ownTheme?.value
        isFolded = node.isFolded ? true : nil
        ownLayout = node.ownLayout.map(MindyLayout.init)
        if case .map(.unbalanced(let rightCount)) = node.ownLayout {
            self.rightCount = rightCount
        } else {
            rightCount = nil
        }
        titleRuns = node.titleRuns.isEmpty ? nil : node.titleRuns.map(MindyTitleRun.init)
        image = node.image.map(MindyImage.init)
        webAddress = node.webAddress
        note = node.note
        markers = node.markers.isEmpty ? nil : node.markers.map(\.id)
    }

    var shapeProblem: String? {
        if let rightCount {
            if ownLayout != .map {
                return "node \(id) has a rightCount but not the map layout."
            }
            if rightCount < 0 {
                return "node \(id) has a negative rightCount."
            }
        }
        if let titleRuns, titleRuns.map(\.text).joined() != title {
            return "the titleRuns of node \(id) don't spell its title."
        }
        if let image, !(image.width > 0 && image.height > 0) {
            return "the image of node \(id) has no area."
        }
        if let unknown = markers?.first(where: { Marker(id: $0) == nil }) {
            return "node \(id) has the marker \(unknown), which Mindy doesn't know."
        }
        return nil
    }

    func node(images: [String: Data]) -> Node {
        var node = Node(id: NodeID(value: id), position: position.map { CGPoint(x: $0.x, y: $0.y) })
        node.title = title
        node.color = color?.color
        node.style = style?.style ?? NodeStyle()
        node.isCenter = isCenter ?? false
        node.centerTitle = centerTitle
        node.ownTheme = ownTheme.map(ThemeID.init)
        node.isFolded = isFolded ?? false
        node.ownLayout = ownLayout.map { $0.layout(rightCount: rightCount) }
        node.titleRuns = titleRuns.map { TitleRun.normalized($0.map(\.run)) } ?? []
        node.image = image.map { NodeImage(data: images[$0.file]!, size: CGSize(width: $0.width, height: $0.height)) }
        node.webAddress = webAddress
        node.note = note
        node.markers = markers?.compactMap(Marker.init(id:)) ?? []
        return node
    }
}

private struct MindyTitleRun: Codable {
    let text: String
    let format: MindyTextFormat?

    init(_ run: TitleRun) {
        text = run.text
        format = run.format == TextFormat() ? nil : MindyTextFormat(run.format)
    }

    var run: TitleRun {
        TitleRun(text: text, format: format?.format ?? TextFormat())
    }
}

private struct MindyTextFormat: Codable {
    let fontFamily: String?
    let fontSize: Double?
    let fontWeight: Int?
    let italic: Bool?
    let color: MindyColor?
    let underline: Bool?
    let strikethrough: Bool?

    init(_ format: TextFormat) {
        fontFamily = format.fontFamily
        fontSize = format.fontSize
        fontWeight = format.fontWeight
        italic = format.italic
        color = format.color.map(MindyColor.init)
        underline = format.underline
        strikethrough = format.strikethrough
    }

    var format: TextFormat {
        TextFormat(
            fontFamily: fontFamily, fontSize: fontSize, fontWeight: fontWeight, italic: italic, color: color?.color,
            underline: underline, strikethrough: strikethrough
        )
    }
}

/// `file` is the zip entry holding the image's bytes.
private struct MindyImage: Codable {
    let file: String
    let width: Double
    let height: Double

    init(_ image: NodeImage) {
        file = Self.file(of: image.data)
        width = image.size.width
        height = image.size.height
    }

    static func file(of data: Data) -> String {
        "images/" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

private struct MindyLink: Codable {
    let id: Int
    let source: Int
    let target: Int
    let isStructural: Bool
    let style: MindyLinkStyle?
    let sourceControlPoint: MindyControlPoint?
    let targetControlPoint: MindyControlPoint?
    let text: String?

    init(_ link: Link) {
        id = link.id.value
        source = link.source.value
        target = link.target.value
        isStructural = link.isStructural
        style = link.style == LinkStyle() ? nil : MindyLinkStyle(link.style)
        sourceControlPoint = link.sourceControlPoint.map(MindyControlPoint.init)
        targetControlPoint = link.targetControlPoint.map(MindyControlPoint.init)
        text = link.text
    }

    var link: Link {
        var link = Link(id: LinkID(value: id), source: NodeID(value: source), target: NodeID(value: target), isStructural: isStructural)
        link.style = style?.style ?? LinkStyle()
        link.sourceControlPoint = sourceControlPoint?.point
        link.targetControlPoint = targetControlPoint?.point
        link.text = text
        return link
    }
}

private struct MindyNodeStyle: Codable {
    let fill: MindyColor?
    let text: MindyColor?
    let border: MindyColor?
    let borderWidth: Double?
    let shape: NodeShape?
    let fontFamily: String?
    let fontSize: Double?
    let fontWeight: Int?
    let italic: Bool?
    let alignment: TextAlignment?
    let linkShape: LinkShape?
    let linkWidth: Double?

    init(_ style: NodeStyle) {
        fill = style.fill.map(MindyColor.init)
        text = style.text.map(MindyColor.init)
        border = style.border.map(MindyColor.init)
        borderWidth = style.borderWidth
        shape = style.shape
        fontFamily = style.fontFamily
        fontSize = style.fontSize
        fontWeight = style.fontWeight
        italic = style.italic
        alignment = style.alignment
        linkShape = style.linkShape
        linkWidth = style.linkWidth
    }

    var style: NodeStyle {
        NodeStyle(
            fill: fill?.color, text: text?.color, border: border?.color, borderWidth: borderWidth, shape: shape,
            fontFamily: fontFamily, fontSize: fontSize, fontWeight: fontWeight, italic: italic, alignment: alignment,
            linkShape: linkShape, linkWidth: linkWidth
        )
    }
}

private struct MindyLinkStyle: Codable {
    let color: MindyColor?
    let width: Double?
    let pattern: LinePattern?
    let sourceArrow: ArrowShape?
    let targetArrow: ArrowShape?

    init(_ style: LinkStyle) {
        color = style.color.map(MindyColor.init)
        width = style.width
        pattern = style.pattern
        sourceArrow = style.sourceArrow
        targetArrow = style.targetArrow
    }

    var style: LinkStyle {
        LinkStyle(color: color?.color, width: width, pattern: pattern, sourceArrow: sourceArrow, targetArrow: targetArrow)
    }
}

private struct MindyTheme: Codable {
    let id: String
    let name: String
    let background: MindyColor
    let palette: MindyPalette?
    let center: MindyLevelStyle
    let main: MindyLevelStyle
    let sub: MindyLevelStyle
    let free: MindyLevelStyle
    let relationship: MindyRelationshipStyle
    let taperedMainLinks: Bool

    init(_ theme: Theme) {
        id = theme.id.value
        name = theme.name
        background = MindyColor(theme.background)
        palette = theme.palette.map(MindyPalette.init)
        center = MindyLevelStyle(theme.center)
        main = MindyLevelStyle(theme.main)
        sub = MindyLevelStyle(theme.sub)
        free = MindyLevelStyle(theme.free)
        relationship = MindyRelationshipStyle(theme.relationship)
        taperedMainLinks = theme.taperedMainLinks
    }

    var theme: Theme {
        Theme(
            id: ThemeID(id), name: name, background: background.color, palette: palette?.palette, center: center.style,
            main: main.style, sub: sub.style, free: free.style, relationship: relationship.style, taperedMainLinks: taperedMainLinks
        )
    }
}

private struct MindyPalette: Codable {
    let id: String
    let name: String
    let colors: [MindyColor]

    init(_ palette: Palette) {
        id = palette.id.value
        name = palette.name
        colors = palette.colors.map(MindyColor.init)
    }

    var palette: Palette {
        Palette(id: PaletteID(id), name: name, colors: colors.map(\.color))
    }
}

private struct MindyLevelStyle: Codable {
    let color: MindyColor
    let colorFlows: Bool
    let fill: MindyPaint
    let text: MindyText
    let border: MindyPaint
    let borderWidth: Double
    let shape: NodeShape
    let font: TextFont
    let alignment: TextAlignment
    let padding: MindySize
    let linkShape: LinkShape
    let linkWidth: Double
    let gapToTargets: Double
    let gapBetweenTargets: Double

    init(_ style: LevelStyle) {
        color = MindyColor(style.color)
        colorFlows = style.colorFlows
        fill = MindyPaint(style.fill)
        text = MindyText(style.text)
        border = MindyPaint(style.border)
        borderWidth = style.borderWidth
        shape = style.shape
        font = style.font
        alignment = style.alignment
        padding = MindySize(width: style.padding.width, height: style.padding.height)
        linkShape = style.linkShape
        linkWidth = style.linkWidth
        gapToTargets = style.gapToTargets
        gapBetweenTargets = style.gapBetweenTargets
    }

    var style: LevelStyle {
        LevelStyle(
            color: color.color, colorFlows: colorFlows, fill: fill.paint, text: text.text, border: border.paint,
            borderWidth: borderWidth, shape: shape, font: font, alignment: alignment,
            padding: CGSize(width: padding.width, height: padding.height), linkShape: linkShape, linkWidth: linkWidth,
            gapToTargets: gapToTargets, gapBetweenTargets: gapBetweenTargets
        )
    }
}

private struct MindySize: Codable {
    let width: Double
    let height: Double
}

/// `{"kind": "none"}`, `{"kind": "nodeColor"}`, `{"kind": "nodeColorTint"}` or
/// `{"kind": "color", "color": …}`.
private struct MindyPaint: Codable {
    enum Kind: String, Codable {
        case none, color, nodeColor, nodeColorTint
    }

    let kind: Kind
    let color: MindyColor?

    init(_ paint: ThemePaint) {
        switch paint {
        case .none: (kind, color) = (.none, nil)
        case .color(let value): (kind, color) = (.color, MindyColor(value))
        case .nodeColor: (kind, color) = (.nodeColor, nil)
        case .nodeColorTint: (kind, color) = (.nodeColorTint, nil)
        }
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        kind = try fields.decode(Kind.self, forKey: .kind)
        color = kind == .color ? try fields.decode(MindyColor.self, forKey: .color) : nil
    }

    var paint: ThemePaint {
        switch kind {
        case .none: .none
        case .color: .color(color!.color)
        case .nodeColor: .nodeColor
        case .nodeColorTint: .nodeColorTint
        }
    }
}

/// `{"kind": "contrasting"}`, `{"kind": "contrastingWithNodeColor"}` or
/// `{"kind": "color", "color": …}`.
private struct MindyText: Codable {
    enum Kind: String, Codable {
        case color, contrasting, contrastingWithNodeColor
    }

    let kind: Kind
    let color: MindyColor?

    init(_ text: ThemeText) {
        switch text {
        case .color(let value): (kind, color) = (.color, MindyColor(value))
        case .contrasting: (kind, color) = (.contrasting, nil)
        case .contrastingWithNodeColor: (kind, color) = (.contrastingWithNodeColor, nil)
        }
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        kind = try fields.decode(Kind.self, forKey: .kind)
        color = kind == .color ? try fields.decode(MindyColor.self, forKey: .color) : nil
    }

    var text: ThemeText {
        switch kind {
        case .color: .color(color!.color)
        case .contrasting: .contrasting
        case .contrastingWithNodeColor: .contrastingWithNodeColor
        }
    }
}

private struct MindyRelationshipStyle: Codable {
    let color: MindyColor
    let width: Double
    let pattern: LinePattern
    let sourceArrow: ArrowShape
    let targetArrow: ArrowShape

    init(_ style: RelationshipStyle) {
        color = MindyColor(style.color)
        width = style.width
        pattern = style.pattern
        sourceArrow = style.sourceArrow
        targetArrow = style.targetArrow
    }

    var style: RelationshipStyle {
        RelationshipStyle(color: color.color, width: width, pattern: pattern, sourceArrow: sourceArrow, targetArrow: targetArrow)
    }
}

private struct MindyColor: Codable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init(_ color: RGBAColor) {
        red = color.red
        green = color.green
        blue = color.blue
        alpha = color.alpha
    }

    var color: RGBAColor {
        RGBAColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}

private struct MindyPoint: Codable {
    let x: Double
    let y: Double

    init(_ point: CGPoint) {
        x = point.x
        y = point.y
    }
}

private enum MindyLayout: String, Codable {
    case map, logicRight, logicLeft, orgChart

    init(_ layout: Layout) {
        switch layout {
        case .map: self = .map
        case .logicRight: self = .logicRight
        case .logicLeft: self = .logicLeft
        case .orgChart: self = .orgChart
        }
    }

    func layout(rightCount: Int?) -> Layout {
        switch self {
        case .map: .map(rightCount.map { .unbalanced(rightCount: $0) } ?? .balanced)
        case .logicRight: .logicRight
        case .logicLeft: .logicLeft
        case .orgChart: .orgChart
        }
    }
}

/// `{x, y}` for an offset, `{amount, angle}` for a polar control point.
private struct MindyControlPoint: Codable {
    let point: ControlPoint

    private enum CodingKeys: CodingKey {
        case x, y, amount, angle
    }

    init(_ point: ControlPoint) {
        self.point = point
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        if fields.contains(.x) || fields.contains(.y) {
            point = .offset(CGPoint(x: try fields.decode(Double.self, forKey: .x), y: try fields.decode(Double.self, forKey: .y)))
        } else {
            point = .polar(amount: try fields.decode(Double.self, forKey: .amount), angle: try fields.decode(Double.self, forKey: .angle))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        switch point {
        case .offset(let offset):
            try fields.encode(offset.x, forKey: .x)
            try fields.encode(offset.y, forKey: .y)
        case .polar(let amount, let angle):
            try fields.encode(amount, forKey: .amount)
            try fields.encode(angle, forKey: .angle)
        }
    }
}

public struct StyleLibraryReadError: Error, Equatable, Sendable {
    public let message: String
}

extension StyleLibrary {
    static let jsonVersion = 1

    /// Themes and palettes are written as the .mindy format writes them. A library
    /// without Mindy's own theme gets it back first.
    public init(json data: Data) throws(StyleLibraryReadError) {
        let file: LibraryFile
        do {
            file = try JSONDecoder().decode(LibraryFile.self, from: data)
        } catch {
            throw StyleLibraryReadError(message: "The style library can't be read: \(MindMap.reason(error))")
        }
        guard file.version <= Self.jsonVersion else {
            throw StyleLibraryReadError(message: "The style library was saved by a newer Mindy.")
        }
        let themes = file.themes.map(\.theme)
        let palettes = file.palettes.map(\.palette)
        if let id = Self.firstRepeated(themes.map(\.id.value)) {
            throw StyleLibraryReadError(message: "The style library has two themes with the id \(id).")
        }
        if let id = Self.firstRepeated(palettes.map(\.id.value)) {
            throw StyleLibraryReadError(message: "The style library has two palettes with the id \(id).")
        }
        self.init(themes: themes.contains { $0.id == Theme.mindy.id } ? themes : [.mindy] + themes, palettes: palettes)
    }

    public func json() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try! encoder.encode(LibraryFile(
            version: Self.jsonVersion, themes: themes.map(MindyTheme.init), palettes: palettes.map(MindyPalette.init)
        ))
    }

    private static func firstRepeated(_ ids: [String]) -> String? {
        var seen: Set<String> = []
        return ids.first { !seen.insert($0).inserted }
    }
}

private struct LibraryFile: Codable {
    let version: Int
    let themes: [MindyTheme]
    let palettes: [MindyPalette]
}

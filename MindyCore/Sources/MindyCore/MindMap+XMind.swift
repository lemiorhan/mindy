import CryptoKit
import Foundation
import ImageIO
import ZIPFoundation

public enum XMindReadError: Error, Equatable, Sendable {
    case notAZip
    case noContent
    case unreadableContent(String)

    public var message: String {
        switch self {
        case .notAZip:
            "This file isn't an XMind file: it isn't a zip archive."
        case .noContent:
            "This XMind file has neither a content.json nor a content.xml."
        case .unreadableContent(let reason):
            "The content of this XMind file can't be read: \(reason)"
        }
    }
}

/// A map read from an XMind file, and what of the file the map leaves out.
public struct XMindImport: Sendable {
    public let map: MindMap
    /// What the file has that Mindy does not read, by an English name, with how many
    /// places in the file have it. Whatever XMind wrote that the reader does not know
    /// is in it, so a new XMind feature shows up here instead of going missing quietly.
    public let skipped: [String: Int]

    public init(data: Data) throws(XMindReadError) {
        var skipped: [String: Int] = [:]
        map = try MindMap(xmind: data, skipped: &skipped)
        self.skipped = skipped
    }
}

/// What reading one sheet keeps track of, and the import report it adds to. The report
/// works by exclusion: every key is reported except those the reader reads and those
/// known to change nothing XMind draws.
private struct SheetReading {
    let archive: Archive
    let placesMainNodes: Bool
    var skipped: [String: Int]
    var nodeIDs: [String: NodeID] = [:]
    var freeNodes: [NodeID] = []

    static let topicKeysRead: Set = [
        "id", "title", "attributedTitle", "structureClass", "children", "extensions", "style", "position", "branch",
        "image", "href", "notes", "markers",
    ]
    static let topicKeysWithoutEffect: Set = ["class", "titleUnedited", "depth"]
    static let sheetKeysRead: Set = [
        "title", "rootTopic", "relationships", "theme", "style", "topicPositioning", "extensions", "legend", "zones",
        "compactLayoutModeLevel",
    ]
    /// Ids, versions, settings for editing and the order of layers.
    static let sheetKeysWithoutEffect: Set = [
        "id", "class", "revisionId", "coreVersion", "settings", "topicOverlapping", "floatingTopicFlexible",
        "arrangeableLayerOrder",
    ]
    /// The structure each level starts with, and empty per-level styles. Whether XMind
    /// draws the structures differently from Mindy's layout is not verified (`docs/plan.md`, T11).
    static let sheetExtensionsWithoutEffect: Set = ["org.xmind.ui.skeleton.structure.style", "org.xmind.ui.extended-style"]
    static let relationshipKeysRead: Set = ["end1Id", "end2Id", "controlPoints", "style"]
    static let relationshipKeysWithoutEffect: Set = ["id", "titleUnedited"]
    static let names = [
        "labels": "Labels", "numbering": "Numbering", "org.xmind.ui.numbering": "Numbering", "boundaries": "Boundaries",
        "summaries": "Summaries", "customWidth": "Custom widths", "width": "Custom widths", "comments": "Comments",
        "notesDisplay": "Notes shown in the node",
    ]

    private mutating func report(_ names: Set<String>) {
        for name in names {
            skipped[name, default: 0] += 1
        }
    }

    mutating func count(_ sheet: XMindSheet) {
        var names = Set(sheet.keys.filter { !Self.sheetKeysRead.contains($0) && !Self.sheetKeysWithoutEffect.contains($0) }
            .map { "Sheet field \($0)" })
        for provider in sheet.extensions?.providers ?? [] where !Self.sheetExtensionsWithoutEffect.contains(provider) {
            names.insert("Sheet extension \(provider)")
        }
        report(names.union(sheet.drawnSettings))
    }

    mutating func count(_ relationship: XMindRelationship) {
        var names = Set(relationship.keys
            .filter { !Self.relationshipKeysRead.contains($0) && !Self.relationshipKeysWithoutEffect.contains($0) }
            .filter { $0 != "title" && $0 != "attributedTitle" }
            .map { Self.names[$0] ?? "Relationship field \($0)" })
        if relationship.hasTitleFormatting {
            names.insert("Relationship text formatting")
        }
        report(names)
    }

    /// An end can be a summary or a callout, which the reader makes no node of.
    mutating func skipRelationshipToAMissingNode() {
        report(["Relationships to nodes that aren't imported"])
    }

    /// Mindy has no link from a node to itself.
    mutating func skipRelationshipToItself() {
        report(["Relationships from a node to itself"])
    }

    /// XMind itself does not draw a position this reader leaves out, nor runs that do
    /// not spell their title, so neither is reported.
    mutating func count(_ topic: XMindTopic) {
        var names = Set(topic.keys.filter { !Self.topicKeysRead.contains($0) && !Self.topicKeysWithoutEffect.contains($0) }
            .map { Self.names[$0] ?? "Node field \($0)" })
        for provider in topic.extensions?.providers ?? [] where provider != XMindExtensions.unbalanced {
            names.insert(Self.names[provider] ?? "Extension \(provider)")
        }
        for marker in topic.markers ?? [] where Marker(id: marker.markerId) == nil {
            names.insert("Marker \(marker.markerId)")
        }
        if topic.notes?.isFormatted == true {
            names.insert("Note formatting")
        }
        report(names)
        for (kind, count) in topic.children?.kinds ?? [:] where kind != "attached" && kind != "detached" {
            skipped["Nodes of kind \(kind)", default: 0] += count
        }
    }

    /// The image's file from the zip, at the size XMind gives it, or at its own size
    /// in pixels when XMind gives none.
    mutating func image(_ image: XMindTopic.Image) -> NodeImage? {
        guard image.src.hasPrefix("xap:") else {
            report(["Images from the web"])
            return nil
        }
        var data = Data()
        guard let entry = archive[String(image.src.dropFirst(4))],
              (try? archive.extract(entry) { data.append($0) }) != nil
        else {
            report(["Images missing from the file"])
            return nil
        }
        if let width = image.width, let height = image.height, width > 0, height > 0 {
            return NodeImage(data: data, size: CGSize(width: width, height: height))
        }
        guard let image = NodeImage(data: data) else {
            report(["Images that can't be read"])
            return nil
        }
        return image
    }
}

extension MindMap {
    static let sheetGap: CGFloat = 120

    public init(xmind data: Data) throws(XMindReadError) {
        self = try XMindImport(data: data).map
    }

    /// Each sheet becomes a center node, and the sheets share one map. The sheets
    /// are arranged in XMind's order, row by row, in a grid that is about as many
    /// columns wide as it is rows tall. A file with only a content.xml is XMind 8's.
    init(xmind data: Data, skipped: inout [String: Int]) throws(XMindReadError) {
        let archive: Archive
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw .notAZip
        }
        func read(_ path: String) throws(XMindReadError) -> Data? {
            guard let entry = archive[path] else { return nil }
            do {
                var data = Data()
                _ = try archive.extract(entry) { data.append($0) }
                return data
            } catch {
                throw .unreadableContent(error.localizedDescription)
            }
        }
        let json: Data
        if let content = try read("content.json") {
            json = content
        } else if let content = try read("content.xml") {
            json = try XMind8.contentJSON(content: content, styles: try read("styles.xml"))
        } else {
            throw .noContent
        }
        let sheets: [XMindSheet]
        do {
            sheets = try JSONDecoder().decode([XMindSheet].self, from: json)
        } catch {
            throw .unreadableContent(Self.reason(error))
        }
        self.init()
        var sheetNodes: [[NodeID]] = []
        for sheet in sheets {
            var reading = SheetReading(archive: archive, placesMainNodes: sheet.topicPositioning == "free", skipped: skipped)
            sheetNodes.append(add(sheet, &reading))
            skipped = reading.skipped
        }
        arrange(sheetNodes)
    }

    /// Returns the sheet's nodes. The center sits at the origin, and each free node
    /// at its XMind position, which is taken to be relative to the center. The sheet's
    /// theme goes to its center and free nodes (docs/kararlar.md, "XMind'dan içe
    /// aktarma"), and the first sheet's theme is also the map's, for nodes added later.
    private mutating func add(_ sheet: XMindSheet, _ reading: inout SheetReading) -> [NodeID] {
        let theme = Theme(xmind: sheet.theme, sheetStyle: sheet.style?.properties ?? XMindProperties())
        if nodes.isEmpty {
            themes = [theme.id: theme]
            defaultTheme = theme.id
        }
        themes[theme.id] = theme
        reading.count(sheet)
        let center = add(sheet.rootTopic, &reading, isSheetRoot: true)
        nodes[center]!.isCenter = true
        nodes[center]!.centerTitle = sheet.title
        nodes[center]!.position = .zero
        for id in [center] + reading.freeNodes {
            nodes[id]!.ownTheme = theme.id
        }
        let nodeIDs = reading.nodeIDs
        for relationship in sheet.relationships ?? [] {
            reading.count(relationship)
            guard let source = nodeIDs[relationship.end1Id], let target = nodeIDs[relationship.end2Id] else {
                reading.skipRelationshipToAMissingNode()
                continue
            }
            guard source != target else {
                reading.skipRelationshipToItself()
                continue
            }
            var link = Link(id: makeLinkID(), source: source, target: target, isStructural: false)
            link.sourceControlPoint = relationship.controlPoints?["0"]?.point
            link.targetControlPoint = relationship.controlPoints?["1"]?.point
            link.style = relationship.style?.properties.linkStyle ?? LinkStyle()
            link.text = relationship.title
            links.append(link)
        }
        return Array(nodeIDs.values)
    }

    /// Every sheet starts at the same place, so each is laid out on its own: laid out
    /// together, their trees would move apart before the grid does it.
    private mutating func arrange(_ sheets: [[NodeID]]) {
        guard !sheets.isEmpty else { return }
        var measurer = NodeMeasurer()
        let sizes = measurer.sizes(of: self)
        let centerTitleSizes = measurer.centerTitleSizes(of: self)
        let boxes = sheets.map { ids in
            let members = Set(ids)
            var sheet = self
            sheet.nodes = nodes.filter { members.contains($0.key) }
            sheet.links = links.filter { members.contains($0.source) }
            let arrangement = sheet.arrangement(sizes: sizes, centerTitleSizes: centerTitleSizes.filter { members.contains($0.key) })
            var box = arrangement.places.reduce(CGRect.null) { $0.union(Canvas.box(at: $1.value, size: sizes[$1.key]!)) }
            box = arrangement.centerTitles.values.reduce(box) { $0.union($1) }
            return arrangement.foldBadges.values.reduce(box) { $0.union($1.frame) }
        }
        let columns = Int(Double(sheets.count).squareRoot().rounded(.up))
        var columnWidths = Array(repeating: CGFloat(0), count: columns)
        var rowHeights = Array(repeating: CGFloat(0), count: (sheets.count + columns - 1) / columns)
        for (index, box) in boxes.enumerated() {
            columnWidths[index % columns] = max(columnWidths[index % columns], box.width)
            rowHeights[index / columns] = max(rowHeights[index / columns], box.height)
        }
        for (index, ids) in sheets.enumerated() {
            let left = columnWidths.prefix(index % columns).reduce(0) { $0 + $1 + Self.sheetGap }
            let top = rowHeights.prefix(index / columns).reduce(0) { $0 + $1 + Self.sheetGap }
            for id in ids {
                guard let position = nodes[id]!.position else { continue }
                nodes[id]!.position = CGPoint(x: position.x + left - boxes[index].minX, y: position.y + top - boxes[index].minY)
            }
        }
    }

    /// XMind keeps a main node where it was dragged only on a sheet whose positioning
    /// is free, as an offset from the center (`docs/plan.md`, T11). Every other
    /// position of a topic that has a parent, XMind does not use either.
    private mutating func add(_ topic: XMindTopic, _ reading: inout SheetReading, isSheetRoot: Bool) -> NodeID {
        let id = makeNode()
        reading.nodeIDs[topic.id] = id
        reading.count(topic)
        nodes[id]!.title = topic.title ?? ""
        nodes[id]!.titleRuns = topic.titleRuns
        if let properties = topic.style?.properties {
            nodes[id]!.color = properties.color("line-color")
            nodes[id]!.style = properties.nodeStyle
        }
        nodes[id]!.ownLayout = topic.structureClass.flatMap { Layout(xmindStructureClass: $0, rightNumber: topic.extensions?.rightNumber) }
        nodes[id]!.isFolded = topic.branch == "folded"
        nodes[id]!.image = topic.image.flatMap { reading.image($0) }
        nodes[id]!.webAddress = topic.href
        nodes[id]!.note = topic.notes?.plain?.content
        nodes[id]!.markers = (topic.markers ?? []).compactMap { Marker(id: $0.markerId) }
        for child in topic.children?.attached ?? [] {
            let target = add(child, &reading, isSheetRoot: false)
            links.append(Link(id: makeLinkID(), source: id, target: target, isStructural: true))
            if isSheetRoot && reading.placesMainNodes, let position = child.position {
                nodes[target]!.position = CGPoint(x: position.x, y: position.y)
            }
        }
        for child in topic.children?.detached ?? [] {
            let free = add(child.topic, &reading, isSheetRoot: false)
            nodes[free]!.position = CGPoint(x: child.position.x, y: child.position.y)
            reading.freeNodes.append(free)
        }
        return id
    }

    static func reason(_ error: any Error) -> String {
        switch error as? DecodingError {
        case .keyNotFound(let key, _):
            "the field \"\(key.stringValue)\" is missing."
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            context.debugDescription
        default:
            error.localizedDescription
        }
    }
}

extension Layout {
    /// The map is balanced or unbalanced, as in XMind 26.05; its other variants come in
    /// balanced (docs/kararlar.md, "Yerleşim"). The tree and table layouts come in as
    /// logic right. The class names are XMind's own, from Xmind.app's renderer/1857.js.
    init?(xmindStructureClass: String, rightNumber: Int?) {
        switch xmindStructureClass {
        case "org.xmind.ui.map", "org.xmind.ui.map.clockwise", "org.xmind.ui.map.anticlockwise",
             "org.xmind.ui.map.floating", "org.xmind.ui.map.floating.clockwise":
            self = .map(.balanced)
        case "org.xmind.ui.map.unbalanced", "org.xmind.ui.map.unbalanced.symmetric":
            if let rightNumber, rightNumber >= 0 {
                self = .map(.unbalanced(rightCount: rightNumber))
            } else {
                self = .map(.balanced)
            }
        case "org.xmind.ui.logic.right",
             "org.xmind.ui.tree.right", "org.xmind.ui.tree.right.btt",
             "org.xmind.ui.tree.branch-aligned.right", "org.xmind.ui.tree.branch-aligned.right.btt",
             "org.xmind.ui.spreadsheet", "org.xmind.ui.spreadsheet.column",
             "org.xmind.ui.treetable", "org.xmind.ui.treetable.toptitle":
            self = .logicRight
        case "org.xmind.ui.logic.left":
            self = .logicLeft
        case "org.xmind.ui.org-chart.down":
            self = .orgChart
        default:
            return nil
        }
    }
}

private struct XMindSheet: Decodable {
    let title: String?
    let rootTopic: XMindTopic
    let relationships: [XMindRelationship]?
    let theme: XMindTheme?
    let style: XMindStyle?
    /// Only "free" lets main nodes keep the place they were dragged to.
    let topicPositioning: String?
    let extensions: XMindExtensions?
    /// What XMind draws only for some values: a legend that is visible, zones when there
    /// are any, and the compact layout, which "Second" turns on.
    let drawnSettings: Set<String>
    let keys: [String]

    private struct Legend: Decodable {
        let visibility: String?
    }

    private enum CodingKeys: CodingKey {
        case title, rootTopic, relationships, theme, style, topicPositioning, extensions, legend, zones, compactLayoutModeLevel
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        title = try fields.decodeIfPresent(String.self, forKey: .title)
        rootTopic = try fields.decode(XMindTopic.self, forKey: .rootTopic)
        relationships = try fields.decodeIfPresent([XMindRelationship].self, forKey: .relationships)
        theme = try fields.decodeIfPresent(XMindTheme.self, forKey: .theme)
        style = try fields.decodeIfPresent(XMindStyle.self, forKey: .style)
        topicPositioning = try? fields.decodeIfPresent(String.self, forKey: .topicPositioning)
        extensions = try fields.decodeIfPresent(XMindExtensions.self, forKey: .extensions)
        var drawn: Set<String> = []
        if (try? fields.decodeIfPresent(Legend.self, forKey: .legend))??.visibility == "visible" {
            drawn.insert("Marker legend")
        }
        if !((try? fields.decodeIfPresent([Lenient<Ignored>].self, forKey: .zones)) ?? nil ?? []).isEmpty {
            drawn.insert("Zones")
        }
        if (try? fields.decodeIfPresent(String.self, forKey: .compactLayoutModeLevel)) == "Second" {
            drawn.insert("Compact layout")
        }
        drawnSettings = drawn
        keys = try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue)
    }
}

/// A sheet's theme: a style for each class of topic, for relationships and for the map.
/// Levels 3 to 9 are not read (docs/kararlar.md, "XMind'dan içe aktarma"). A part that
/// is not what XMind writes counts as missing, so a theme never stops a file from opening.
struct XMindTheme: Decodable {
    var centralTopic: XMindProperties?
    var mainTopic: XMindProperties?
    var subTopic: XMindProperties?
    var floatingTopic: XMindProperties?
    var relationship: XMindProperties?
    var map: XMindProperties?
    /// Set when the theme came from XMind's color themes; XMind then fills in more of
    /// what the theme leaves unset.
    var colorThemeID: String?

    private enum CodingKeys: String, CodingKey {
        case centralTopic, mainTopic, subTopic, floatingTopic, relationship, map
        case colorThemeID = "colorThemeId"
    }

    init() {}

    init(from decoder: any Decoder) throws {
        guard let fields = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        func style(_ key: CodingKeys) -> XMindProperties? {
            (try? fields.decodeIfPresent(XMindStyle.self, forKey: key))?.properties
        }
        centralTopic = style(.centralTopic)
        mainTopic = style(.mainTopic)
        subTopic = style(.subTopic)
        floatingTopic = style(.floatingTopic)
        relationship = style(.relationship)
        map = style(.map)
        colorThemeID = try? fields.decodeIfPresent(String.self, forKey: .colorThemeID)
    }
}

struct XMindStyle: Decodable {
    var properties = XMindProperties()

    private enum CodingKeys: CodingKey {
        case properties
    }

    init(from decoder: any Decoder) throws {
        guard let fields = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        properties = (try? fields.decodeIfPresent(XMindProperties.self, forKey: .properties)) ?? XMindProperties()
    }
}

/// Style properties by XMind's names. A value that is not a string is skipped, and an
/// empty one counts as unset, as in XMind.
struct XMindProperties: Decodable {
    private var values: [String: String] = [:]

    init(_ values: [String: String] = [:]) {
        self.values = values
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }

        init(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            nil
        }
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        for key in fields.allKeys {
            if let value = try? fields.decode(String.self, forKey: key), !value.isEmpty {
                values[key.stringValue] = value
            }
        }
    }

    subscript(name: String) -> String? {
        values[name]
    }

    /// These properties, with any that `other` sets taking their place.
    func overridden(by other: XMindProperties) -> XMindProperties {
        XMindProperties(values.merging(other.values) { _, new in new })
    }

    func color(_ name: String) -> RGBAColor? {
        self[name].flatMap(RGBAColor.init(hex:))
    }

    /// `"2pt"`, `"2px"` or `"2"`.
    func number(_ name: String) -> Double? {
        guard var text = self[name] else { return nil }
        if text.hasSuffix("pt") || text.hasSuffix("px") {
            text.removeLast(2)
        }
        return Double(text)
    }

    /// A run of an `attributedTitle`.
    var textFormat: TextFormat {
        let decoration = self["fo:text-decoration"] ?? ""
        return TextFormat(
            fontFamily: fontFamily, fontSize: number("fo:font-size"), fontWeight: fontWeight, italic: italic,
            color: color("fo:color"), underline: decoration.contains("underline") ? true : nil,
            strikethrough: decoration.contains("line-through") ? true : nil
        )
    }

    /// The first family of a CSS list, without its quotes.
    var fontFamily: String? {
        let first = self["fo:font-family"]?.split(separator: ",").first?.trimmingCharacters(in: .whitespaces)
        return first?.trimmingCharacters(in: CharacterSet(charactersIn: "'\"")).nilIfEmpty
    }

    var fontWeight: Int? {
        switch self["fo:font-weight"] {
        case "normal": 400
        case "bold": 700
        case let value?: Int(value)
        case nil: nil
        }
    }

    var italic: Bool? {
        self["fo:font-style"].map { $0 == "italic" || $0 == "oblique" }
    }

    var alignment: TextAlignment? {
        self["fo:text-align"].flatMap(TextAlignment.init(rawValue:))
    }

    /// Shapes Mindy does not draw come in as a rounded rectangle.
    var shape: NodeShape? {
        guard let name = self["shape-class"]?.replacingOccurrences(of: "org.xmind.topicShape.", with: "") else { return nil }
        return switch name {
        case "rect": .rect
        case "ellipserect", "ellipticrectangle": .capsule
        case "ellipse", "circle": .ellipse
        case "underline", "doubleunderline": .underline
        default: .roundedRect
        }
    }

    /// Bight and fold lines come in as the curve and elbow they look most like.
    var linkShape: LinkShape? {
        guard let name = self["line-class"]?.replacingOccurrences(of: "org.xmind.branchConnection.", with: "") else { return nil }
        return switch name {
        case "straight": .straight
        case "elbow", "fold": .elbow
        case "roundedElbow", "roundedfold": .roundedElbow
        default: .curve
        }
    }

    var pattern: LinePattern? {
        switch self["line-pattern"] {
        case nil: nil
        case "solid": .solid
        case "dot", "roundDot", "squareDot": .dot
        default: .dash
        }
    }

    func arrow(_ name: String) -> ArrowShape? {
        guard let value = self[name]?.replacingOccurrences(of: "org.xmind.arrowShape.", with: "") else { return nil }
        return switch value {
        case "none": ArrowShape.none
        case "dot", "square", "herringbone": .dot
        default: .triangle
        }
    }

    /// A color XMind calls "none": nothing is painted.
    private func paint(_ name: String) -> RGBAColor? {
        self[name] == "none" ? RGBAColor(red: 0, green: 0, blue: 0, alpha: 0) : color(name)
    }

    var nodeStyle: NodeStyle {
        NodeStyle(
            fill: paint("svg:fill"), text: color("fo:color"), border: paint("border-line-color"),
            borderWidth: number("border-line-width"), shape: shape, fontFamily: fontFamily, fontSize: number("fo:font-size"),
            fontWeight: fontWeight, italic: italic, alignment: alignment, linkShape: linkShape, linkWidth: number("line-width")
        )
    }

    var linkStyle: LinkStyle {
        LinkStyle(
            color: color("line-color"), width: number("line-width"), pattern: pattern, sourceArrow: arrow("arrow-begin-class"),
            targetArrow: arrow("arrow-end-class")
        )
    }
}

extension String {
    fileprivate var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

extension Theme {
    /// What XMind falls back on for a value a theme leaves unset, from Xmind.app 26.05's
    /// renderer/1857.js: its fallback color theme and skeleton theme, with the overrides
    /// XMind lays on top of them. The skeleton's font weights are not taken: a thumbnail
    /// XMind drew shows a center without a weight in normal type. Padding and gaps are
    /// not in XMind's themes at all; they come from the same file's spacing table.
    private struct XMindDefault {
        let fill: ThemePaint
        let text: RGBAColor
        let line: RGBAColor
        let shape: NodeShape
        let linkShape: LinkShape
        let fontSize: Double
        let alignment: TextAlignment
        let padding: CGSize
        let gapToTargets: Double
        let gapBetweenTargets: Double

        static let lineWidth = 2.0

        static func of(_ level: Level) -> XMindDefault {
            switch level {
            case .center:
                XMindDefault(
                    fill: .color(RGBAColor(hex: "#3949AB")!), text: .white, line: RGBAColor(hex: "#141414")!, shape: .roundedRect,
                    linkShape: .curve, fontSize: 30, alignment: .center, padding: CGSize(width: 29, height: 15),
                    gapToTargets: 50, gapBetweenTargets: 35
                )
            case .main:
                XMindDefault(
                    fill: .color(RGBAColor(hex: "#EEEEEE")!), text: RGBAColor(hex: "#333333")!, line: RGBAColor(hex: "#333333")!,
                    shape: .roundedRect, linkShape: .roundedElbow, fontSize: 18, alignment: .left,
                    padding: CGSize(width: 18, height: 10), gapToTargets: 26, gapBetweenTargets: 6
                )
            case .sub:
                XMindDefault(
                    fill: .none, text: RGBAColor(hex: "#0A0E16")!, line: RGBAColor(hex: "#232323")!, shape: .underline,
                    linkShape: .roundedElbow, fontSize: 14, alignment: .left, padding: CGSize(width: 6, height: 6),
                    gapToTargets: 26, gapBetweenTargets: 8
                )
            case .free:
                XMindDefault(
                    fill: .color(RGBAColor(hex: "#00897B")!), text: .white, line: RGBAColor(hex: "#333333")!, shape: .roundedRect,
                    linkShape: .roundedElbow, fontSize: 14, alignment: .left, padding: CGSize(width: 11, height: 11),
                    gapToTargets: 26, gapBetweenTargets: 8
                )
            }
        }
    }

    /// The same XMind theme always gets the same id, so sheets that share it share one copy.
    init(xmind theme: XMindTheme?, sheetStyle: XMindProperties) {
        let theme = theme ?? XMindTheme()
        let map = (theme.map ?? XMindProperties()).overridden(by: sheetStyle)
        let colors = (map["multi-line-colors"] ?? "none").split(separator: " ").compactMap { RGBAColor(hex: String($0)) }
        let palette = colors.isEmpty ? nil : Palette(id: PaletteID("xmind-" + Self.digest(colors.map(\.hex).joined())), name: "XMind", colors: colors)
        let isColorTheme = theme.colorThemeID != nil
        func level(_ properties: XMindProperties?, _ level: Level, source: LevelStyle?) -> LevelStyle {
            Self.xmindLevel(properties ?? XMindProperties(), level, source: source, hasPalette: palette != nil, isColorTheme: isColorTheme)
        }
        let center = level(theme.centralTopic, .center, source: nil)
        let main = level(theme.mainTopic, .main, source: center)
        let relationship = theme.relationship ?? XMindProperties()
        let content = Theme(
            id: ThemeID(""),
            name: "XMind",
            background: map.color("svg:fill") ?? .white,
            palette: palette,
            center: center,
            main: main,
            sub: level(theme.subTopic, .sub, source: main),
            free: level(theme.floatingTopic, .free, source: center),
            relationship: RelationshipStyle(
                color: relationship.color("line-color") ?? RGBAColor(hex: "#00897B")!, width: relationship.number("line-width") ?? 2,
                pattern: relationship.pattern ?? .dash, sourceArrow: relationship.arrow("arrow-begin-class") ?? .none,
                targetArrow: relationship.arrow("arrow-end-class") ?? .triangle
            ),
            taperedMainLinks: map["line-tapered"] == "tapered"
        )
        self = content
        self.id = ThemeID("xmind-" + Self.digest(content.canonicalJSON))
    }

    /// XMind's "inherited" is worked out when the node is drawn: a line color or width
    /// comes from the node's source, which for a free node is its sheet's center (a
    /// thumbnail XMind drew shows a free node's lines in the center's color), a border
    /// from the node's own line, a main node's fill
    /// from its line color, a sub node's from a tint of it when the map has a palette, and
    /// text from the contrast rule. XMind treats most unset values the same way, except a
    /// fill when the map has no palette, and a fill or text color in a theme that is not
    /// one of its color themes. Those, and a value with no source to come from, take
    /// `XMindDefault`.
    private static func xmindLevel(
        _ style: XMindProperties, _ level: Level, source: LevelStyle?, hasPalette: Bool, isColorTheme: Bool
    ) -> LevelStyle {
        let fallback = XMindDefault.of(level)
        func inherits(_ name: String, whenUnset: Bool) -> Bool {
            style[name] == "inherited" || (style[name] == nil && whenUnset)
        }
        let lineWidth = inherits("line-width", whenUnset: true)
            ? source?.linkWidth ?? XMindDefault.lineWidth
            : style.number("line-width") ?? XMindDefault.lineWidth
        let fill: ThemePaint = if style["svg:fill"] == "none" {
            .none
        } else if inherits("svg:fill", whenUnset: isColorTheme && hasPalette) {
            switch level {
            case .main: .nodeColor
            case .sub: hasPalette ? .nodeColorTint : .nodeColor
            case .center, .free: fallback.fill
            }
        } else {
            style.color("svg:fill").map(ThemePaint.color) ?? fallback.fill
        }
        let text: ThemeText = if inherits("fo:color", whenUnset: isColorTheme) {
            level == .sub && hasPalette ? .contrastingWithNodeColor : .contrasting
        } else {
            .color(style.color("fo:color") ?? fallback.text)
        }
        let border: ThemePaint = if style["border-line-color"] == "none" {
            .none
        } else {
            style.color("border-line-color").map(ThemePaint.color) ?? .nodeColor
        }
        let inheritsLineColor = inherits("line-color", whenUnset: true)
        return LevelStyle(
            color: inheritsLineColor ? source?.color ?? fallback.line : style.color("line-color") ?? fallback.line,
            colorFlows: (level == .main || level == .sub) && inheritsLineColor,
            fill: fill,
            text: text,
            border: border,
            borderWidth: style.number("border-line-width") ?? lineWidth,
            shape: style.shape ?? fallback.shape,
            font: TextFont(
                family: style.fontFamily, size: style.number("fo:font-size") ?? fallback.fontSize,
                weight: style.fontWeight ?? 400, italic: style.italic ?? false
            ),
            alignment: style.alignment ?? fallback.alignment,
            padding: fallback.padding,
            linkShape: style.linkShape ?? fallback.linkShape,
            linkWidth: lineWidth,
            gapToTargets: fallback.gapToTargets,
            gapBetweenTargets: fallback.gapBetweenTargets
        )
    }

    /// The first 16 hex digits of the SHA-256 of `text`: the same in every run, unlike `hashValue`.
    private static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}

/// A key of a JSON object, whatever it is called.
private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        nil
    }
}

private struct XMindPosition: Decodable {
    let x: Double
    let y: Double
}

/// The parts of a topic Mindy reads, and the names of all its keys, so that the
/// import report can count what it does not read. A part of a kind Mindy reads
/// that is not in the shape XMind writes counts as missing.
private struct XMindTopic: Decodable {
    struct Children: Decodable {
        let attached: [XMindTopic]?
        let detached: [Detached]?
        let kinds: [String: Int]

        private enum CodingKeys: CodingKey {
            case attached, detached
        }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            attached = try fields.decodeIfPresent([XMindTopic].self, forKey: .attached)
            detached = try fields.decodeIfPresent([Detached].self, forKey: .detached)
            let all = try decoder.container(keyedBy: AnyKey.self)
            var kinds: [String: Int] = [:]
            for key in all.allKeys {
                kinds[key.stringValue] = (try? all.decode([Lenient<Ignored>].self, forKey: key))?.count ?? 0
            }
            self.kinds = kinds
        }
    }

    struct Detached: Decodable {
        let topic: XMindTopic
        let position: XMindPosition

        private enum CodingKeys: CodingKey {
            case position
        }

        init(from decoder: any Decoder) throws {
            topic = try XMindTopic(from: decoder)
            position = try decoder.container(keyedBy: CodingKeys.self).decode(XMindPosition.self, forKey: .position)
        }
    }

    struct Image: Decodable {
        let src: String
        let width: Double?
        let height: Double?
    }

    struct Notes: Decodable {
        struct Content: Decodable {
            let content: String
        }

        struct Operations: Decodable {
            struct Operation: Decodable {
                let attributes: [String: Lenient<Ignored>]?
            }

            let ops: [Lenient<Operation>]
        }

        let plain: Content?
        let realHTML: Content?
        let ops: Operations?

        /// Lists, bold and the like, which Mindy's plain-text note drops.
        var isFormatted: Bool {
            (realHTML?.content.contains("<") ?? false)
                || (ops?.ops.contains { !($0.value?.attributes?.isEmpty ?? true) } ?? false)
        }
    }

    struct MarkerRef: Decodable {
        let markerId: String
    }

    let id: String
    let title: String?
    let attributedTitle: [XMindProperties]?
    let structureClass: String?
    let children: Children?
    let extensions: XMindExtensions?
    let style: XMindStyle?
    let position: XMindPosition?
    let branch: String?
    let image: Image?
    let href: String?
    let notes: Notes?
    let markers: [MarkerRef]?
    let keys: [String]

    private enum CodingKeys: String, CodingKey {
        case id, title, attributedTitle, structureClass, children, extensions, style, position, branch, image, href, notes, markers
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        id = try fields.decode(String.self, forKey: .id)
        title = try fields.decodeIfPresent(String.self, forKey: .title)
        structureClass = try fields.decodeIfPresent(String.self, forKey: .structureClass)
        children = try fields.decodeIfPresent(Children.self, forKey: .children)
        extensions = try fields.decodeIfPresent(XMindExtensions.self, forKey: .extensions)
        style = try fields.decodeIfPresent(XMindStyle.self, forKey: .style)
        attributedTitle = try? fields.decodeIfPresent([XMindProperties].self, forKey: .attributedTitle)
        position = try? fields.decodeIfPresent(XMindPosition.self, forKey: .position)
        branch = try? fields.decodeIfPresent(String.self, forKey: .branch)
        image = try? fields.decodeIfPresent(Image.self, forKey: .image)
        href = try? fields.decodeIfPresent(String.self, forKey: .href)
        notes = try? fields.decodeIfPresent(Notes.self, forKey: .notes)
        markers = try? fields.decodeIfPresent([MarkerRef].self, forKey: .markers)
        keys = try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue)
    }

    /// XMind's rule: the runs' format is drawn only when their texts spell the title.
    var titleRuns: [TitleRun] {
        guard let attributedTitle else { return [] }
        let runs = attributedTitle.map { TitleRun(text: $0["text"] ?? "", format: $0.textFormat) }
        guard runs.map(\.text).joined() == title ?? "" else { return [] }
        return TitleRun.normalized(runs)
    }
}

/// Anything, read as nothing.
private struct Ignored: Decodable {
    init(from decoder: any Decoder) throws {}
}

private struct Lenient<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}

/// Only the unbalanced map's `right-number` is read. Any other extension, in whatever
/// shape it comes, is skipped instead of failing the file, and its provider is kept
/// for the import report.
private struct XMindExtensions: Decodable {
    static let unbalanced = "org.xmind.ui.map.unbalanced"

    let rightNumber: Int?
    let providers: [String]

    private struct Extension: Decodable {
        struct Item: Decodable {
            let name: String?
            let content: String?
        }

        let provider: String?
        let content: [Item]?
    }

    private struct Provider: Decodable {
        let provider: String
    }

    init(from decoder: any Decoder) throws {
        let extensions = (try? [Lenient<Extension>](from: decoder)) ?? []
        let unbalanced = extensions.lazy.compactMap(\.value).first { $0.provider == Self.unbalanced }
        rightNumber = unbalanced?.content?.first { $0.name == "right-number" }?.content.flatMap { Int($0) }
        providers = ((try? [Lenient<Provider>](from: decoder)) ?? []).compactMap(\.value?.provider)
    }
}

/// XMind numbers the control points by end: "0" belongs to `end1Id`, "1" to `end2Id`.
private struct XMindRelationship: Decodable {
    let end1Id: String
    let end2Id: String
    let controlPoints: [String: XMindControlPoint]?
    let style: XMindStyle?
    /// An empty title draws nothing, and XMind's converter gives every XMind 8 relationship one.
    let title: String?
    /// Mindy draws a link's text in one format, so a run's own format is left out.
    let hasTitleFormatting: Bool
    let keys: [String]

    private enum CodingKeys: CodingKey {
        case end1Id, end2Id, controlPoints, style, title, attributedTitle
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        end1Id = try fields.decode(String.self, forKey: .end1Id)
        end2Id = try fields.decode(String.self, forKey: .end2Id)
        controlPoints = try fields.decodeIfPresent([String: XMindControlPoint].self, forKey: .controlPoints)
        style = try fields.decodeIfPresent(XMindStyle.self, forKey: .style)
        title = ((try? fields.decodeIfPresent(String.self, forKey: .title)) ?? nil).flatMap { $0.isEmpty ? nil : $0 }
        let runs = ((try? fields.decodeIfPresent([XMindProperties].self, forKey: .attributedTitle)) ?? nil) ?? []
        hasTitleFormatting = title != nil && runs.contains { $0.textFormat != TextFormat() }
        keys = try decoder.container(keyedBy: AnyKey.self).allKeys.map(\.stringValue)
    }
}

/// XMind reads `x` and `y` first when a point carries both forms.
private struct XMindControlPoint: Decodable {
    let point: ControlPoint

    private enum CodingKeys: CodingKey {
        case x, y, amount, angle
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        if let x = try fields.decodeIfPresent(Double.self, forKey: .x), let y = try fields.decodeIfPresent(Double.self, forKey: .y) {
            point = .offset(CGPoint(x: x, y: y))
        } else if let amount = try fields.decodeIfPresent(Double.self, forKey: .amount),
                  let angle = try fields.decodeIfPresent(Double.self, forKey: .angle) {
            point = .polar(amount: amount, angle: angle)
        } else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: fields.codingPath,
                debugDescription: "a relationship's control point has neither x and y nor amount and angle."
            ))
        }
    }
}

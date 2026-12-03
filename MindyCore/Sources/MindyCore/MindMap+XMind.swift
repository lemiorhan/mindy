import CryptoKit
import Foundation
import ZIPFoundation

public enum XMindReadError: Error, Equatable, Sendable {
    case notAZip
    case noContent
    case xmind8
    case unreadableContent(String)
    case relationshipEndMissing
    case relationshipToItself

    public var message: String {
        switch self {
        case .notAZip:
            "This file isn't an XMind file: it isn't a zip archive."
        case .noContent:
            "This XMind file has neither a content.json nor a content.xml."
        case .xmind8:
            "This file is in the XMind 8 format, which Mindy can't open yet."
        case .unreadableContent(let reason):
            "The content.json in this XMind file can't be read: \(reason)"
        case .relationshipEndMissing:
            "A relationship in this XMind file points to a topic that isn't in the file."
        case .relationshipToItself:
            "A relationship in this XMind file starts and ends on the same topic."
        }
    }
}

extension MindMap {
    static let sheetGap: CGFloat = 120

    /// Each sheet becomes a center node, and the sheets share one map. The sheets
    /// are arranged in XMind's order, row by row, in a grid that is about as many
    /// columns wide as it is rows tall.
    public init(xmind data: Data) throws(XMindReadError) {
        let archive: Archive
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw .notAZip
        }
        guard let entry = archive["content.json"] else {
            throw archive["content.xml"] == nil ? .noContent : .xmind8
        }
        let sheets: [XMindSheet]
        do {
            var json = Data()
            _ = try archive.extract(entry) { json.append($0) }
            sheets = try JSONDecoder().decode([XMindSheet].self, from: json)
        } catch {
            throw .unreadableContent(Self.reason(error))
        }
        self.init()
        var sheetNodes: [[NodeID]] = []
        for sheet in sheets {
            sheetNodes.append(try add(sheet))
        }
        arrange(sheetNodes)
    }

    /// Returns the sheet's nodes. The center sits at the origin, and each free node
    /// at its XMind position, which is taken to be relative to the center. The sheet's
    /// theme goes to its center and free nodes (docs/kararlar.md, "XMind'dan içe
    /// aktarma"), and the first sheet's theme is also the map's, for nodes added later.
    private mutating func add(_ sheet: XMindSheet) throws(XMindReadError) -> [NodeID] {
        let theme = Theme(xmind: sheet.theme, sheetStyle: sheet.style?.properties ?? XMindProperties())
        if nodes.isEmpty {
            themes = [theme.id: theme]
            defaultTheme = theme.id
        }
        themes[theme.id] = theme
        var nodeIDs: [String: NodeID] = [:]
        let center = add(sheet.rootTopic, nodeIDs: &nodeIDs)
        nodes[center]!.isCenter = true
        nodes[center]!.centerTitle = sheet.title
        nodes[center]!.position = .zero
        for id in nodeIDs.values where nodes[id]!.position != nil {
            nodes[id]!.ownTheme = theme.id
        }
        for relationship in sheet.relationships ?? [] {
            guard let source = nodeIDs[relationship.end1Id], let target = nodeIDs[relationship.end2Id] else {
                throw .relationshipEndMissing
            }
            guard source != target else { throw .relationshipToItself }
            var link = Link(id: makeLinkID(), source: source, target: target, isStructural: false)
            link.sourceControlPoint = relationship.controlPoints?["0"]?.point
            link.targetControlPoint = relationship.controlPoints?["1"]?.point
            link.style = relationship.style?.properties.linkStyle ?? LinkStyle()
            links.append(link)
        }
        return Array(nodeIDs.values)
    }

    private mutating func arrange(_ sheets: [[NodeID]]) {
        guard !sheets.isEmpty else { return }
        var measurer = NodeMeasurer()
        let sizes = measurer.sizes(of: self)
        let places = places(sizes: sizes)
        let boxes = sheets.map { ids in
            ids.reduce(CGRect.null) { box, id in
                let size = sizes[id]!
                let place = places[id]!
                return box.union(CGRect(x: place.x - size.width / 2, y: place.y - size.height / 2, width: size.width, height: size.height))
            }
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

    private mutating func add(_ topic: XMindTopic, nodeIDs: inout [String: NodeID]) -> NodeID {
        let id = makeNode()
        nodeIDs[topic.id] = id
        nodes[id]!.title = topic.title ?? ""
        if let properties = topic.style?.properties {
            nodes[id]!.color = properties.color("line-color")
            nodes[id]!.style = properties.nodeStyle
        }
        nodes[id]!.ownLayout = topic.structureClass.flatMap { Layout(xmindStructureClass: $0, rightNumber: topic.extensions?.rightNumber) }
        for child in topic.children?.attached ?? [] {
            let target = add(child, nodeIDs: &nodeIDs)
            links.append(Link(id: makeLinkID(), source: id, target: target, isStructural: true))
        }
        for child in topic.children?.detached ?? [] {
            let free = add(child.topic, nodeIDs: &nodeIDs)
            nodes[free]!.position = CGPoint(x: child.position.x, y: child.position.y)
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

private struct XMindTopic: Decodable {
    struct Children: Decodable {
        let attached: [XMindTopic]?
        let detached: [Detached]?
    }

    struct Detached: Decodable {
        struct Position: Decodable {
            let x: Double
            let y: Double
        }

        let topic: XMindTopic
        let position: Position

        private enum CodingKeys: CodingKey {
            case position
        }

        init(from decoder: any Decoder) throws {
            topic = try XMindTopic(from: decoder)
            position = try decoder.container(keyedBy: CodingKeys.self).decode(Position.self, forKey: .position)
        }
    }

    let id: String
    let title: String?
    let structureClass: String?
    let children: Children?
    let extensions: XMindExtensions?
    let style: XMindStyle?
}

/// Only the unbalanced map's `right-number` is read. Any other extension, in whatever
/// shape it comes, is skipped instead of failing the file.
private struct XMindExtensions: Decodable {
    let rightNumber: Int?

    private struct Extension: Decodable {
        struct Item: Decodable {
            let name: String?
            let content: String?
        }

        let provider: String?
        let content: [Item]?
    }

    private struct Lenient<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: any Decoder) throws {
            value = try? Value(from: decoder)
        }
    }

    init(from decoder: any Decoder) throws {
        let extensions = (try? [Lenient<Extension>](from: decoder)) ?? []
        let unbalanced = extensions.lazy.compactMap(\.value).first { $0.provider == "org.xmind.ui.map.unbalanced" }
        rightNumber = unbalanced?.content?.first { $0.name == "right-number" }?.content.flatMap { Int($0) }
    }
}

/// XMind numbers the control points by end: "0" belongs to `end1Id`, "1" to `end2Id`.
private struct XMindRelationship: Decodable {
    let end1Id: String
    let end2Id: String
    let controlPoints: [String: XMindControlPoint]?
    let style: XMindStyle?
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

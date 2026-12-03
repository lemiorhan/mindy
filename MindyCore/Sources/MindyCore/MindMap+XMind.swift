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
    /// at its XMind position, which is taken to be relative to the center.
    private mutating func add(_ sheet: XMindSheet) throws(XMindReadError) -> [NodeID] {
        var nodeIDs: [String: NodeID] = [:]
        let center = add(sheet.rootTopic, nodeIDs: &nodeIDs)
        nodes[center]!.isCenter = true
        nodes[center]!.centerTitle = sheet.title
        nodes[center]!.position = .zero
        for relationship in sheet.relationships ?? [] {
            guard let source = nodeIDs[relationship.end1Id], let target = nodeIDs[relationship.end2Id] else {
                throw .relationshipEndMissing
            }
            guard source != target else { throw .relationshipToItself }
            var link = Link(id: makeLinkID(), source: source, target: target, isStructural: false)
            link.sourceControlPoint = relationship.controlPoints?["0"]?.point
            link.targetControlPoint = relationship.controlPoints?["1"]?.point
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

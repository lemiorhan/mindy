/// Why the change tool could not read its list. Nothing in the list was applied.
public struct MapChangeReadError: Error, Equatable, Sendable {
    /// The unreadable change's place in the list, counted from 0. Nil when the list
    /// itself is unreadable.
    public let part: Int?
    public let reason: String

    public var message: String {
        let what = part.map { "Change \($0 + 1) could not be read" } ?? "The changes could not be read"
        return "\(what): \(reason) Nothing was changed."
    }
}

extension MapChange {
    /// Reads the change tool's `changes` argument.
    static func list(from json: JSON?) throws(MapChangeReadError) -> [MapChange] {
        guard case .array(let items) = json else {
            throw MapChangeReadError(part: nil, reason: "\"changes\" must be a list of changes.")
        }
        var changes: [MapChange] = []
        for (index, item) in items.enumerated() {
            do {
                changes.append(try MapChange(json: item))
            } catch {
                throw MapChangeReadError(part: index, reason: error.reason)
            }
        }
        return changes
    }

    private init(json: JSON) throws(Unreadable) {
        guard case .object(let members) = json, case .string(let kind)? = members["change"] else {
            throw Unreadable("A change must be an object with a \"change\" field.")
        }
        var fields = Fields(kind: kind, members: members)
        switch kind {
        case "addNode":
            self = .addNode(under: try fields.node("under"), title: try fields.string("title"), label: try fields.label())
        case "addCenterNode":
            self = .addCenterNode(title: try fields.string("title"), label: try fields.label())
        case "addFreeNode":
            self = .addFreeNode(title: try fields.string("title"), label: try fields.label())
        case "deleteNodes":
            self = .deleteNodes(try fields.nodes("nodes"))
        case "move":
            self = .move(try fields.node("node"), under: try fields.node("under"))
        case "reorder":
            self = .reorder(try fields.node("node"), under: try fields.node("under"), to: try fields.int("to"))
        case "setTitle":
            self = .setTitle(try fields.node("node"), try fields.string("title"))
        case "setNote":
            self = .setNote(try fields.node("node"), try fields.stringOrNull("note"))
        case "setWebAddress":
            self = .setWebAddress(try fields.node("node"), try fields.stringOrNull("webAddress"))
        case "addMarker":
            self = .addMarker(try fields.node("node"), try fields.string("marker"))
        case "removeMarker":
            self = .removeMarker(try fields.node("node"), try fields.string("marker"))
        case "setFolded":
            self = .setFolded(try fields.node("node"), try fields.bool("folded"))
        case "markCenter":
            self = .markCenter(try fields.node("node"))
        case "drawLink":
            self = .drawLink(
                from: try fields.node("from"), to: try fields.node("to"),
                isStructural: try fields.bool("isStructural"), text: try fields.optionalString("text"))
        case "setStructural":
            self = .setStructural(try fields.link("link"), try fields.bool("isStructural"))
        case "setText":
            self = .setText(try fields.link("link"), try fields.stringOrNull("text"))
        case "deleteLinks":
            self = .deleteLinks(try fields.links("links"))
        default:
            let names = Self.schemas.map(\.kind).joined(separator: ", ")
            throw Unreadable("\"\(kind)\" is not a change. The changes are \(names).")
        }
        try fields.checkNoOthers()
    }

    private struct Unreadable: Error {
        let reason: String
        init(_ reason: String) { self.reason = reason }
    }

    private struct Fields {
        let kind: String
        let members: [String: JSON]
        var read: Set<String> = ["change"]

        mutating func value(_ key: String) throws(Unreadable) -> JSON {
            read.insert(key)
            guard let value = members[key] else { throw Unreadable("\"\(key)\" is missing.") }
            return value
        }

        func wrong(_ key: String, _ shape: String) -> Unreadable {
            Unreadable("\"\(key)\" must be \(shape).")
        }

        mutating func string(_ key: String) throws(Unreadable) -> String {
            guard case .string(let text) = try value(key) else { throw wrong(key, "a string") }
            return text
        }

        mutating func stringOrNull(_ key: String) throws(Unreadable) -> String? {
            switch try value(key) {
            case .string(let text): return text
            case .null: return nil
            default: throw wrong(key, "a string or null")
            }
        }

        mutating func optionalString(_ key: String) throws(Unreadable) -> String? {
            members[key] == nil ? nil : try stringOrNull(key)
        }

        mutating func label() throws(Unreadable) -> String? {
            guard let label = try optionalString("label") else { return nil }
            if Self.digits(label) != nil {
                throw Unreadable("\"label\" must not be only digits, because digits name a node id: \"\(label)\".")
            }
            return label
        }

        mutating func bool(_ key: String) throws(Unreadable) -> Bool {
            guard case .bool(let flag) = try value(key) else { throw wrong(key, "true or false") }
            return flag
        }

        mutating func int(_ key: String) throws(Unreadable) -> Int {
            guard case .int(let number) = try value(key) else { throw wrong(key, "a whole number") }
            return number
        }

        mutating func node(_ key: String) throws(Unreadable) -> NodeRef {
            guard let ref = Self.ref(try value(key)) else { throw wrong(key, "a node id or a label") }
            return ref
        }

        mutating func nodes(_ key: String) throws(Unreadable) -> [NodeRef] {
            guard case .array(let items) = try value(key) else { throw wrong(key, "a list of node ids or labels") }
            var refs: [NodeRef] = []
            for item in items {
                guard let ref = Self.ref(item) else { throw wrong(key, "a list of node ids or labels") }
                refs.append(ref)
            }
            return refs
        }

        mutating func link(_ key: String) throws(Unreadable) -> LinkID {
            guard let id = Self.linkID(try value(key)) else { throw wrong(key, "a link id") }
            return id
        }

        mutating func links(_ key: String) throws(Unreadable) -> [LinkID] {
            guard case .array(let items) = try value(key) else { throw wrong(key, "a list of link ids") }
            var ids: [LinkID] = []
            for item in items {
                guard let id = Self.linkID(item) else { throw wrong(key, "a list of link ids") }
                ids.append(id)
            }
            return ids
        }

        func checkNoOthers() throws(Unreadable) {
            if let other = members.keys.sorted().first(where: { !read.contains($0) }) {
                throw Unreadable("\"\(other)\" is not a field of \(kind).")
            }
        }

        /// Claude often writes an id as a string, so a string of digits is an id too.
        static func ref(_ json: JSON) -> NodeRef? {
            switch json {
            case .int(let id): .node(NodeID(value: id))
            case .string(let text): digits(text).map { .node(NodeID(value: $0)) } ?? .label(text)
            default: nil
            }
        }

        static func linkID(_ json: JSON) -> LinkID? {
            switch json {
            case .int(let id): LinkID(value: id)
            case .string(let text): digits(text).map { LinkID(value: $0) }
            default: nil
            }
        }

        static func digits(_ text: String) -> Int? {
            guard !text.isEmpty, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(text)
        }
    }
}

extension MapChange {
    struct Schema {
        let kind: String
        let description: String
        let fields: [(name: String, schema: JSON, required: Bool)]

        var json: JSON {
            var properties: [String: JSON] = ["change": ["const": .string(kind)]]
            for field in fields {
                properties[field.name] = field.schema
            }
            return [
                "type": "object",
                "description": .string(description),
                "properties": .object(properties),
                "required": .array((["change"] + fields.filter(\.required).map(\.name)).map(JSON.string)),
                "additionalProperties": false,
            ]
        }
    }

    private static let node: JSON = [
        "type": ["integer", "string"],
        "description": "A node id from read_map, or the label an earlier change in this list gave a new node.",
    ]
    private static let nodes: JSON = ["type": "array", "items": node]
    private static let link: JSON = ["type": "integer", "description": "A link id from read_map."]
    private static let text: JSON = ["type": "string"]
    private static let textOrNull: JSON = ["type": ["string", "null"], "description": "null removes it."]
    private static let flag: JSON = ["type": "boolean"]
    private static let label: JSON = [
        "type": "string",
        "description": "A name later changes in this list use for the new node. Not only digits.",
    ]
    private static let marker: JSON = ["type": "string", "enum": .array(Marker.all.map { .string($0.id) })]

    static let schemas: [Schema] = [
        Schema(kind: "addNode", description: "Adds a node under another, last in its order.",
               fields: [("under", node, true), ("title", text, true), ("label", label, false)]),
        Schema(kind: "addCenterNode", description: "Adds a center node. Mindy places it.",
               fields: [("title", text, true), ("label", label, false)]),
        Schema(kind: "addFreeNode", description: "Adds a free node. Mindy places it.",
               fields: [("title", text, true), ("label", label, false)]),
        Schema(kind: "deleteNodes", description: "Deletes nodes, and the nodes only they lead to.",
               fields: [("nodes", nodes, true)]),
        Schema(kind: "move", description: "The node takes its structural link from another node, last in its order. The nodes under it come along.",
               fields: [("node", node, true), ("under", node, true)]),
        Schema(kind: "reorder", description: "Moves a node to a position among the nodes under the same node, counted from 0.",
               fields: [("node", node, true), ("under", node, true), ("to", ["type": "integer"], true)]),
        Schema(kind: "setTitle", description: "Sets a node's title.",
               fields: [("node", node, true), ("title", text, true)]),
        Schema(kind: "setNote", description: "Sets or removes a node's note.",
               fields: [("node", node, true), ("note", textOrNull, true)]),
        Schema(kind: "setWebAddress", description: "Sets or removes a node's web address.",
               fields: [("node", node, true), ("webAddress", textOrNull, true)]),
        Schema(kind: "addMarker", description: "Adds a marker to a node, in place of its marker of the same family: priority, task, flag or star.",
               fields: [("node", node, true), ("marker", marker, true)]),
        Schema(kind: "removeMarker", description: "Removes a marker from a node.",
               fields: [("node", node, true), ("marker", marker, true)]),
        Schema(kind: "setFolded", description: "Folds or unfolds a node.",
               fields: [("node", node, true), ("folded", flag, true)]),
        Schema(kind: "markCenter", description: "Makes a node a center node.",
               fields: [("node", node, true)]),
        Schema(kind: "drawLink", description: "Draws a link. A structural link puts the target under the source; a relationship link only connects them, and can carry text.",
               fields: [("from", node, true), ("to", node, true), ("isStructural", flag, true), ("text", text, false)]),
        Schema(kind: "setStructural", description: "Makes a link structural or a relationship link.",
               fields: [("link", link, true), ("isStructural", flag, true)]),
        Schema(kind: "setText", description: "Sets or removes a relationship link's text.",
               fields: [("link", link, true), ("text", textOrNull, true)]),
        Schema(kind: "deleteLinks", description: "Deletes links.",
               fields: [("links", ["type": "array", "items": link], true)]),
    ]
}

import Foundation
import Network

/// A map window the MCP server reads and changes (ADR 0004).
@MainActor
public protocol MapHost: AnyObject {
    var map: MindMap { get }
    var selection: Set<NodeID> { get }
    var linkSelection: Set<LinkID> { get }
    /// True while the user types a title or drags a node.
    var isUserEditing: Bool { get }
    /// Applies all the changes, or none of them.
    func apply(_ changes: [MapChange]) throws(MapChangeRejection) -> [String: NodeID]
    func claudeHook(_ hook: ClaudeHook)
}

/// Mindy's MCP server. Claude Code in a window's terminal panel reads and changes that
/// window's map through it, with the key the window registered.
@MainActor
public final class MCPServer {
    public static let protocolVersion = "2025-11-25"
    static let readMap = "read_map"
    static let changeMap = "change_map"
    static let readGuide = "read_guide"

    /// How long a change waits for the user to stop editing before Claude is told to try
    /// again (docs/kararlar.md, "Claude ve harita").
    public var editWaitLimit: Duration
    /// The wait for the user reads the time and sleeps on this clock. Tests give one that
    /// a loaded machine cannot stretch.
    var clock: any Clock<Duration> = ContinuousClock()
    private let version: String
    private let guide: MapGuide
    private var hosts: [String: WeakHost] = [:]
    var listener: NWListener?

    public init(version: String, guide: MapGuide, editWaitLimit: Duration = .seconds(10)) {
        self.version = version
        self.guide = guide
        self.editWaitLimit = editWaitLimit
    }

    /// Returns the key that reaches this host's map, and no other.
    public func register(_ host: MapHost) -> String {
        var generator = SystemRandomNumberGenerator()
        let key = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }.joined()
        hosts[key] = WeakHost(host: host)
        return key
    }

    public func unregister(_ key: String) {
        hosts[key] = nil
    }

    /// The response that refuses a request, read from its head alone so that a refused
    /// request's body is never read. Nil lets it through.
    func refusal(of request: HTTPRequest) -> HTTPResponse? {
        if request.headers["origin"] != nil {
            return HTTPResponse(status: 403)
        }
        if host(of: request) == nil {
            return HTTPResponse(status: 401, headers: ["WWW-Authenticate": "Bearer"])
        }
        return nil
    }

    private func host(of request: HTTPRequest) -> MapHost? {
        guard let value = request.headers["authorization"], value.hasPrefix("Bearer ") else { return nil }
        return hosts[String(value.dropFirst("Bearer ".count))]?.host
    }

    public func respond(to request: HTTPRequest) async -> HTTPResponse {
        if let refusal = refusal(of: request) {
            return refusal
        }
        let host = host(of: request)!
        guard request.path == "/mcp" || request.path == "/hooks" else {
            return HTTPResponse(status: 404)
        }
        guard request.method == "POST" else {
            return HTTPResponse(status: 405, headers: ["Allow": "POST"])
        }
        if request.path == "/hooks" {
            return hook(request, host: host)
        }
        // A newer client asks with its own version first. An empty 400 sends Claude Code
        // back to `initialize` (docs/plan.md, "T23'ün sonucu").
        if let version = request.headers["mcp-protocol-version"], version != Self.protocolVersion {
            return HTTPResponse(status: 400)
        }
        guard let message = try? JSON(data: request.body) else {
            return .json(Self.error(-32700, "Parse error", id: .null), status: 400)
        }
        guard case .object = message else {
            return .json(Self.error(-32600, "Invalid Request", id: .null), status: 400)
        }
        guard let method = message["method"]?.string, let id = message["id"] else {
            return HTTPResponse(status: 202)
        }
        return switch await answer(method, params: message["params"], host: host) {
        case .success(let result): .json(["jsonrpc": "2.0", "id": id, "result": result])
        case .failure(let error): .json(Self.error(error.code, error.message, id: id))
        }
    }

    /// Answers before Claude Code goes on, so a request's changes come after the hook that
    /// started it. The answer has no body: what a UserPromptSubmit hook prints reaches Claude.
    private func hook(_ request: HTTPRequest, host: MapHost) -> HTTPResponse {
        guard let input = try? JSON(data: request.body), case .object = input else {
            return HTTPResponse(status: 400)
        }
        if let hook = ClaudeHook(input: input) {
            host.claudeHook(hook)
        }
        return HTTPResponse(status: 204)
    }

    private struct RPCError: Error {
        let code: Int
        let message: String
    }

    private static func error(_ code: Int, _ message: String, id: JSON) -> JSON {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .int(code), "message": .string(message)]]
    }

    private func answer(_ method: String, params: JSON?, host: MapHost) async -> Result<JSON, RPCError> {
        switch method {
        case "initialize":
            return .success([
                "protocolVersion": .string(Self.protocolVersion),
                "capabilities": ["tools": [:]],
                "serverInfo": ["name": "mindy", "version": .string(version)],
            ])
        case "ping":
            return .success([:])
        case "tools/list":
            return .success(["tools": tools])
        case "tools/call":
            guard let name = params?["name"]?.string else {
                return .failure(RPCError(code: -32602, message: "Invalid params"))
            }
            let arguments = params?["arguments"] ?? [:]
            switch name {
            case Self.readMap: return .success(Self.toolResult(read(arguments, host: host)))
            case Self.changeMap: return .success(Self.toolResult(await change(arguments, host: host)))
            case Self.readGuide: return .success(Self.toolResult(readGuide(arguments)))
            default: return .failure(RPCError(code: -32602, message: "Unknown tool: \(name)"))
            }
        default:
            return .failure(RPCError(code: -32601, message: "Method not found"))
        }
    }

    private static func toolResult(_ result: Result<String, ToolError>) -> JSON {
        switch result {
        case .success(let text): ["content": [["type": "text", "text": .string(text)]], "isError": false]
        case .failure(let error): ["content": [["type": "text", "text": .string(error.message)]], "isError": true]
        }
    }

    private struct ToolError: Error {
        let message: String
    }

    private static func arguments(_ arguments: JSON, of tool: String, allowing names: Set<String>) -> Result<[String: JSON], ToolError> {
        guard case .object(let members) = arguments else {
            return .failure(ToolError(message: "The arguments of \(tool) must be an object."))
        }
        if let other = members.keys.sorted().first(where: { !names.contains($0) }) {
            return .failure(ToolError(message: "\"\(other)\" is not an argument of \(tool)."))
        }
        return .success(members)
    }

    private func read(_ arguments: JSON, host: MapHost) -> Result<String, ToolError> {
        let members: [String: JSON]
        switch Self.arguments(arguments, of: Self.readMap, allowing: ["under"]) {
        case .success(let value): members = value
        case .failure(let error): return .failure(error)
        }
        var root: NodeID?
        if let under = members["under"] {
            guard let value = under.int ?? under.string.flatMap({ Int($0) }) else {
                return .failure(ToolError(message: "\"under\" must be a node id."))
            }
            root = NodeID(value: value)
        }
        guard let outline = host.map.outline(under: root, selection: host.selection, linkSelection: host.linkSelection) else {
            return .failure(ToolError(message: "There is no node \(root!.value)."))
        }
        return .success(outline)
    }

    private func readGuide(_ arguments: JSON) -> Result<String, ToolError> {
        let members: [String: JSON]
        switch Self.arguments(arguments, of: Self.readGuide, allowing: ["mapType"]) {
        case .success(let value): members = value
        case .failure(let error): return .failure(error)
        }
        let mapType = members["mapType"]?.string
        guard members["mapType"] == nil || mapType != nil, let detail = guide.detail(mapType: mapType) else {
            let names = guide.mapTypes.map { "\"\($0)\"" }.joined(separator: ", ")
            return .failure(ToolError(message: "\"mapType\" must be one of \(names)."))
        }
        return .success(detail)
    }

    private func change(_ arguments: JSON, host: MapHost) async -> Result<String, ToolError> {
        let changes: [MapChange]
        switch Self.arguments(arguments, of: Self.changeMap, allowing: ["changes"]) {
        case .success(let members):
            do {
                changes = try MapChange.list(from: members["changes"])
            } catch {
                return .failure(ToolError(message: error.message))
            }
        case .failure(let error):
            return .failure(error)
        }
        guard await clock.waitForTheUser(host, upTo: editWaitLimit) else {
            return .failure(ToolError(message: "The user is editing the map. Nothing was changed. Try again in a moment."))
        }
        let labels: [String: NodeID]
        do {
            labels = try host.apply(changes)
        } catch {
            return .failure(ToolError(message: error.message))
        }
        var text = changes.count == 1 ? "The change was applied." : "All \(changes.count) changes were applied."
        if !labels.isEmpty {
            let named = labels.sorted { $0.value.value < $1.value.value }.map { "\"\($0.key)\" is node \($0.value.value)" }
            text += " Labelled nodes: \(named.joined(separator: ", "))."
        }
        return .success(text)
    }

    var tools: JSON {
        .array(Self.mapTools + [
            [
                "name": .string(Self.readGuide),
                "description": """
                    Reads the guide to building a map: the process, the rules, the checklist, and the section of \
                    one map type. Read it before you create or improve a map.
                    """,
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "mapType": [
                            "type": "string", "enum": .array(guide.mapTypes.map(JSON.string)),
                            "description": "The map's type. Leave it out to read every type's section.",
                        ],
                    ],
                    "additionalProperties": false,
                ],
            ],
        ])
    }

    static let mapTools: [JSON] = [
        [
            "name": .string(readMap),
            "description": """
                Reads the map as an indented list. Each node shows its id, its title in quotes, and the id of the \
                structural link it receives; nodes the user selected are marked. Relationship links follow in their \
                own list. Pass "under" to read only the nodes under one node.
                """,
            "inputSchema": [
                "type": "object",
                "properties": ["under": ["type": "integer", "description": "A node id."]],
                "additionalProperties": false,
            ],
        ],
        [
            "name": .string(changeMap),
            "description": """
                Changes the map with a list of changes, applied in order: all of them, or none. If one is refused, \
                the error says which and why. Ids come from read_map. A new node can take a label, and later changes \
                in the same list can name it by that label; the result gives the labelled nodes' ids.
                """,
            "inputSchema": [
                "type": "object",
                "properties": ["changes": ["type": "array", "items": ["anyOf": .array(MapChange.schemas.map(\.json))]]],
                "required": ["changes"],
                "additionalProperties": false,
            ],
        ],
    ]
}

private struct WeakHost {
    weak var host: MapHost?
}

private extension Clock where Duration == Swift.Duration {
    /// False when the user is still editing at `limit`.
    @MainActor
    func waitForTheUser(_ host: MapHost, upTo limit: Duration) async -> Bool {
        let deadline = now.advanced(by: limit)
        while host.isUserEditing {
            guard now < deadline else { return false }
            try? await sleep(for: .milliseconds(50))
        }
        return true
    }
}

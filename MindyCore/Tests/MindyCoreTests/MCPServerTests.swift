import Foundation
import Testing
@testable import MindyCore

@MainActor
final class FakeHost: MapHost {
    var stored: MindMap
    var reads = 0
    var applies = 0
    var selection: Set<NodeID> = []
    var linkSelection: Set<LinkID> = []
    var isUserEditing = false
    private var measurer = NodeMeasurer()

    init(_ map: MindMap) {
        stored = map
    }

    var map: MindMap {
        reads += 1
        return stored
    }

    func apply(_ changes: [MapChange]) throws(MapChangeRejection) -> [String: NodeID] {
        applies += 1
        return try stored.apply(changes, measurer: &measurer)
    }

    var hooks: [ClaudeHook] = []

    func claudeHook(_ hook: ClaudeHook) {
        hooks.append(hook)
    }
}

/// A center "Costs" (1) and under it "Rent" (2), through link 3.
func costsMap(center: String = "Costs") -> MindMap {
    var map = MindMap()
    let costs = map.addFreeNode(at: .zero)
    map.markCenter(costs, places: [:])
    map.setTitle(center, of: costs)
    map.setTitle("Rent", of: map.tab(from: costs))
    return map
}

func rpc(_ method: String, id: JSON? = 1, params: JSON? = nil, key: String?, headers: [String: String] = [:]) -> HTTPRequest {
    var message: [String: JSON] = ["jsonrpc": "2.0", "method": .string(method)]
    message["id"] = id
    message["params"] = params
    var all = headers
    if let key {
        all["Authorization"] = "Bearer \(key)"
    }
    return HTTPRequest(method: "POST", path: "/mcp", headers: all, body: JSON.object(message).data())
}

func call(_ tool: String, _ arguments: JSON, key: String?) -> HTTPRequest {
    rpc("tools/call", params: ["name": .string(tool), "arguments": arguments], key: key)
}

func body(_ response: HTTPResponse) throws -> JSON {
    try JSON(data: response.body)
}

/// The text and isError of a tools/call result.
func toolResult(_ response: HTTPResponse) throws -> (text: String, isError: Bool) {
    let result = try #require(try body(response)["result"])
    let text = try #require(result["content"].flatMap { content -> String? in
        guard case .array(let items) = content, items.count == 1, items[0]["type"] == "text" else { return nil }
        return items[0]["text"]?.string
    })
    let isError = try #require(result["isError"])
    return (text, isError == true)
}

/// Each sleep moves this clock by exactly what it asked for, however long the machine
/// took, so a loaded machine cannot stretch the server's wait for the user. The sleep still
/// takes real time, so a request answered side by side would still overtake a waiting one.
/// `onSleep` sees the time each sleep ends at.
final class SteppingClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Swift.Duration

        func advanced(by duration: Swift.Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Swift.Duration { other.offset - offset }
        static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.offset < rhs.offset }
    }

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private let onSleep: (@MainActor @Sendable (Instant) -> Void)?

    init(onSleep: (@MainActor @Sendable (Instant) -> Void)? = nil) {
        self.onSleep = onSleep
    }

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Swift.Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
        try await Task.sleep(for: now.duration(to: deadline))
        let reached = lock.withLock {
            current = max(current, deadline)
            return current
        }
        await onSleep?(reached)
    }
}

@MainActor
@Suite("MCP server")
struct MCPServerTests {
    let server = MCPServer(version: "test", guide: sampleGuide)
    let host = FakeHost(costsMap())
    let key: String

    init() {
        key = server.register(host)
    }

    @Test func initializeAnswersTheSpecsVersionWithToolsAndNoSession() async throws {
        let response = await server.respond(to: rpc("initialize", id: 0, params: ["protocolVersion": "2025-11-25"], key: key))
        #expect(response.status == 200)
        #expect(response.headers["Content-Type"] == "application/json")
        #expect(response.headers.keys.allSatisfy { $0.lowercased() != "mcp-session-id" })
        #expect(try body(response) == [
            "jsonrpc": "2.0", "id": 0,
            "result": [
                "protocolVersion": "2025-11-25",
                "capabilities": ["tools": [:]],
                "serverInfo": ["name": "mindy", "version": "test"],
            ],
        ])
    }

    @Test func anOlderOrNewerClientVersionIsAnsweredWithTheServersOwn() async throws {
        let response = await server.respond(to: rpc("initialize", id: 0, params: ["protocolVersion": "2024-11-05"], key: key))
        #expect(try body(response)["result"]?["protocolVersion"] == "2025-11-25")
    }

    @Test func aNotificationOrAClientsResponseIsAcceptedWithNoBody() async {
        for request in [rpc("notifications/initialized", id: nil, key: key),
                        HTTPRequest(method: "POST", path: "/mcp", headers: ["Authorization": "Bearer \(key)"],
                                    body: Data(#"{"jsonrpc":"2.0","id":7,"result":{}}"#.utf8))] {
            let response = await server.respond(to: request)
            #expect(response.status == 202)
            #expect(response.body.isEmpty)
        }
    }

    @Test func getAndDeleteAreNotAllowedAndOtherPathsAreNotFound() async {
        let auth = ["Authorization": "Bearer \(key)"]
        for method in ["GET", "DELETE"] {
            let response = await server.respond(to: HTTPRequest(method: method, path: "/mcp", headers: auth))
            #expect(response.status == 405)
            #expect(response.headers["Allow"] == "POST")
        }
        var other = rpc("ping", key: key)
        other.path = "/other"
        #expect(await server.respond(to: other).status == 404)
    }

    /// Claude Code asks `server/discover` first, with version 2026-07-28. An empty 400 sent
    /// it on to `initialize` on 2026-12-10 (docs/plan.md, "T23'ün sonucu").
    @Test func aProtocolVersionHeaderTheServerDoesNotSpeakIsAnEmpty400() async throws {
        for version in ["2026-07-28", "2025-06-18"] {
            let response = await server.respond(to: rpc("server/discover", key: key, headers: ["MCP-Protocol-Version": version]))
            #expect(response.status == 400)
            #expect(response.body.isEmpty)
        }
        let spoken = await server.respond(to: rpc("ping", key: key, headers: ["MCP-Protocol-Version": "2025-11-25"]))
        #expect(try body(spoken) == ["jsonrpc": "2.0", "id": 1, "result": [:]])
    }

    @Test func unreadableJSONIsAParseErrorAndABatchIsAnInvalidRequest() async throws {
        let cases: [(String, Int)] = [("{not json", -32700), (#"[{"jsonrpc":"2.0","id":1,"method":"ping"}]"#, -32600)]
        for (text, code) in cases {
            let request = HTTPRequest(method: "POST", path: "/mcp", headers: ["Authorization": "Bearer \(key)"], body: Data(text.utf8))
            let response = await server.respond(to: request)
            #expect(response.status == 400)
            #expect(try body(response)["error"]?["code"] == .int(code))
            #expect(try body(response)["id"] == .null)
        }
    }

    @Test func anUnknownMethodIsMethodNotFoundAndAnUnknownToolIsInvalidParams() async throws {
        let method = await server.respond(to: rpc("resources/list", id: "r", key: key))
        #expect(try body(method) == ["jsonrpc": "2.0", "id": "r", "error": ["code": -32601, "message": "Method not found"]])
        let tool = await server.respond(to: call("ping", ["text": "hello"], key: key))
        #expect(try body(tool) == ["jsonrpc": "2.0", "id": 1, "error": ["code": -32602, "message": "Unknown tool: ping"]])
    }

    @Test func theToolListNamesTheMapToolsAndTheGuideWithObjectSchemas() async throws {
        let response = await server.respond(to: rpc("tools/list", key: key))
        guard case .array(let tools)? = try body(response)["result"]?["tools"] else {
            Issue.record("no tool list")
            return
        }
        #expect(tools.map { $0["name"] } == ["read_map", "change_map", "read_guide"])
        for tool in tools {
            #expect(tool["inputSchema"]?["type"] == "object")
            #expect(tool["description"]?.string?.isEmpty == false)
        }
        #expect(tools.last?["inputSchema"]?["properties"]?["mapType"]?["enum"] == ["subject", "source summary"])
    }

    @Test func readGuideGivesTheGuideAfterTheCoreWithOneMapTypeOrAll() async throws {
        let one = try toolResult(await server.respond(to: call("read_guide", ["mapType": "source summary"], key: key)))
        #expect(one == ("## Process\n\nSteps.\n\n## Map types\n\nPick one.\n\n### Source summary\n\nClaims.\n\n## Checklist\n\n1. Done.", false))
        let all = try toolResult(await server.respond(to: call("read_guide", [:], key: key)))
        #expect(all.isError == false)
        #expect(all.text.contains("### Subject\n\nAngles.\n\n### Source summary"))
    }

    @Test func readGuideRefusesAMapTypeItDoesNotHaveAndAnUnknownArgument() async throws {
        let unknownType = "\"mapType\" must be one of \"subject\", \"source summary\"."
        let cases: [(JSON, String)] = [
            (["mapType": "decision"], unknownType),
            (["mapType": 3], unknownType),
            (["type": "subject"], "\"type\" is not an argument of read_guide."),
        ]
        for (arguments, message) in cases {
            let result = try toolResult(await server.respond(to: call("read_guide", arguments, key: key)))
            #expect(result == (message, true))
        }
    }

    @Test func readMapGivesTheOutlineWithTheUsersSelection() async throws {
        host.selection = [NodeID(value: 1)]
        let whole = try toolResult(await server.respond(to: call("read_map", [:], key: key)))
        #expect(whole.isError == false)
        #expect(whole.text == """
            Nodes:
            - 1 "Costs" (center, selected)
              - 2 "Rent" (link 3)

            Relationship links: none
            """)
        let under = try toolResult(await server.respond(to: call("read_map", ["under": 2], key: key)))
        #expect(under.text.hasPrefix("Nodes:\n- 2 \"Rent\"\n"))
        let asText = try toolResult(await server.respond(to: call("read_map", ["under": "2"], key: key)))
        #expect(asText.text == under.text)
    }

    @Test func readMapRefusesAnUnknownNodeAndAnUnknownArgument() async throws {
        let cases: [(JSON, String)] = [
            (["under": 99], "There is no node 99."),
            (["under": "rent"], "\"under\" must be a node id."),
            (["node": 1], "\"node\" is not an argument of read_map."),
            ("all", "The arguments of read_map must be an object."),
        ]
        for (arguments, message) in cases {
            let result = try toolResult(await server.respond(to: call("read_map", arguments, key: key)))
            #expect(result == (message, true))
        }
    }

    @Test func changeMapAppliesTheListAndNamesTheLabelledNodes() async throws {
        let changes: JSON = [
            ["change": "addNode", "under": 1, "title": "Food", "label": "food"],
            ["change": "addNode", "under": "food", "title": "Bread"],
        ]
        let result = try toolResult(await server.respond(to: call("change_map", ["changes": changes], key: key)))
        #expect(result == ("All 2 changes were applied. Labelled nodes: \"food\" is node 4.", false))
        #expect(host.stored.nodes[NodeID(value: 4)]?.title == "Food")
        #expect(host.stored.nodes[NodeID(value: 6)]?.title == "Bread")
        #expect(host.stored.structuralTargets(of: NodeID(value: 4)) == [NodeID(value: 6)])
        let one = try toolResult(await server.respond(to: call("change_map", ["changes": [["change": "setTitle", "node": 6, "title": "Rice"]]], key: key)))
        #expect(one == ("The change was applied.", false))
    }

    @Test func aRefusedOrUnreadableListChangesNothingAndSaysWhy() async throws {
        let before = host.stored
        let cases: [(JSON, String)] = [
            (["changes": [["change": "setTitle", "node": 1, "title": "A"], ["change": "setTitle", "node": 99, "title": "B"]]],
             "Change 2 was refused: There is no node 99. Nothing was changed. Read the map again before trying again."),
            (["changes": [["change": "setTitle", "node": 1, "title": "A"], ["change": "addNode", "title": "B"]]],
             "Change 2 could not be read: \"under\" is missing. Nothing was changed."),
            (["changes": "add a node"], "The changes could not be read: \"changes\" must be a list of changes. Nothing was changed."),
            (["changes": [], "dryRun": true], "\"dryRun\" is not an argument of change_map."),
        ]
        for (arguments, message) in cases {
            let result = try toolResult(await server.respond(to: call("change_map", arguments, key: key)))
            #expect(result == (message, true))
        }
        #expect(host.stored == before)
    }

    @Test func aChangeWaitsWhileTheUserEdits() async throws {
        server.editWaitLimit = .seconds(5)
        host.isUserEditing = true
        let host = host
        let clock = SteppingClock { now in
            if now.offset >= .milliseconds(200) {
                host.isUserEditing = false
            }
        }
        server.clock = clock
        let result = try toolResult(await server.respond(to: call("change_map", ["changes": [["change": "setTitle", "node": 1, "title": "Spend"]]], key: key)))
        #expect(result.isError == false)
        #expect(clock.now.offset >= .milliseconds(200))
        #expect(host.stored.nodes[NodeID(value: 1)]?.title == "Spend")
    }

    /// The server waits as long as it is told to, not as long as its default `editWaitLimit`.
    @Test func aChangeIsRefusedWhenTheUserIsStillEditingAtTheLimit() async throws {
        server.editWaitLimit = .milliseconds(150)
        let clock = SteppingClock()
        server.clock = clock
        host.isUserEditing = true
        let before = host.stored
        let result = try toolResult(await server.respond(to: call("change_map", ["changes": [["change": "setTitle", "node": 1, "title": "Spend"]]], key: key)))
        let waited = clock.now.offset
        #expect(waited >= .milliseconds(150))
        #expect(waited < .seconds(1))
        #expect(result == ("The user is editing the map. Nothing was changed. Try again in a moment.", true))
        #expect(host.applies == 0)
        #expect(host.stored == before)
        let read = try toolResult(await server.respond(to: call("read_map", [:], key: key)))
        #expect(read.isError == false)
    }

    @Test func aKeyReachesOnlyTheMapItWasGivenFor() async throws {
        let other = FakeHost(costsMap(center: "Trips"))
        let otherKey = server.register(other)
        #expect(otherKey != key)
        let read = try toolResult(await server.respond(to: call("read_map", [:], key: otherKey)))
        #expect(read.text.contains("\"Trips\""))
        #expect(!read.text.contains("\"Costs\""))
        _ = await server.respond(to: call("change_map", ["changes": [["change": "setTitle", "node": 1, "title": "Spend"]]], key: otherKey))
        #expect(other.stored.nodes[NodeID(value: 1)]?.title == "Spend")
        #expect(host.stored.nodes[NodeID(value: 1)]?.title == "Costs")
        #expect(host.reads == 0)
        #expect(host.applies == 0)
    }

    @Test func aKeyIsSixtyFourHexDigitsAndNeverRepeats() {
        let keys = (0..<200).map { _ in server.register(host) }
        #expect(Set(keys).count == keys.count)
        #expect(keys.allSatisfy { $0.count == 64 && $0.allSatisfy(\.isHexDigit) })
    }

    @Test func aClosedWindowsKeyIsRefused() async {
        var gone: FakeHost? = FakeHost(costsMap())
        let goneKey = server.register(gone!)
        gone = nil
        #expect(await server.respond(to: call("read_map", [:], key: goneKey)).status == 401)
    }
}

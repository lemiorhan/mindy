import Foundation
import Testing
@testable import MindyCore

private let claudeCommand = ProcessInfo.processInfo.environment["MINDY_CLAUDE_COMMAND"]

private let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

/// Takes Claude's changes into undo steps as the app does while the map is not saved:
/// `ClaudeRequests` decides whether a change opens a step, and a change that leaves the map
/// as it was takes none.
@MainActor
private final class StepCountingHost: MapHost {
    private(set) var map = MindMap()
    let selection: Set<NodeID> = []
    let linkSelection: Set<LinkID> = []
    let isUserEditing = false
    private(set) var steps = 0
    private(set) var hooks: [ClaudeHook] = []
    private var requests = ClaudeRequests()
    private var measurer = NodeMeasurer()

    func apply(_ changes: [MapChange]) throws(MapChangeRejection) -> [String: NodeID] {
        let before = map
        let labels = try map.apply(changes, measurer: &measurer)
        if map != before, requests.claudeChanges() {
            steps += 1
        }
        return labels
    }

    func claudeHook(_ hook: ClaudeHook) {
        hooks.append(hook)
        switch hook {
        case .sessionStarted: break
        case .requestStarted: requests.requestStarted()
        case .requestEnded: requests.requestEnded()
        }
    }
}

/// Runs a command line with /bin/sh in `folder`, and gives its output.
private func run(_ script: String, in folder: URL, environment: [String: String]) throws -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(filePath: "/bin/sh")
    process.arguments = ["-c", script]
    process.currentDirectoryURL = folder
    process.environment = environment
    let stdout = Pipe()
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = stdout
    try process.run()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: output, as: UTF8.self))
}

/// Dollars per million tokens, from the `claude-api` skill's model table (cached
/// 2026-11-03). A cache write costs 1.25 × input when it lasts five minutes and 2 × input
/// when it lasts an hour.
private let prices: [String: (input: Double, output: Double, cacheRead: Double)] = [
    "claude-opus-5-5": (4, 20, 0.2),
    "claude-fable-5-2": (8, 40, 0.2),
]

/// One model call while Claude Code answers. An answer that asks the advisor holds
/// several: Claude's own calls and the advisor's.
private struct ModelCall {
    var answer: Int
    var model: String
    var isAdvisor: Bool
    var tools: [String]
    var input: Int
    var cacheWrite5m: Int
    var cacheWrite1h: Int
    var cacheRead: Int
    var output: Int

    /// Nil for a model `prices` does not list.
    var dollars: Double? {
        guard let price = prices[model] else { return nil }
        let perMillion = Double(input) * price.input + Double(cacheWrite5m) * price.input * 1.25
            + Double(cacheWrite1h) * price.input * 2 + Double(cacheRead) * price.cacheRead
            + Double(output) * price.output
        return perMillion / 1_000_000
    }
}

/// The model calls in Claude Code's `stream-json` output. Claude Code repeats an answer
/// once for each of its content blocks, each time with the answer's whole usage.
private func modelCalls(in events: [JSON]) -> [ModelCall] {
    var ids: [String] = []
    var answers: [String: (model: String, usage: JSON, tools: [String])] = [:]
    for event in events where event["type"] == "assistant" {
        guard let message = event["message"], let id = message["id"]?.string,
              let model = message["model"]?.string, let usage = message["usage"] else { continue }
        if answers[id] == nil {
            ids.append(id)
            answers[id] = (model, usage, [])
        }
        answers[id]?.tools += (message["content"]?.arrayItems ?? [])
            .filter { $0["type"] == "tool_use" }.compactMap { $0["name"]?.string }
    }
    return ids.enumerated().flatMap { index, id in
        let answer = answers[id]!
        let iterations = answer.usage["iterations"]?.arrayItems ?? []
        return iterations.enumerated().map { place, call in
            let written = call["cache_creation"]
            return ModelCall(
                answer: index + 1, model: call["model"]?.string ?? answer.model,
                isAdvisor: call["type"] == "advisor_message",
                tools: place == iterations.count - 1 ? answer.tools : [],
                input: call["input_tokens"]?.int ?? 0,
                cacheWrite5m: written?["ephemeral_5m_input_tokens"]?.int ?? 0,
                cacheWrite1h: written?["ephemeral_1h_input_tokens"]?.int ?? 0,
                cacheRead: call["cache_read_input_tokens"]?.int ?? 0,
                output: call["output_tokens"]?.int ?? 0)
        }
    }
}

/// Writes the request's `stream-json` output and a table of its model calls to a folder
/// under `root` named by the time. The table ends with each model's sum next to what Claude
/// Code itself charged, so a price out of date in `prices` shows there.
private func writeCostLog(of output: String, events: [JSON], under root: URL) throws -> (folder: URL, table: String) {
    let time = Date().formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
    let folder = root.appending(path: time)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(output.utf8).write(to: folder.appending(path: "stream.jsonl"))
    func usd(_ value: Double?) -> String { value.map { String(format: "%.6f", $0) } ?? "unknown" }

    let calls = modelCalls(in: events)
    var rows = ["answer\tmodel\tcall\ttools\tinput\tcache_write_5m\tcache_write_1h\tcache_read\toutput\tusd"]
    for call in calls {
        let fields: [String] = [
            "\(call.answer)", call.model, call.isAdvisor ? "advisor" : "claude", call.tools.joined(separator: ","),
            "\(call.input)", "\(call.cacheWrite5m)", "\(call.cacheWrite1h)", "\(call.cacheRead)", "\(call.output)",
            usd(call.dollars),
        ]
        rows.append(fields.joined(separator: "\t"))
    }
    let charged = events.last { $0["type"] == "result" }
    let models = Set(calls.map(\.model)).sorted()
    for model in models {
        let own = calls.filter { $0.model == model }.map(\.dollars)
        let sum = own.contains(nil) ? nil : own.compactMap { $0 }.reduce(0, +)
        rows.append("total\t\(model)\tcomputed\t\t\t\t\t\t\t\(usd(sum))")
        rows.append("total\t\(model)\tClaude Code\t\t\t\t\t\t\t\(usd(charged?["modelUsage"]?[model]?["costUSD"]?.number))")
    }
    rows.append("total\tall\tClaude Code\t\t\t\t\t\t\t\(usd(charged?["total_cost_usd"]?.number))")
    let table = rows.joined(separator: "\n") + "\n"
    try table.write(to: folder.appending(path: "costs.tsv"), atomically: true, encoding: .utf8)
    return (folder, table)
}

private extension JSON {
    var number: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value
        default: nil
        }
    }
}

/// Claude Code with Mindy's files, as the terminal panel starts it, but with `-p`: one
/// request, then it exits. It costs what the request costs, up to `--max-budget-usd`.
/// `--strict-mcp-config` keeps the user's other MCP servers away from the request, and
/// `--no-session-persistence` keeps its transcript out of the user's Claude Code folder.
@Suite("Real Claude", .serialized)
struct RealClaudeTests {
    /// Answers the questions Claude asks before it creates a map (`Mindy/MapGuide.md`,
    /// Core 1), since `-p` cannot ask them.
    static let request = """
        Create a map. Focus question: "What does a family's weekly meal plan cover?" Reader: a parent who \
        plans the family's meals. Map type: subject. Build the whole map now; do not ask me anything.
        """

    @MainActor
    @Test(.enabled(if: claudeCommand != nil, "Set MINDY_CLAUDE_COMMAND to the command that starts Claude Code"),
          .timeLimit(.minutes(10)))
    func claudeBuildsAMapWithACenterAndStructuralLinksInOneUndoStep() async throws {
        let guide = MapGuide(markdown: try String(contentsOf: repository.appending(path: "Mindy/MapGuide.md"), encoding: .utf8))
        let server = MCPServer(version: "test", guide: guide)
        let host = StepCountingHost()
        let key = server.register(host)
        let port = try await server.start()
        defer { server.stop() }

        let folder = FileManager.default.temporaryDirectory.appending(path: "real-claude-\(UUID().uuidString)")
        let empty = folder.appending(path: "empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = UUID().uuidString.lowercased()
        let launch = ClaudeLaunch(command: try #require(claudeCommand), port: port, key: key, session: .new(id: session))
        var environment = TerminalShell.environment(inheriting: ProcessInfo.processInfo.environment)
        for file in launch.files(prompt: guide.prompt(userRules: nil)) {
            let url = folder.appending(path: file.name)
            try file.contents.write(to: url)
            environment[file.variable] = url.path
        }
        environment["MINDY_REQUEST"] = Self.request
        let script = launch.commandLine
            + " --strict-mcp-config --no-session-persistence --max-budget-usd 10 --output-format stream-json --verbose -p \"$MINDY_REQUEST\""

        let result = try await Task.detached { try run(script, in: empty, environment: environment) }.value
        let messages = result.output.split(separator: "\n").compactMap { try? JSON(data: Data($0.utf8)) }
        let tools = messages.flatMap { $0["message"]?["content"]?.arrayItems ?? [] }
            .filter { $0["type"] == "tool_use" }.compactMap { $0["name"]?.string }
        let outcome = messages.last { $0["type"] == "result" }
        let log = try writeCostLog(of: result.output, events: messages, under: repository.appending(path: ".build/real-claude"))
        print("Real Claude: status \(result.status), tools \(tools), log \(log.folder.path)\n\(log.table)")
        #expect(!modelCalls(in: messages).isEmpty, "stream-json carried no usage the log can read")
        #expect(!log.table.contains("unknown"), "a call or a total in the log has no dollars")

        #expect(result.status == 0)
        #expect(outcome?["is_error"] == false)
        #expect(tools.contains("mcp__mindy__read_guide"))
        guard case .sessionStarted(let started)? = host.hooks.first else {
            Issue.record("No SessionStart came first: \(host.hooks)")
            return
        }
        #expect(started.id == session)
        #expect(host.hooks.dropFirst() == [.requestStarted, .requestEnded])
        #expect(host.map.nodes.values.filter(\.isCenter).count == 1)
        #expect(host.map.links.contains { $0.isStructural })
        #expect(host.steps == 1)
    }
}

/// The first real run (2026-12-11), its usage without its content. The expected dollars for
/// each model are what Claude Code charged for that run, not computed here.
@Suite("Claude cost log")
struct ClaudeCostLogTests {
    static func call(_ input: Int, _ output: Int, read: Int, write5m: Int = 0, write1h: Int = 0) -> JSON {
        ["type": "message", "input_tokens": .int(input), "output_tokens": .int(output),
         "cache_read_input_tokens": .int(read), "cache_creation_input_tokens": .int(write5m + write1h),
         "cache_creation": ["ephemeral_5m_input_tokens": .int(write5m), "ephemeral_1h_input_tokens": .int(write1h)]]
    }

    static func answer(_ id: String, _ block: JSON, _ calls: [JSON]) -> JSON {
        ["type": "assistant",
         "message": ["id": .string(id), "model": "claude-opus-5-5", "content": [block], "usage": ["iterations": .array(calls)]]]
    }

    static func tool(_ name: String) -> JSON { ["type": "tool_use", "name": .string(name)] }

    static let firstRun: [JSON] = {
        let first = [call(2, 105, read: 12387, write1h: 27437)]
        let second = [call(2, 90, read: 39824, write1h: 3660)]
        let advisor: JSON = [
            "type": "advisor_message", "model": "claude-fable-5-2", "input_tokens": 52182, "output_tokens": 2474,
            "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0,
            "cache_creation": ["ephemeral_5m_input_tokens": 0, "ephemeral_1h_input_tokens": 0],
        ]
        let third = [call(2, 4306, read: 43484, write1h: 2811), advisor, call(2, 4793, read: 46295, write5m: 5385)]
        return [
            answer("msg_1", ["type": "thinking"], first),
            answer("msg_1", tool("ToolSearch"), first),
            ["type": "user"],
            answer("msg_2", tool("mcp__mindy__read_guide"), second),
            answer("msg_2", tool("mcp__mindy__read_map"), second),
            answer("msg_3", ["type": "thinking"], third),
            answer("msg_3", ["type": "server_tool_use", "name": "advisor"], third),
            answer("msg_3", tool("mcp__mindy__change_map"), third),
            ["type": "result", "total_cost_usd": .double(1.028915),
             "modelUsage": ["claude-opus-5-5": ["costUSD": .double(0.512499)], "claude-fable-5-2": ["costUSD": .double(0.516416)]]],
        ]
    }()

    @Test func eachModelCallIsARowAndEachModelsSumIsWhatClaudeCodeCharged() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "cost-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let log = try writeCostLog(of: "the stream\n", events: Self.firstRun, under: root)
        let expected = """
            answer\tmodel\tcall\ttools\tinput\tcache_write_5m\tcache_write_1h\tcache_read\toutput\tusd
            1\tclaude-opus-5-5\tclaude\tToolSearch\t2\t0\t27437\t12387\t105\t0.224081
            2\tclaude-opus-5-5\tclaude\tmcp__mindy__read_guide,mcp__mindy__read_map\t2\t0\t3660\t39824\t90\t0.039053
            3\tclaude-opus-5-5\tclaude\t\t2\t0\t2811\t43484\t4306\t0.117313
            3\tclaude-fable-5-2\tadvisor\t\t52182\t0\t0\t0\t2474\t0.516416
            3\tclaude-opus-5-5\tclaude\tmcp__mindy__change_map\t2\t5385\t0\t46295\t4793\t0.132052
            total\tclaude-fable-5-2\tcomputed\t\t\t\t\t\t\t0.516416
            total\tclaude-fable-5-2\tClaude Code\t\t\t\t\t\t\t0.516416
            total\tclaude-opus-5-5\tcomputed\t\t\t\t\t\t\t0.512499
            total\tclaude-opus-5-5\tClaude Code\t\t\t\t\t\t\t0.512499
            total\tall\tClaude Code\t\t\t\t\t\t\t1.028915

            """
        #expect(log.table == expected)
        #expect(try String(contentsOf: log.folder.appending(path: "costs.tsv"), encoding: .utf8) == expected)
        #expect(try String(contentsOf: log.folder.appending(path: "stream.jsonl"), encoding: .utf8) == "the stream\n")
    }

    @Test func aModelWithoutAPriceIsUnknownRatherThanFree() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "cost-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let other: JSON = ["type": "assistant", "message": [
            "id": "msg_1", "model": "claude-other", "content": [],
            "usage": ["iterations": [Self.call(10, 10, read: 0)]],
        ]]
        let table = try writeCostLog(of: "", events: [other], under: root).table
        #expect(table.contains("1\tclaude-other\tclaude\t\t10\t0\t0\t0\t10\tunknown\n"))
        #expect(table.contains("total\tclaude-other\tcomputed\t\t\t\t\t\t\tunknown\n"))
    }
}

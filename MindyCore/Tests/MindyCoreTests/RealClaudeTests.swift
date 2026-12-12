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

/// One model's tokens over the whole request, from the `modelUsage` of Claude Code's
/// `result` event. `stream-json` has no right usage for each model call: an answer carries
/// the usage its stream started with, and its output tokens stop there.
private struct ModelUsage {
    var model: String
    var input: Int
    var cacheWrite5m: Int
    var cacheWrite1h: Int
    var cacheRead: Int
    var output: Int
    var charged: Double?

    /// Nil for a model `prices` does not list.
    var dollars: Double? {
        guard let price = prices[model] else { return nil }
        let perMillion = Double(input) * price.input + Double(cacheWrite5m) * price.input * 1.25
            + Double(cacheWrite1h) * price.input * 2 + Double(cacheRead) * price.cacheRead
            + Double(output) * price.output
        return perMillion / 1_000_000
    }
}

/// The five-minute writes are what the one-hour count leaves of all writes: on 2026-12-12
/// `cacheCreationEphemeral5mInputTokens` said 0 of 8,219 such writes, and Claude Code
/// charged them at the five-minute price.
private func modelUsages(in events: [JSON]) -> [ModelUsage] {
    guard case .object(let models)? = events.last(where: { $0["type"] == "result" })?["modelUsage"] else { return [] }
    return models.keys.sorted().map { model in
        let usage = models[model]!
        let written = usage["cacheCreationInputTokens"]?.int ?? 0
        let hour = usage["cacheCreationEphemeral1hInputTokens"]?.int ?? 0
        return ModelUsage(
            model: model, input: usage["inputTokens"]?.int ?? 0, cacheWrite5m: written - hour, cacheWrite1h: hour,
            cacheRead: usage["cacheReadInputTokens"]?.int ?? 0, output: usage["outputTokens"]?.int ?? 0,
            charged: usage["costUSD"]?.number)
    }
}

/// Writes the request's `stream-json` output and a table of each model's tokens to a folder
/// under `root` named by the time. Each row puts the dollars `prices` gives next to what
/// Claude Code charged, so a price out of date shows there.
private func writeCostLog(of output: String, events: [JSON], under root: URL) throws -> (folder: URL, table: String) {
    let time = Date().formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
    let folder = root.appending(path: time)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(output.utf8).write(to: folder.appending(path: "stream.jsonl"))
    func usd(_ value: Double?) -> String { value.map { String(format: "%.6f", $0) } ?? "unknown" }

    var rows = ["model\tinput\tcache_write_5m\tcache_write_1h\tcache_read\toutput\tusd\tclaude_code_usd"]
    for usage in modelUsages(in: events) {
        let fields: [String] = [
            usage.model, "\(usage.input)", "\(usage.cacheWrite5m)", "\(usage.cacheWrite1h)", "\(usage.cacheRead)",
            "\(usage.output)", usd(usage.dollars), usd(usage.charged),
        ]
        rows.append(fields.joined(separator: "\t"))
    }
    let result = events.last { $0["type"] == "result" }
    rows.append("all\t\t\t\t\t\t\t\(usd(result?["total_cost_usd"]?.number))")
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
        #expect(!modelUsages(in: messages).isEmpty, "the result carried no modelUsage the log can read")
        #expect(!log.table.contains("unknown"), "a model or the total in the log has no dollars")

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

/// The real run of 2026-12-12, its usage without its content. The dollars expected for each
/// model are what Claude Code charged for that run, not computed here.
@Suite("Claude cost log")
struct ClaudeCostLogTests {
    static let run: [JSON] = [
        ["type": "assistant", "message": [
            "id": "msg_1", "model": "claude-opus-5-5", "content": [["type": "tool_use", "name": "ToolSearch"]],
            "usage": ["input_tokens": 2, "output_tokens": 5, "cache_read_input_tokens": 12399, "cache_creation_input_tokens": 26334],
        ]],
        ["type": "result", "total_cost_usd": .double(1.8133962), "modelUsage": [
            "claude-opus-5-5": [
                "inputTokens": 14, "outputTokens": 12117, "cacheReadInputTokens": 300646, "cacheCreationInputTokens": 54900,
                "cacheCreationEphemeral5mInputTokens": 0, "cacheCreationEphemeral1hInputTokens": 46681,
                "costUSD": .double(0.7170681999999999),
            ],
            "claude-fable-5-2": [
                "inputTokens": 99411, "outputTokens": 7526, "cacheReadInputTokens": 0, "cacheCreationInputTokens": 0,
                "cacheCreationEphemeral5mInputTokens": 0, "cacheCreationEphemeral1hInputTokens": 0,
                "costUSD": .double(1.096328),
            ],
        ]],
    ]

    @Test func eachModelIsARowAndCostsWhatClaudeCodeCharged() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "cost-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let log = try writeCostLog(of: "the stream\n", events: Self.run, under: root)
        let expected = """
            model\tinput\tcache_write_5m\tcache_write_1h\tcache_read\toutput\tusd\tclaude_code_usd
            claude-fable-5-2\t99411\t0\t0\t0\t7526\t1.096328\t1.096328
            claude-opus-5-5\t14\t8219\t46681\t300646\t12117\t0.717068\t0.717068
            all\t\t\t\t\t\t\t1.813396

            """
        #expect(log.table == expected)
        #expect(try String(contentsOf: log.folder.appending(path: "costs.tsv"), encoding: .utf8) == expected)
        #expect(try String(contentsOf: log.folder.appending(path: "stream.jsonl"), encoding: .utf8) == "the stream\n")
    }

    @Test func aModelWithoutAPriceIsUnknownRatherThanFree() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "cost-log-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let other: JSON = ["type": "result", "modelUsage": ["claude-other": ["inputTokens": 10, "outputTokens": 10]]]
        let table = try writeCostLog(of: "", events: [other], under: root).table
        #expect(table.contains("claude-other\t10\t0\t0\t0\t10\tunknown\tunknown\n"))
    }
}

import Foundation
import Testing
@testable import MindyCore

private let launch = ClaudeLaunch(command: "claude", port: 52817, key: "k3y", session: .new(id: "0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b"))

private let hookCommand = #"/usr/bin/curl -s -o /dev/null --max-time 2 -H @"$MINDY_HOOK_HEADERS" "#
    + "--data-binary @- http://127.0.0.1:52817/hooks 2>/dev/null || true"

/// Runs a command line as /bin/sh would, with the input on stdin.
private func run(_ script: String, input: String = "", environment: [String: String] = [:]) throws -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(filePath: "/bin/sh")
    process.arguments = ["-c", script]
    process.environment = environment.merging(["PATH": "/usr/bin:/bin"]) { mine, _ in mine }
    let stdin = Pipe(), stdout = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = stdout
    // A command that ends before the input is written would end the whole test run with
    // SIGPIPE. Without the signal on this pipe, the write fails and the test goes on.
    _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
    try process.run()
    try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
    try stdin.fileHandleForWriting.close()
    let output = stdout.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: output, as: UTF8.self))
}

@Suite("Starting Claude Code")
struct ClaudeLaunchTests {
    @Test func claudeReachesTheServerOnIPv4WithTheMapsKey() throws {
        #expect(try JSON(data: launch.mcpConfig) == [
            "mcpServers": [
                "mindy": ["type": "http", "url": "http://127.0.0.1:52817/mcp", "headers": ["Authorization": "Bearer k3y"]],
            ],
        ])
    }

    /// Every variable the command line and the hook command read has a file of its own.
    @Test func everyVariableTheCommandsReadHasAFile() throws {
        let files = launch.files(prompt: "Ask first.")
        let commands = launch.commandLine + launch.hookCommand
        let named = try NSRegularExpression(pattern: #"\$(MINDY_[A-Z_]+)"#)
            .matches(in: commands, range: NSRange(commands.startIndex..., in: commands))
            .map { String(commands[Range($0.range(at: 1), in: commands)!]) }
        #expect(Set(named) == ["MINDY_MCP_CONFIG", "MINDY_SETTINGS", "MINDY_PROMPT", "MINDY_HOOK_HEADERS"])
        #expect(Set(files.map(\.variable)) == Set(named))
        #expect(Set(files.map(\.name)).count == files.count)
        #expect(files.first { $0.variable == "MINDY_PROMPT" }?.contents == Data("Ask first.".utf8))
        #expect(files.first { $0.variable == "MINDY_HOOK_HEADERS" }?.contents == launch.hookHeaders)
        #expect(files.first { $0.variable == "MINDY_MCP_CONFIG" }?.contents == launch.mcpConfig)
        #expect(files.first { $0.variable == "MINDY_SETTINGS" }?.contents == launch.settings)
    }

    /// Another user of the Mac can read a running command's arguments with `ps`.
    @Test func theKeyReachesTheHookCommandInAFileNotInItsArguments() {
        #expect(String(decoding: launch.hookHeaders, as: UTF8.self) == "Authorization: Bearer k3y\nContent-Type: application/json\n")
        #expect(!launch.hookCommand.contains("k3y"))
    }

    @Test func fourHooksPostToTheServerAndMindysToolsNeedNoPermission() throws {
        let hook: JSON = [["hooks": [["type": "command", "command": .string(hookCommand), "timeout": 5]]]]
        #expect(try JSON(data: launch.settings) == [
            "hooks": ["SessionStart": hook, "UserPromptSubmit": hook, "Stop": hook, "Interrupt": hook],
            "permissions": ["allow": ["mcp__mindy__*"]],
        ])
    }

    /// Each argument on its own line, so the test sees how the shell split them.
    private static let printArguments = "printf '%s\\n'"

    @Test func theCommandGetsTheFilesFromTheEnvironmentAndTheSessionThenTheShellTakesOver() throws {
        var launch = launch
        launch.command = Self.printArguments
        let environment = [
            "MINDY_MCP_CONFIG": "/tmp/a b/mcp.json", "MINDY_SETTINGS": "/tmp/a b/settings.json", "MINDY_PROMPT": "/tmp/a b/prompt.md",
        ]
        let arguments = launch.shellArguments(shell: "/bin/echo")
        #expect(arguments.prefix(2) == ["-i", "-c"])
        let result = try run(arguments[2], environment: environment)
        #expect(result.output.split(separator: "\n") == [
            "--mcp-config", "/tmp/a b/mcp.json", "--settings", "/tmp/a b/settings.json",
            "--append-system-prompt-file", "/tmp/a b/prompt.md", "--session-id", "0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b",
            "-l -i",
        ])

        launch.session = .resume(id: "5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60")
        let resumed = try run(launch.shellArguments(shell: "/bin/echo")[2], environment: environment)
        #expect(resumed.output.split(separator: "\n").dropFirst(6).prefix(2) == ["--resume", "5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60"])
    }

    @Test func theSessionIsResumedOnlyWhileItsTranscriptIsThere() {
        let known = ClaudeSession(id: "5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60", transcript: "/t/5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60.jsonl")
        #expect(ClaudeLaunch.session(continuing: known) { $0 == "/t/5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60.jsonl" } == .resume(id: "5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60"))
        guard case .new(let id) = ClaudeLaunch.session(continuing: known, transcriptExists: { _ in false }) else {
            Issue.record("A session whose transcript is gone was resumed")
            return
        }
        #expect(id != "5d2e8a10-3c4b-4f6e-9d7a-1b2c3d4e5f60")
        #expect(UUID(uuidString: id) != nil)
        guard case .new(let first) = ClaudeLaunch.session(continuing: nil, transcriptExists: { _ in true }),
              case .new(let second) = ClaudeLaunch.session(continuing: nil, transcriptExists: { _ in true }) else {
            Issue.record("A map with no session resumed one")
            return
        }
        #expect(first != second)
    }

    /// Sessions.json is the user's file, but what is in it reaches a shell.
    @Test func aSessionWhoseIdIsNotAUUIDIsNotResumed() {
        let known = ClaudeSession(id: "x;touch /tmp/p", transcript: "/etc/hosts")
        guard case .new = ClaudeLaunch.session(continuing: known, transcriptExists: { _ in true }) else {
            Issue.record("A session id that is not a UUID was resumed")
            return
        }
    }

    @MainActor
    @Test func theHookCommandPostsTheHooksInputToTheMapsWindow() async throws {
        let server = MCPServer(version: "test", guide: sampleGuide)
        let host = FakeHost(costsMap())
        let key = server.register(host)
        let port = try await server.start()
        defer { server.stop() }
        let launch = ClaudeLaunch(command: "claude", port: port, key: key, session: .new(id: "x"))
        let headers = FileManager.default.temporaryDirectory.appending(path: "hook headers \(UUID().uuidString)")
        try launch.hookHeaders.write(to: headers)
        defer { try? FileManager.default.removeItem(at: headers) }
        let command = launch.hookCommand
        let environment = ["MINDY_HOOK_HEADERS": headers.path]
        for input in [sessionStartInput, promptInput] {
            let result = try await Task.detached { try run(command, input: input, environment: environment) }.value
            #expect(result.status == 0)
            #expect(result.output.isEmpty)
        }
        #expect(host.hooks == [
            .sessionStarted(ClaudeSession(
                id: "0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b",
                transcript: "/Users/someone/.claude/projects/-Users-someone-Maps/0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b.jsonl")),
            .requestStarted,
        ])
    }

    /// Claude Code adds what a UserPromptSubmit hook prints to the conversation, and exit
    /// status 2 refuses the user's request (code.claude.com/docs/en/hooks, "Exit code output").
    @Test func theHookPrintsNothingAndSucceedsWhenNothingListens() throws {
        let headers = FileManager.default.temporaryDirectory.appending(path: "hook headers \(UUID().uuidString)")
        try launch.hookHeaders.write(to: headers)
        defer { try? FileManager.default.removeItem(at: headers) }
        let result = try run(launch.hookCommand, input: promptInput, environment: ["MINDY_HOOK_HEADERS": headers.path])
        #expect(result.status == 0)
        #expect(result.output.isEmpty)
    }

    /// More input than a pipe holds, to a command that ends without reading it: the
    /// write fails every time, and the test run goes on.
    @Test func runSurvivesACommandThatEndsWithoutReadingItsInput() throws {
        #expect(try run("exit 0", input: String(repeating: "x", count: 1 << 20)).status == 0)
    }
}

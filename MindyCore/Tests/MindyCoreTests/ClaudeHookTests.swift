import Foundation
import Testing
@testable import MindyCore

/// The input Claude Code gives a hook on stdin, which the hook command posts as it is.
func hookRequest(_ input: String, key: String, method: String = "POST") -> HTTPRequest {
    HTTPRequest(method: method, path: "/hooks", headers: ["Authorization": "Bearer \(key)", "Content-Type": "application/json"],
                body: Data(input.utf8))
}

let sessionStartInput = """
    {"session_id":"0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b",\
    "transcript_path":"/Users/someone/.claude/projects/-Users-someone-Maps/0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b.jsonl",\
    "cwd":"/Users/someone/Maps","hook_event_name":"SessionStart","source":"startup"}
    """
let promptInput = """
    {"session_id":"0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b","transcript_path":"/t.jsonl","cwd":"/Users/someone/Maps",\
    "permission_mode":"default","hook_event_name":"UserPromptSubmit","prompt":"Add the costs of the move"}
    """
let stopInput = """
    {"session_id":"0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b","transcript_path":"/t.jsonl","cwd":"/Users/someone/Maps",\
    "permission_mode":"default","hook_event_name":"Stop","stop_hook_active":false}
    """
let interruptInput = """
    {"session_id":"0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b","transcript_path":"/t.jsonl","cwd":"/Users/someone/Maps",\
    "hook_event_name":"Interrupt","source":"user","reason":"stop","via":"terminal"}
    """

@MainActor
@Suite("Claude Code's hooks")
struct ClaudeHookTests {
    let server = MCPServer(version: "test", guide: sampleGuide)
    let host = FakeHost(costsMap())
    let key: String

    init() {
        key = server.register(host)
    }

    @Test func aSessionAndARequestsStartAndEndReachTheMapWithAnEmptyAnswer() async {
        for input in [sessionStartInput, promptInput, stopInput] {
            let response = await server.respond(to: hookRequest(input, key: key))
            #expect(response.status == 204)
            #expect(response.body.isEmpty)
        }
        #expect(host.hooks == [
            .sessionStarted(ClaudeSession(
                id: "0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b",
                transcript: "/Users/someone/.claude/projects/-Users-someone-Maps/0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b.jsonl")),
            .requestStarted,
            .requestEnded,
        ])
    }

    @Test func aHookReachesOnlyTheMapWhoseKeyItCarries() async {
        let other = FakeHost(costsMap())
        let otherKey = server.register(other)
        _ = await server.respond(to: hookRequest(promptInput, key: otherKey))
        #expect(other.hooks == [.requestStarted])
        #expect(host.hooks.isEmpty)
        #expect(await server.respond(to: hookRequest(promptInput, key: "wrong")).status == 401)
        #expect(host.hooks.isEmpty)
    }

    @Test func escEndsARequestWithInterruptInsteadOfStop() async {
        _ = await server.respond(to: hookRequest(promptInput, key: key))
        _ = await server.respond(to: hookRequest(interruptInput, key: key))
        #expect(host.hooks == [.requestStarted, .requestEnded])
    }

    /// The id goes into the shell's command line when the map resumes the session.
    @Test func aSessionWhoseIdIsNotAUUIDIsIgnored() async {
        let input = sessionStartInput.replacingOccurrences(of: #""session_id":"0b6f3c1e-8d7a-4f0e-9a51-2c4d6e8f1a3b""#,
                                                           with: #""session_id":"x;$(touch /tmp/p)""#)
        #expect(input != sessionStartInput)
        let response = await server.respond(to: hookRequest(input, key: key))
        #expect(response.status == 204)
        #expect(host.hooks.isEmpty)
    }

    @Test func anEventMindyDoesNotAskForIsAcceptedAndIgnored() async {
        let input = #"{"session_id":"s","transcript_path":"/t.jsonl","cwd":"/","hook_event_name":"PreToolUse","tool_name":"Bash"}"#
        let response = await server.respond(to: hookRequest(input, key: key))
        #expect(response.status == 204)
        #expect(host.hooks.isEmpty)
    }

    @Test func aBodyThatIsNotAJSONObjectIsRefusedAndGetIsNotAllowed() async {
        for input in ["", "SessionStart", "[]"] {
            #expect(await server.respond(to: hookRequest(input, key: key)).status == 400)
        }
        #expect(await server.respond(to: hookRequest(stopInput, key: key, method: "GET")).status == 405)
        #expect(host.hooks.isEmpty)
    }
}

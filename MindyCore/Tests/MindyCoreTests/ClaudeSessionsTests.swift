import Foundation
import Testing
import MindyCore

@Suite("Claude sessions of map files")
struct ClaudeSessionsTests {
    private let written = """
        {
          "sessions" : {
            "/Users/someone/Maps/Move.mindy" : {
              "id" : "5d2e",
              "transcript" : "/Users/someone/.claude/projects/-Users-someone-Maps/5d2e.jsonl"
            }
          },
          "version" : 1
        }
        """

    @Test func aMapFilesSessionIsWrittenByItsPath() throws {
        var sessions = ClaudeSessions()
        sessions["/Users/someone/Maps/Move.mindy"] = ClaudeSession(
            id: "5d2e", transcript: "/Users/someone/.claude/projects/-Users-someone-Maps/5d2e.jsonl")
        #expect(String(decoding: try sessions.data(), as: UTF8.self) == written)
    }

    @Test func aWrittenFileIsReadBack() throws {
        let sessions = try ClaudeSessions(data: Data(written.utf8))
        #expect(sessions["/Users/someone/Maps/Move.mindy"]?.id == "5d2e")
        #expect(sessions["/Users/someone/Maps/Move.mindy"]?.transcript == "/Users/someone/.claude/projects/-Users-someone-Maps/5d2e.jsonl")
        #expect(sessions["/Users/someone/Maps/Other.mindy"] == nil)
    }
}

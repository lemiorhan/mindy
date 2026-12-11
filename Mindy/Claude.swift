import AppKit
import MindyCore

/// Mindy's MCP server, the command that starts Claude Code, and the conversation each map
/// file continues (docs/kararlar.md, "Terminal paneli").
@MainActor
enum Claude {
    static let server = MCPServer(
        version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", guide: guide)
    /// The app is built with the guide in its resources.
    private static let guide = MapGuide(markdown: try! String(
        contentsOf: Bundle.main.url(forResource: "MapGuide", withExtension: "md")!, encoding: .utf8))
    private static var starting: Task<UInt16, any Error>?

    /// Opens the server the first time a terminal panel starts Claude.
    static func port() async throws -> UInt16 {
        if let starting {
            return try await starting.value
        }
        let task = Task { try await server.start() }
        starting = task
        do {
            return try await task.value
        } catch {
            starting = nil
            throw error
        }
    }

    static let commandKey = "ClaudeCommand"
    static let defaultCommand = "claude"
    static let setupPage = URL(string: "https://code.claude.com/docs/en/setup")!

    static var command: String {
        let command = UserDefaults.standard.string(forKey: commandKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return command.isEmpty ? defaultCommand : command
    }

    /// UI tests give their own file with `MindyMapRules`, so the user's rules stay out.
    private static let mapRulesURL = UserDefaults.standard.string(forKey: "MindyMapRules").map { URL(filePath: $0) }
        ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Mindy/MapRules.md")

    /// Read at every start, so a change to the user's rules reaches the next conversation.
    /// Most users have no rules file.
    static var prompt: String {
        guide.prompt(userRules: try? String(contentsOf: mapRulesURL, encoding: .utf8))
    }

    /// UI tests give their own file with `MindySessions`, so the user's is never touched.
    private static let sessionsURL = UserDefaults.standard.string(forKey: "MindySessions").map { URL(filePath: $0) }
        ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Mindy/Sessions.json")
    private static var sessions = (try? Data(contentsOf: sessionsURL)).flatMap { try? ClaudeSessions(data: $0) } ?? ClaudeSessions()

    static func session(of file: URL) -> ClaudeSession? {
        sessions[file.path]
    }

    /// A file that cannot be written costs only the conversation: the map starts a new one
    /// next time.
    static func remember(_ session: ClaudeSession, of file: URL) {
        guard sessions[file.path] != session else { return }
        sessions[file.path] = session
        try? FileManager.default.createDirectory(at: sessionsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? sessions.data().write(to: sessionsURL, options: .atomic)
    }
}

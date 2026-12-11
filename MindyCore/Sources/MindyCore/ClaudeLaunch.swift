import Foundation

/// How a terminal panel starts Claude Code with Mindy's server, hooks and permission
/// (docs/kararlar.md, "Terminal paneli").
public struct ClaudeLaunch: Sendable {
    public enum Session: Equatable, Sendable {
        case new(id: String)
        case resume(id: String)
    }

    /// The command from Settings. It is a shell word, so a function of the user's shell
    /// works too; Mindy's arguments go after it.
    public var command: String
    public var port: UInt16
    public var key: String
    public var session: Session

    public init(command: String, port: UInt16, key: String, session: Session) {
        self.command = command
        self.port = port
        self.key = key
        self.session = session
    }

    /// The environment variables that carry the files' paths to the command line.
    public static let mcpConfigVariable = "MINDY_MCP_CONFIG"
    public static let settingsVariable = "MINDY_SETTINGS"
    /// The guide's core and the user's rules (`MapGuide.prompt(userRules:)`). A resumed
    /// conversation keeps the ones it started with.
    public static let promptVariable = "MINDY_PROMPT"
    public static let hookHeadersVariable = "MINDY_HOOK_HEADERS"

    /// Resumes the conversation Claude Code started for this map while its transcript is
    /// still there. Claude Code deletes old ones (`cleanupPeriodDays`). The id goes into a
    /// command line, so only a UUID is resumed, as Claude Code's ids are.
    public static func session(continuing known: ClaudeSession?, transcriptExists: (String) -> Bool) -> Session {
        if let known, UUID(uuidString: known.id) != nil, transcriptExists(known.transcript) {
            return .resume(id: known.id)
        }
        return .new(id: UUID().uuidString.lowercased())
    }

    public var mcpConfig: Data {
        JSON.object([
            "mcpServers": [
                "mindy": [
                    "type": "http",
                    "url": .string("http://127.0.0.1:\(port)/mcp"),
                    "headers": ["Authorization": .string("Bearer \(key)")],
                ],
            ],
        ]).data()
    }

    public var settings: Data {
        let hook: JSON = [["hooks": [["type": "command", "command": .string(hookCommand), "timeout": 5]]]]
        return JSON.object([
            "hooks": ["SessionStart": hook, "UserPromptSubmit": hook, "Stop": hook, "Interrupt": hook],
            "permissions": ["allow": ["mcp__mindy__*"]],
        ]).data()
    }

    /// What the command line and the hook command read, each file under the environment
    /// variable that carries its path. `prompt` is `MapGuide.prompt(userRules:)`.
    public func files(prompt: String) -> [(variable: String, name: String, contents: Data)] {
        [
            (Self.mcpConfigVariable, "mcp.json", mcpConfig), (Self.settingsVariable, "settings.json", settings),
            (Self.promptVariable, "prompt.md", Data(prompt.utf8)), (Self.hookHeadersVariable, "hook-headers", hookHeaders),
        ]
    }

    /// The headers the hook command sends. They are in a file because another user of the
    /// Mac can read a command's arguments while it runs, and the key would be among them.
    public var hookHeaders: Data {
        Data("Authorization: Bearer \(key)\nContent-Type: application/json\n".utf8)
    }

    /// Posts the hook's input to the server. It prints nothing and always succeeds: what a
    /// UserPromptSubmit hook prints reaches Claude, and its exit status 2 would refuse the
    /// user's request.
    var hookCommand: String {
        "/usr/bin/curl -s -o /dev/null --max-time 2 -H @\"$\(Self.hookHeadersVariable)\" "
            + "--data-binary @- http://127.0.0.1:\(port)/hooks 2>/dev/null || true"
    }

    public var commandLine: String {
        let session = switch session {
        case .new(let id): "--session-id \(id)"
        case .resume(let id): "--resume \(id)"
        }
        return "\(command) --mcp-config \"$\(Self.mcpConfigVariable)\" --settings \"$\(Self.settingsVariable)\" "
            + "--append-system-prompt-file \"$\(Self.promptVariable)\" \(session)"
    }

    /// Runs Claude as the shell's first job, then becomes the user's shell (`exec` keeps
    /// the pid the panel hangs up).
    public func shellArguments(shell: String) -> [String] {
        ["-i", "-c", "\(commandLine); exec '\(shell)' -l -i"]
    }
}

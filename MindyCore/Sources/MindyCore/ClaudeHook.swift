import Foundation

public struct ClaudeSession: Codable, Equatable, Sendable {
    public var id: String
    /// The file Claude Code keeps the conversation in. While it is there, the session can
    /// be resumed.
    public var transcript: String

    public init(id: String, transcript: String) {
        self.id = id
        self.transcript = transcript
    }
}

/// What Claude Code's hooks tell a map window: a session started, or a request started or
/// ended (docs/kararlar.md, "Claude ve harita"). Esc ends a request with Interrupt, not Stop.
public enum ClaudeHook: Equatable, Sendable {
    case sessionStarted(ClaudeSession)
    case requestStarted
    case requestEnded

    /// Reads the input Claude Code gives a hook. Nil for an event Mindy does not ask for, and
    /// for a session id that is not a UUID: Claude Code's are, and the id goes into the
    /// shell's command line with `--resume`.
    init?(input: JSON) {
        switch input["hook_event_name"]?.string {
        case "SessionStart":
            guard let id = input["session_id"]?.string, UUID(uuidString: id) != nil,
                  let transcript = input["transcript_path"]?.string else {
                return nil
            }
            self = .sessionStarted(ClaudeSession(id: id, transcript: transcript))
        case "UserPromptSubmit":
            self = .requestStarted
        case "Stop", "Interrupt":
            self = .requestEnded
        default:
            return nil
        }
    }
}

import Foundation

/// The Claude Code conversation each map file continues on this Mac, kept apart from the
/// file itself (docs/kararlar.md, "Terminal paneli").
public struct ClaudeSessions: Equatable, Sendable {
    private var sessions: [String: ClaudeSession] = [:]

    public init() {}

    public subscript(path: String) -> ClaudeSession? {
        get { sessions[path] }
        set { sessions[path] = newValue }
    }

    private struct File: Codable {
        let version: Int
        let sessions: [String: ClaudeSession]
    }

    public func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(File(version: 1, sessions: sessions))
    }

    public init(data: Data) throws {
        sessions = try JSONDecoder().decode(File.self, from: data).sessions
    }
}

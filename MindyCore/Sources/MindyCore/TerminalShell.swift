import Foundation

/// How the terminal panel starts the user's shell.
public enum TerminalShell {
    /// Set by a Claude Code session for the programs it runs. Mindy started from one would
    /// pass them on, and the Claude in the terminal panel would take itself to be running
    /// inside that session.
    static let claudeSessionVariables: Set = ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT"]

    /// The app's own environment, as Terminal gives its shells: it carries what macOS sets
    /// for the user's session, such as `SSH_AUTH_SOCK`. An app opened from the Finder has no
    /// `LANG`, and without one the shell does not read or write UTF-8.
    public static func environment(inheriting inherited: [String: String]) -> [String: String] {
        var environment = inherited.filter { !claudeSessionVariables.contains($0.key) }
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        if environment["LANG"] == nil {
            environment["LANG"] = "en_US.UTF-8"
        }
        return environment
    }

    /// The name a shell is started under to make it a login shell, as `login` does.
    public static func loginName(ofShellAt path: String) -> String {
        "-" + URL(filePath: path).lastPathComponent
    }
}

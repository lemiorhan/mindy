import Testing
@testable import MindyCore

@Suite("Terminal shell")
struct TerminalShellTests {
    @Test func theShellGetsTheAppsEnvironmentWithoutTheClaudeSessionItWasStartedFrom() {
        let inherited = [
            "HOME": "/Users/someone", "PATH": "/usr/bin:/bin", "SSH_AUTH_SOCK": "/private/tmp/agent", "TERM": "dumb",
            "CLAUDECODE": "1", "CLAUDE_CODE_ENTRYPOINT": "cli", "CLAUDE_CODE_SSE_PORT": "51234", "CLAUDE_CONFIG_DIR": "/Users/someone/.claude-work",
        ]

        #expect(TerminalShell.environment(inheriting: inherited) == [
            "HOME": "/Users/someone", "PATH": "/usr/bin:/bin", "SSH_AUTH_SOCK": "/private/tmp/agent",
            "CLAUDE_CONFIG_DIR": "/Users/someone/.claude-work",
            "TERM": "xterm-256color", "COLORTERM": "truecolor", "LANG": "en_US.UTF-8",
        ])
    }

    @Test func aLanguageTheAppHasIsKept() {
        #expect(TerminalShell.environment(inheriting: ["LANG": "tr_TR.UTF-8"])["LANG"] == "tr_TR.UTF-8")
    }

    @Test func aShellIsStartedUnderItsNameWithADash() {
        #expect(TerminalShell.loginName(ofShellAt: "/bin/zsh") == "-zsh")
        #expect(TerminalShell.loginName(ofShellAt: "/opt/homebrew/bin/fish") == "-fish")
    }
}

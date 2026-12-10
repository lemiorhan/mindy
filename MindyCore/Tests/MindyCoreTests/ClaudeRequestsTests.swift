import Testing
import MindyCore

/// Events as Claude Code's hooks, Claude's changes and the user's would come. The undo
/// steps they make are kept as an undo stack would keep them.
private enum Event {
    case start, stop, user(String), claude(String)
}

private func steps(_ events: [Event]) -> [[String]] {
    var requests = ClaudeRequests()
    var steps: [[String]] = []
    for event in events {
        switch event {
        case .start: requests.requestStarted()
        case .stop: requests.requestEnded()
        case .user(let change):
            requests.userChanged()
            steps.append([change])
        case .claude(let change):
            if requests.claudeChanges() {
                steps.append([change])
            } else {
                steps[steps.count - 1].append(change)
            }
        }
    }
    return steps
}

@Suite("Claude's requests")
struct ClaudeRequestsTests {
    @Test func everythingClaudeChangesInOneRequestIsOneStep() {
        #expect(steps([.start, .claude("a"), .claude("b"), .claude("c"), .stop]) == [["a", "b", "c"]])
        #expect(steps([.start, .claude("a"), .stop, .start, .claude("b"), .stop]) == [["a"], ["b"]])
        #expect(steps([.start, .claude("a"), .stop, .claude("b")]) == [["a"], ["b"]])
    }

    @Test func aChangeOfTheUsersEndsClaudesStepAndClaudesNextChangeOpensAnother() {
        #expect(steps([.start, .claude("a"), .user("u"), .claude("b"), .claude("c"), .stop]) == [["a"], ["u"], ["b", "c"]])
    }

    @Test func withoutStopTheNextRequestEndsTheStep() {
        #expect(steps([.start, .claude("a"), .start, .claude("b"), .stop]) == [["a"], ["b"]])
    }

    @Test func claudeIsWorkingFromTheStartOfARequestToItsStop() {
        var requests = ClaudeRequests()
        #expect(!requests.isClaudeWorking)
        requests.requestStarted()
        #expect(requests.isClaudeWorking)
        requests.userChanged()
        _ = requests.claudeChanges()
        #expect(requests.isClaudeWorking)
        requests.requestEnded()
        #expect(!requests.isClaudeWorking)
    }
}

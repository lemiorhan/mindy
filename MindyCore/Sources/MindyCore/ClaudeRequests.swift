/// Claude's changes in one request are one undo step. A change of the user's ends the step
/// early, and so does the next request when Stop never came (docs/kararlar.md).
public struct ClaudeRequests: Sendable {
    public private(set) var isClaudeWorking = false
    private var stepIsOpen = false

    public init() {}

    public mutating func requestStarted() {
        isClaudeWorking = true
        stepIsOpen = false
    }

    public mutating func requestEnded() {
        isClaudeWorking = false
        stepIsOpen = false
    }

    /// An undo and a redo too, so Claude's next change does not join a step taken back.
    public mutating func userChanged() {
        stepIsOpen = false
    }

    /// True when the change opens a new undo step.
    public mutating func claudeChanges() -> Bool {
        defer { stepIsOpen = true }
        return !stepIsOpen
    }
}

import Foundation

public enum AgentKind: CaseIterable, Hashable, Sendable {
    case claudeCode, codex

    public var name: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        }
    }
}

/// One coding assistant that is in the middle of a turn.
public struct AgentSession: Equatable, Sendable, Identifiable {
    public enum Phase: Equatable, Sendable {
        case working
        /// Waiting for the user, such as for a permission or an answer.
        case needsInput
    }

    /// Steps of the plan the assistant keeps.
    public struct Progress: Equatable, Sendable {
        public var done: Int
        public var total: Int

        public init(done: Int, total: Int) {
            self.done = done
            self.total = total
        }

        public var fraction: Double { total > 0 ? min(1, max(0, Double(done) / Double(total))) : 0 }
    }

    public var id: String
    public var kind: AgentKind
    /// The last component of the working folder.
    public var project: String
    public var phase: Phase
    /// When the current turn began.
    public var startedAt: Date
    /// Output tokens written in the current turn.
    public var tokens: Int
    /// `nil` when the assistant keeps no plan, never 0 of 0.
    public var progress: Progress?
    /// A short fixed phrase such as "Editing files". Never text from the conversation.
    public var activity: String?

    public init(id: String, kind: AgentKind, project: String, phase: Phase, startedAt: Date,
                tokens: Int, progress: Progress? = nil, activity: String? = nil) {
        self.id = id
        self.kind = kind
        self.project = project
        self.phase = phase
        self.startedAt = startedAt
        self.tokens = tokens
        self.progress = progress
        self.activity = activity
    }
}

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

    /// One step of that plan. Its title is text from the conversation: only for the open island,
    /// never for the closed one, notices, the lock screen, logs or disk.
    public struct Step: Equatable, Sendable {
        public enum State: Equatable, Sendable { case pending, inProgress, done }

        /// One line, and empty when the transcript does not tell it.
        public let title: String
        public let state: State

        public init(title: String, state: State) {
            // Cut before and after, as the text can be very long.
            self.title = String(title.prefix(1000).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
            self.state = state
        }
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
    /// In the order of the plan. Long plans are cut, so count with `progress`.
    public private(set) var steps: [Step] = []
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

    public mutating func setPlan(_ plan: [Step]) {
        progress = plan.isEmpty ? nil : Progress(done: plan.count { $0.state == .done }, total: plan.count)
        steps = Array(plan.prefix(100))
    }

    private var currentIndex: Int? {
        steps.firstIndex { $0.state == .inProgress } ?? steps.firstIndex { $0.state == .pending }
    }

    /// The step being worked on, or the first one to do. `nil` when all are done.
    public var currentStep: Step? { currentIndex.map { steps[$0] } }

    /// The step to do after the current one.
    public var nextStep: Step? {
        guard let currentIndex else { return nil }
        return (steps[(currentIndex + 1)...] + steps[..<currentIndex]).first { $0.state != .done }
    }
}

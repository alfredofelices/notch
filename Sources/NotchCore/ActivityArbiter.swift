import Foundation

/// Something that can own the closed island, or sit beside it in a ball.
public enum LiveActivity: Hashable, Sendable {
    case music, timer, agent, recording
    /// A coding assistant waits for an answer that can be given in the island.
    case request
}

public enum ActivityArbiter {
    public static func showsMusic(isPlaying: Bool, pausedFor: TimeInterval, limit: TimeInterval) -> Bool {
        isPlaying || pausedFor < limit
    }

    /// Everything worth showing, most important first. The first owns the island, the next ones get balls.
    public static func ranking(hasMusic: Bool, timers: [ClockTimer], agents: [AgentSession], isRecording: Bool = false,
                               hasRequest: Bool = false) -> [LiveActivity] {
        var ranked: [(activity: LiveActivity, priority: Int)] = []
        if hasMusic { ranked.append((.music, 50)) }
        if let priority = timers.map(priority).max() { ranked.append((.timer, priority)) }
        if let priority = agents.map(priority).max() { ranked.append((.agent, priority)) }
        if hasRequest { ranked.append((.request, 88)) }
        if isRecording { ranked.append((.recording, 85)) }
        return ranked.sorted { $0.priority > $1.priority }.map(\.activity)
    }

    private static func priority(_ timer: ClockTimer) -> Int {
        switch timer.phase {
        case .finished: 90
        case .running: 60
        case .paused: 30
        }
    }

    private static func priority(_ agent: AgentSession) -> Int {
        switch agent.phase {
        case .needsInput: 80
        case .working: 40
        }
    }

    /// Ringing timers first, then the one that ends soonest, then paused ones.
    public static func sorted(_ timers: [ClockTimer]) -> [ClockTimer] {
        func order(_ timer: ClockTimer) -> (Int, TimeInterval) {
            switch timer.phase {
            case .finished(let date): (0, date.timeIntervalSinceReferenceDate)
            case .running(let end): (1, end.timeIntervalSinceReferenceDate)
            case .paused(let remaining): (2, remaining)
            }
        }
        return timers.sorted { order($0) < order($1) }
    }

    /// The agent shown while the island is closed: one that needs the user first, then the longest running.
    public static func leading(_ agents: [AgentSession]) -> AgentSession? {
        agents.min { ($0.phase == .needsInput ? 0 : 1, $0.startedAt) < ($1.phase == .needsInput ? 0 : 1, $1.startedAt) }
    }
}

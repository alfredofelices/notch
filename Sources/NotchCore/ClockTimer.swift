import Foundation

/// A timer from the macOS Clock app. Stopped timers are not represented.
public struct ClockTimer: Equatable, Sendable, Identifiable {
    public enum Phase: Equatable, Sendable {
        case running(endsAt: Date)
        case paused(remaining: TimeInterval)
        /// Ringing in Clock until the user dismisses it there.
        case finished(at: Date)
    }

    public var id: String
    /// `nil` when the user did not name it.
    public var title: String?
    public var duration: TimeInterval
    public var phase: Phase

    public init(id: String, title: String?, duration: TimeInterval, phase: Phase) {
        self.id = id
        self.title = title
        self.duration = duration
        self.phase = phase
    }

    /// Never negative.
    public func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .running(let endsAt): max(0, endsAt.timeIntervalSince(now))
        case .paused(let remaining): max(0, remaining)
        case .finished: 0
        }
    }

    /// The share of time left, 0...1.
    public func fraction(at now: Date) -> Double {
        duration > 0 ? min(1, remaining(at: now) / duration) : 0
    }
}

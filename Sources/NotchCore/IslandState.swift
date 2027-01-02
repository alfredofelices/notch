import Foundation

public enum IslandEvent: Equatable, Sendable {
    case pointerEntered, pointerExited, hoverElapsed, collapseElapsed, clicked
    /// A ball was clicked. The pointer may be outside the opened island.
    case ballClicked
    /// Two fingers rest on the closed island. It must not open under them.
    case swipeBegan
    case swipeEnded(changedSong: Bool)
    /// A coding assistant waits for an answer. The island opens by itself.
    case requestArrived
    /// What the island was open for is done, so it closes even under the pointer.
    case requestsAnswered
    case interactionBegan
    case interactionEnded(pointerInside: Bool)
}

public enum IslandEffect: Equatable, Sendable {
    case none, startHoverTimer, startCollapseTimer, startGraceTimer, startRequestTimer, cancelTimers
}

/// Decides when the island opens and closes. The caller owns the timers and runs the returned effect.
/// Timer events that arrive late are ignored, so cancelling a timer never has to win a race.
public struct IslandState: Equatable, Sendable {
    public enum Phase: Sendable { case closed, hovering, held, expanded, collapsing }

    public static let hoverDelay: TimeInterval = 0.15
    /// Leaves time to put two fingers down on an island that can be swiped.
    public static let swipeableHoverDelay: TimeInterval = 0.35
    public static let collapseDelay: TimeInterval = 0.25
    /// Time to reach an island that opened away from the pointer.
    public static let graceDelay: TimeInterval = 3

    /// Time to notice a request and read it. It then stays in the closed island.
    public static let requestDelay: TimeInterval = 12

    public private(set) var phase: Phase = .closed
    public private(set) var isInteracting = false

    public init() {}

    public var isExpanded: Bool { phase == .expanded || phase == .collapsing }

    public mutating func handle(_ event: IslandEvent) -> IslandEffect {
        switch (event, phase) {
        case (.pointerEntered, .closed):
            phase = .hovering
            return .startHoverTimer
        case (.pointerEntered, .collapsing):
            phase = .expanded
            return .cancelTimers
        case (.swipeBegan, .hovering):
            phase = .held
            return .cancelTimers
        case (.swipeEnded(changedSong: false), .held):
            phase = .hovering
            return .startHoverTimer
        case (.pointerExited, .hovering), (.pointerExited, .held):
            phase = .closed
            return .cancelTimers
        case (.pointerExited, .expanded) where !isInteracting:
            phase = .collapsing
            return .startCollapseTimer
        case (.hoverElapsed, .hovering):
            phase = .expanded
            return .none
        case (.collapseElapsed, .collapsing):
            phase = .closed
            return .none
        case (.clicked, .closed), (.clicked, .hovering), (.clicked, .held), (.clicked, .collapsing):
            phase = .expanded
            return .cancelTimers
        case (.ballClicked, .closed), (.ballClicked, .hovering), (.ballClicked, .held):
            phase = .collapsing
            return .startGraceTimer
        case (.requestArrived, .closed), (.requestArrived, .hovering), (.requestArrived, .held), (.requestArrived, .collapsing):
            phase = .collapsing
            return .startRequestTimer
        case (.requestsAnswered, .expanded), (.requestsAnswered, .collapsing):
            phase = .closed
            isInteracting = false
            return .cancelTimers
        case (.interactionBegan, .expanded):
            isInteracting = true
            return .none
        case (.interactionBegan, .collapsing):
            isInteracting = true
            phase = .expanded
            return .cancelTimers
        case (.interactionEnded(let pointerInside), .expanded) where isInteracting:
            isInteracting = false
            guard !pointerInside else { return .none }
            phase = .collapsing
            return .startCollapseTimer
        default:
            return .none
        }
    }
}

import NotchCore
import Observation
import SwiftUI

enum IslandPresentation: Hashable {
    case idle, compact(LiveActivity), notice, expanded

    func size(in geometry: IslandGeometry) -> CGSize {
        switch self {
        case .idle: geometry.idleSize
        case .compact(.music): geometry.compactSize
        case .compact: geometry.wideCompactSize
        case .notice: geometry.noticeSize
        case .expanded: IslandGeometry.expandedSize
        }
    }

    var bottomRadius: CGFloat { self == .expanded ? 24 : 10 }
}

/// The pages of the expanded island, in swipe order.
enum IslandPage: Hashable {
    case requests, player, timers, agents, tray, recorder, usage, mac, status

    init(_ activity: LiveActivity) {
        self = switch activity {
        case .music: .player
        case .timer: .timers
        case .agent: .agents
        case .recording: .recorder
        case .request: .requests
        }
    }

    /// The pages that have something to show. Never empty.
    @MainActor static func available(source: any NowPlayingSource, system: SystemServices, kept: Set<IslandPage>) -> [IslandPage] {
        var pages: [IslandPage] = []
        if kept.contains(.requests) || !system.requests.requests.isEmpty { pages.append(.requests) }
        if source.track != nil || source.health == .unavailable { pages.append(.player) }
        if !system.timers.timers.isEmpty { pages.append(.timers) }
        if !system.agents.sessions.isEmpty { pages.append(.agents) }
        if kept.contains(.tray) || system.preferences.showsTray && !system.tray.list.items.isEmpty { pages.append(.tray) }
        // Never hidden while the microphone is on.
        if system.preferences.showsRecorder || system.recorder.isRecording { pages.append(.recorder) }
        if system.preferences.showsUsage, system.usage.isAvailable { pages.append(.usage) }
        if system.preferences.showsMac { pages.append(.mac) }
        return pages + [.status]
    }
}

struct DropTargets: Equatable {
    /// Files that an app only promises do not exist yet, so they cannot be sent.
    var canAirDrop: Bool
    var isOverAirDrop: Bool
}

/// What the controller tells the view to draw.
@MainActor @Observable final class IslandModel {
    var presentation = IslandPresentation.idle
    /// Kept after the notice ends, so it can fade out with its content.
    var notice: Notice?
    /// These two are kept after their activity ends, for the same reason.
    var timer: ClockTimer?
    var agent: AgentSession?
    var recordingSince: Date?
    var request: AgentRequest?
    /// Pages that stay until the island closes, although they may have nothing left to show:
    /// the tray while files are dragged to it, and a request that was just answered.
    var keptPages: Set<IslandPage> = []
    /// Where files would go if they were dropped now. `nil` when none are over the island.
    var drop: DropTargets?
    /// Beside the closed island: the first on the right, the second on the left.
    var balls: [LiveActivity] = []
    var page = IslandPage.player
    var isInteracting = false {
        didSet { if isInteracting != oldValue { onInteractionChange?(isInteracting) } }
    }
    @ObservationIgnored var onOwnDrag: (OwnDrag) -> Void = { _ in }
    @ObservationIgnored var onInteractionChange: ((Bool) -> Void)?
}

enum IslandMotion {
    static let open = Animation.spring(response: 0.42, dampingFraction: 0.80)
    static let close = Animation.spring(response: 0.38, dampingFraction: 1.0)
    static let reduced = Animation.easeInOut(duration: 0.2)
}

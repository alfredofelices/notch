import Foundation

public struct HeadphoneStatus: Equatable, Sendable {
    public enum Kind: Sendable { case airPods, airPodsPro, airPodsMax, other }

    public var name: String
    public var kind: Kind
    /// The lowest reported bud, or the single battery. `nil` when unknown, never 0 as a stand-in.
    public var percent: Int?

    public init(name: String, kind: Kind, percent: Int?) {
        self.name = name
        self.kind = kind
        self.percent = percent
    }
}

/// Something worth a glance that briefly widens the closed island.
public enum Notice: Equatable, Sendable {
    case charging(percent: Int)
    case lowBattery(percent: Int)
    case headphones(HeadphoneStatus)
    /// `level` is 0...1.
    case volume(level: Double, isMuted: Bool)
    case brightness(level: Double)
    case agentDone(AgentKind, took: TimeInterval)
    case agentNeedsInput(AgentKind)

    public var duration: TimeInterval {
        switch self {
        case .volume, .brightness: 1.5
        case .charging: 3
        case .headphones, .agentDone, .agentNeedsInput: 4
        case .lowBattery: 5
        }
    }
}

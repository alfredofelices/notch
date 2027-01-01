public struct BatteryStatus: Equatable, Sendable {
    public var percent: Int
    public var isPluggedIn: Bool
    public var isCharging: Bool

    public init(percent: Int, isPluggedIn: Bool, isCharging: Bool) {
        self.percent = min(max(percent, 0), 100)
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
    }
}

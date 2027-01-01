public struct LowBatteryAlarm {
    private var wasPluggedIn: Bool?
    private var nextThreshold = 20

    public init() {}

    public mutating func update(_ status: BatteryStatus) -> Notice? {
        defer { wasPluggedIn = status.isPluggedIn }
        if status.isPluggedIn {
            nextThreshold = 20
            return wasPluggedIn == false ? .charging(percent: status.percent) : nil
        }
        guard status.percent <= nextThreshold else { return nil }
        // Consume both thresholds on a large drop, including at launch.
        nextThreshold = status.percent <= 10 ? -1 : 10
        return wasPluggedIn == nil ? nil : .lowBattery(percent: status.percent)
    }
}

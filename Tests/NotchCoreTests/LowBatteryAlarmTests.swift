import NotchCore
import Testing

private func battery(_ percent: Int, plugged: Bool = false) -> BatteryStatus {
    BatteryStatus(percent: percent, isPluggedIn: plugged, isCharging: false)
}

@Test func lowBatteryThresholdsIgnoreBounceAndRearmOnPower() {
    var alarm = LowBatteryAlarm()
    #expect(alarm.update(battery(23)) == nil)
    #expect(alarm.update(battery(20)) == .lowBattery(percent: 20))
    #expect(alarm.update(battery(21)) == nil)
    #expect(alarm.update(battery(19)) == nil)
    #expect(alarm.update(battery(10)) == .lowBattery(percent: 10))
    #expect(alarm.update(battery(0)) == nil)
    #expect(alarm.update(battery(5, plugged: true)) == .charging(percent: 5))
    #expect(alarm.update(battery(16, plugged: true)) == nil)
    #expect(alarm.update(battery(16)) == .lowBattery(percent: 16))
}

@Test func lowBatteryLaunchAndSkippedThresholds() {
    for initial in [21, 17] {
        var alarm = LowBatteryAlarm()
        #expect(alarm.update(battery(initial)) == nil)
        #expect(alarm.update(battery(initial)) == nil)
        #expect(alarm.update(battery(9)) == .lowBattery(percent: 9))
        #expect(alarm.update(battery(8)) == nil)
    }
    var alarm = LowBatteryAlarm()
    #expect(alarm.update(battery(9, plugged: true)) == nil)
    #expect(alarm.update(battery(9)) == .lowBattery(percent: 9))
}

@Test func launchingBelowBothThresholdsConsumesBoth() {
    var alarm = LowBatteryAlarm()
    #expect(alarm.update(battery(9)) == nil)
    #expect(alarm.update(battery(8)) == nil)
    #expect(alarm.update(battery(11)) == nil)
    #expect(alarm.update(battery(10)) == nil)
}

import Foundation
import NotchCore
import Testing

private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

private func parse(_ fields: [String: Any]) -> ClockTimer? {
    let base: [String: Any] = ["MTTimerID": "a", "MTTimerDuration": 300.0]
    let store = ["MTTimers": [["$MTTimer": base.merging(fields) { $1 }]]]
    return ClockTimerParser.timers(from: store, now: now).first
}

private func running(until end: Any) -> [String: Any] {
    ["MTTimerState": 3, "MTTimerFireTime": ["$MTTimerDate": ["MTTimerTimeDate": end]]]
}

@Test func clockTimerPhases() {
    #expect(parse(running(until: now + 60))?.phase == .running(endsAt: now + 60))
    #expect(parse(running(until: 800_000_060.0))?.phase == .running(endsAt: now + 60))
    #expect(parse(running(until: now - 5))?.phase == .finished(at: now - 5))
    #expect(parse(["MTTimerState": 2, "MTTimerFireTime": ["$MTTimerTimeInterval": ["MTTimerTimeInterval": 42.5]]])?.phase == .paused(remaining: 42.5))
    #expect(parse(["MTTimerState": 1]) == nil)
}

@Test func finishedClockTimerStaysUntilDismissed() {
    #expect(parse(["MTTimerState": 1, "MTTimerFiredDate": now - 5])?.phase == .finished(at: now - 5))
    #expect(parse(["MTTimerState": 1, "MTTimerFiredDate": now - 5, "MTTimerDismissedDate": now - 900])?.phase == .finished(at: now - 5))
    #expect(parse(["MTTimerState": 1, "MTTimerFiredDate": now - 5, "MTTimerDismissedDate": now - 2]) == nil)
    #expect(parse(["MTTimerState": 1, "MTTimerFiredDate": now - 3601]) == nil)
}

@Test func clockTimerTitles() {
    #expect(parse(running(until: now + 60).merging(["MTTimerTitle": "Pasta"]) { $1 })?.title == "Pasta")
    #expect(parse(running(until: now + 60).merging(["MTTimerTitle": "CURRENT_TIMER"]) { $1 })?.title == nil)
}

@Test func nonsenseIsNotAClockTimer() {
    #expect(ClockTimerParser.timers(from: nil, now: now).isEmpty)
    #expect(ClockTimerParser.timers(from: ["MTTimers": "x"], now: now).isEmpty)
    #expect(parse(running(until: "soon")) == nil)
    #expect(parse(running(until: Double.nan)) == nil)
    #expect(parse(running(until: Date.distantFuture)) == nil)
    #expect(parse(running(until: now + 60).merging(["MTTimerDuration": -1.0]) { $1 }) == nil)
    #expect(parse(running(until: now + 60).merging(["MTTimerID": 7]) { $1 }) == nil)
}

@Test func nextClockTimerChange() {
    func timer(_ phase: ClockTimer.Phase) -> ClockTimer { .init(id: "a", title: nil, duration: 1, phase: phase) }
    #expect(ClockTimerParser.nextChange(of: [timer(.paused(remaining: 1))]) == nil)
    #expect(ClockTimerParser.nextChange(of: [timer(.finished(at: now)), timer(.running(endsAt: now + 9))]) == now + 9)
}

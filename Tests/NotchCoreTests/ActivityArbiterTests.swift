import Foundation
import NotchCore
import Testing

private let now = Date(timeIntervalSinceReferenceDate: 1000)
private func timer(_ id: String, _ phase: ClockTimer.Phase) -> ClockTimer { .init(id: id, title: nil, duration: 60, phase: phase) }
private func agent(_ id: String, _ phase: AgentSession.Phase, since: TimeInterval = 0) -> AgentSession {
    .init(id: id, kind: .codex, project: "p", phase: phase, startedAt: now + since, tokens: 0)
}

@Test func whatNeedsTheUserOutranksMusic() {
    let running = timer("a", .running(endsAt: now + 30))
    #expect(ActivityArbiter.ranking(hasMusic: false, timers: [], agents: []).isEmpty)
    #expect(ActivityArbiter.ranking(hasMusic: true, timers: [running], agents: [agent("x", .working)]) == [.timer, .music, .agent])
    #expect(ActivityArbiter.ranking(hasMusic: true, timers: [running], agents: [agent("x", .needsInput)]) == [.agent, .timer, .music])
    #expect(ActivityArbiter.ranking(hasMusic: true, timers: [timer("a", .finished(at: now))], agents: [agent("x", .needsInput)]) == [.timer, .agent, .music])
    #expect(ActivityArbiter.ranking(hasMusic: true, timers: [timer("a", .paused(remaining: 5))], agents: []) == [.music, .timer])
}

@Test func leadingEntries() {
    let soon = timer("soon", .running(endsAt: now + 5)), late = timer("late", .running(endsAt: now + 50))
    let paused = timer("paused", .paused(remaining: 1)), rung = timer("rung", .finished(at: now))
    #expect(ActivityArbiter.sorted([paused, late, soon, rung]).map(\.id) == ["rung", "soon", "late", "paused"])
    #expect(ActivityArbiter.leading([agent("new", .working, since: 9), agent("old", .working)])?.id == "old")
    #expect(ActivityArbiter.leading([agent("old", .working), agent("ask", .needsInput, since: 9)])?.id == "ask")
}

@Test func pausedMusicLeavesAfterAWhile() {
    #expect(ActivityArbiter.showsMusic(isPlaying: true, pausedFor: 0, limit: 0))
    #expect(ActivityArbiter.showsMusic(isPlaying: false, pausedFor: 9, limit: 10))
    #expect(!ActivityArbiter.showsMusic(isPlaying: false, pausedFor: 10, limit: 10))
    #expect(!ActivityArbiter.showsMusic(isPlaying: false, pausedFor: 0, limit: PausedMusic.hideAtOnce.limit))
}

@Test func timerShareNeverLeavesItsRange() {
    #expect(timer("a", .running(endsAt: now - 5)).fraction(at: now) == 0)
    #expect(timer("a", .running(endsAt: now + 30)).fraction(at: now) == 0.5)
    #expect(timer("a", .paused(remaining: 90)).fraction(at: now) == 1)
}

@Test func recordingStaysInSight() {
    #expect(ActivityArbiter.ranking(hasMusic: true, timers: [timer("a", .running(endsAt: now + 30))],
                                    agents: [agent("x", .needsInput)], isRecording: true).first == .recording)
    #expect(ActivityArbiter.ranking(hasMusic: false, timers: [timer("a", .finished(at: now))], agents: [], isRecording: true)
        == [.timer, .recording])
}

@Test func requestsWaitOnlyForARingingTimer() {
    #expect(ActivityArbiter.ranking(hasMusic: true, timers: [timer("a", .finished(at: now))], agents: [], isRecording: true, hasRequest: true)
        == [.timer, .request, .recording, .music])
}

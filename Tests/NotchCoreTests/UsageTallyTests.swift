import Foundation
import Testing
@testable import NotchCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "GMT")!
    return calendar
}()
private func day(_ n: Int) -> Date { Date(timeIntervalSince1970: Double(n) * 86_400) }

@Test func countsEachClaudeAnswerOnce() {
    let tally = UsageTally(.claudeCode, calendar: calendar)
    let rows = Data("""
    {"type":"assistant","timestamp":"1970-01-01T23:59:59.900Z","message":{"id":"a","usage":{"input_tokens":2,"cache_read_input_tokens":30,"cache_creation_input_tokens":10,"output_tokens":5}}}
    {"type":"assistant","timestamp":"1970-01-02T00:00:01.000Z","message":{"id":"a","usage":{"input_tokens":2,"cache_read_input_tokens":30,"cache_creation_input_tokens":10,"output_tokens":9}}}
    {"type":"assistant","timestamp":"1970-01-02T00:00:02.000Z","message":{"id":"b","usage":{"input_tokens":1,"output_tokens":7}}}
    {"type":"user","timestamp":"1970-01-02T00:00:03.000Z","message":{"content":"output_tokens"}}
    {"type":"assistant","message":{"id":"c","usage":{"output_tokens":99}}}

    """.utf8)
    for byte in rows { tally.feed(Data([byte])) }
    #expect(tally.answers == [
        "a": .init(day: day(0), usage: TokenUsage(written: 9, read: 42)),
        "b": .init(day: day(1), usage: TokenUsage(written: 7, read: 1)),
    ])
}

@Test func splitsCodexSumsByDay() {
    func row(_ time: String, _ read: Int, _ written: Int, last: Int) -> String {
        #"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(read),"output_tokens":\#(written)},"last_token_usage":{"input_tokens":1,"output_tokens":\#(last)}}}}"#
    }
    let tally = UsageTally(.codex, calendar: calendar)
    tally.feed(Data((([
        row("1970-01-01T10:00:00.000Z", 1000, 500, last: 20), // Continues another session.
        row("1970-01-01T10:01:00.000Z", 1100, 530, last: 30),
        row("1970-01-01T10:01:00.000Z", 1100, 530, last: 30),
        row("1970-01-02T10:00:00.000Z", 1300, 570, last: 40),
        #"{"timestamp":"1970-01-02T10:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":null}}"#,
    ]).joined(separator: "\n") + "\n").utf8))
    #expect(tally.days == [day(0): TokenUsage(written: 50, read: 101), day(1): TokenUsage(written: 40, read: 200)])
}

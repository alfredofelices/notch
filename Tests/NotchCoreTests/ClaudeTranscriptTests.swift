import Foundation
import Testing
@testable import NotchCore

struct ClaudeTranscriptTests {
    private func process(_ status: String) throws -> ClaudeProcess {
        let json = #"{"pid":123,"sessionId":"session-1","cwd":"/work/my_project","startedAt":1000,"status":"\#(status)","statusUpdatedAt":2000}"#
        return try JSONDecoder().decode(ClaudeProcess.self, from: Data(json.utf8))
    }

    @Test func phases() throws {
        #expect(try process("busy").phase == .working)
        #expect(try process("waiting").phase == .needsInput)
        #expect(try process("idle").phase == nil)
        #expect(try process("unknown").phase == nil)
        #expect(try process("busy").transcript == "-work-my-project/session-1.jsonl")
    }

    @Test func countsPerMessageAndTurn() throws {
        let parser = ClaudeTranscript(try process("busy"))
        let data = Data("""
        {"type":"assistant","timestamp":"1970-01-01T00:00:01.000Z","message":{"id":"old","usage":{"output_tokens":88}}}
        {"type":"assistant","message":{"id":"a","usage":{"output_tokens":15}}}
        {"type":"assistant","isSidechain":true,"message":{"id":"s","usage":{"output_tokens":80}}}
        {"type":"assistant","message":{"id":"b","usage":{"output_tokens":20}}}
        {"type":"assistant","message":{"id":"a","usage":{"output_tokens":19}}}
        {"type":"assistant","message":{"id":"a","usage":{"output_tokens":9},"content":[{"type":"tool_use","name":"TodoWrite","input":{"todos":[{"status":"completed"},{"status":"pending"}]}}]}}
        {"type":"user","message":{"content":[{"type":"tool_result"}]}}

        """.utf8)
        for byte in data { parser.feed(Data([byte])) }
        #expect(parser.session.tokens == 39)
        #expect(parser.session.progress == .init(done: 1, total: 2))
        #expect(parser.session.activity == "Planning")
        parser.feed(Data("""
        {"type":"user","timestamp":"1970-01-01T00:00:06Z","message":{"content":"test"}}

        """.utf8))
        #expect(parser.session.startedAt == Date(timeIntervalSince1970: 6))
        #expect(parser.session.tokens == 0)
        #expect(parser.session.progress == nil)
        #expect(parser.session.activity == "Thinking")
    }

    @Test func taskPlanAndCompletion() throws {
        let parser = ClaudeTranscript(try process("busy"))
        parser.feed(Data("""
        {"type":"assistant","message":{"id":"1","content":[{"type":"tool_use","name":"TaskCreate","input":{}},{"type":"tool_use","name":"TaskCreate","input":{}}]}}
        {"type":"assistant","message":{"id":"2","content":[{"type":"tool_use","name":"TaskUpdate","input":{"taskId":"1","status":"completed"}}]}}
        {"type":"assistant","message":{"id":"3","content":[{"type":"tool_use","name":"private-tool"}]}}

        """.utf8))
        #expect(parser.session.progress == .init(done: 1, total: 2))
        #expect(parser.session.activity == "Using a tool")
        #expect(!parser.completed)
        parser.feed(Data((#"{"type":"assistant","message":{"id":"4","stop_reason":"end_turn"}}"# + "\n").utf8))
        #expect(parser.completed)
    }
}

private func process() throws -> ClaudeProcess {
    try JSONDecoder().decode(ClaudeProcess.self, from: Data(#"{"pid":5,"sessionId":"s","cwd":"/a/b","startedAt":1000000,"statusUpdatedAt":1200000,"status":"busy"}"#.utf8))
}

private func row(_ type: String, at seconds: Double, _ content: String, extra: String = "", stop: String = "tool_use", tokens: Int = 0) -> Data {
    let date = Date(timeIntervalSince1970: seconds).ISO8601Format()
    return Data(#"{"type":"\#(type)","timestamp":"\#(date)"\#(extra),"message":{"id":"m\#(seconds)","stop_reason":"\#(stop)","usage":{"output_tokens":\#(tokens)},"content":\#(content)}}"#.utf8) + Data("\n".utf8)
}

@Test func claudeTurnSurvivesCompactionAndToolResults() throws {
    let transcript = ClaudeTranscript(try process())
    transcript.feed(row("user", at: 1201, #""go""#))
    transcript.feed(row("assistant", at: 1210, "[]", tokens: 40))
    transcript.feed(row("user", at: 1220, #""summary""#, extra: #","isCompactSummary":true"#))
    transcript.feed(row("user", at: 1221, #"[{"type":"tool_result","content":"x"}]"#))
    #expect(transcript.session.tokens == 40)
    #expect(transcript.session.startedAt == Date(timeIntervalSince1970: 1201))
}

@Test func claudeTurnFoundUnderwayStartsAtItsPrompt() throws {
    let transcript = ClaudeTranscript(try process(), isUnderway: true)
    transcript.feed(row("assistant", at: 1100, "[]", stop: "end_turn", tokens: 7))
    transcript.feed(row("user", at: 1150, #"[{"type":"image"},{"type":"text","text":"look"}]"#))
    transcript.feed(row("assistant", at: 1160, "[]", tokens: 30))
    #expect(transcript.session.tokens == 30)
    #expect(transcript.session.startedAt == Date(timeIntervalSince1970: 1150))
}

@Test func claudeReportsATurnEndedByTheNextPrompt() throws {
    let transcript = ClaudeTranscript(try process())
    transcript.feed(row("user", at: 1201, #""one""#) + row("assistant", at: 1221, "[]", stop: "end_turn", tokens: 9))
    #expect(transcript.completion == nil)
    transcript.feed(row("user", at: 1222, #""two""#))
    #expect(transcript.completion == 20)
    #expect(transcript.session.tokens == 0)
}

private func plan(_ calls: String..., at seconds: Double) -> Data {
    row("assistant", at: seconds, "[" + calls.enumerated().map { index, call in
        #"{"type":"tool_use","id":"call\#(seconds)-\#(index)",\#(call)}"#
    }.joined(separator: ",") + "]")
}
private func create(_ input: String) -> String { #""name":"TaskCreate","input":{\#(input)}"# }
private func update(_ input: String) -> String { #""name":"TaskUpdate","input":{\#(input)}"# }

@Test func claudeTodosBecomeSteps() throws {
    let transcript = ClaudeTranscript(try process())
    transcript.feed(plan(#""name":"TodoWrite","input":{"todos":[{"content":"One","activeForm":"Doing one","status":"completed"},{"content":" Two\n\t lines ","activeForm":"Doing  two","status":"in_progress"},{"content":"Three","status":"odd"},{"content":4}]}"#, at: 1210))
    #expect(transcript.session.steps == [
        .init(title: "One", state: .done), .init(title: "Doing two", state: .inProgress),
        .init(title: "Three", state: .pending), .init(title: "", state: .pending),
    ])
    #expect(transcript.session.progress == .init(done: 1, total: 4))
    #expect(transcript.session.currentStep?.title == "Doing two")
    #expect(transcript.session.nextStep?.title == "Three")

    transcript.feed(plan(#""name":"TodoWrite","input":{"todos":"none"}"#, at: 1211))
    #expect(transcript.session.steps.count == 4)
    transcript.feed(plan(#""name":"TodoWrite","input":{"todos":[]}"#, at: 1212))
    #expect(transcript.session.steps.isEmpty)
    #expect(transcript.session.progress == nil)
}

@Test func claudeTasksKeepTheirOrderAndCanBeDeleted() throws {
    let transcript = ClaudeTranscript(try process())
    transcript.feed(plan(create(#""subject":"A","activeForm":"Doing A""#), create(#""subject":"B""#), create(#""subject":"C""#), at: 1210))
    transcript.feed(plan(update(#""taskId":"1","status":"in_progress""#), at: 1211))
    #expect(transcript.session.steps.map(\.title) == ["Doing A", "B", "C"])
    transcript.feed(plan(update(#""taskId":"1","status":"completed""#), update(#""taskId":"2","status":"deleted""#),
                         update(#""taskId":"3","subject":"C2""#), update(#""taskId":"3","status":"odd""#),
                         update(#""taskId":7,"status":"completed""#), update(#""taskId":"9","subject":"Lost""#), at: 1212))
    #expect(transcript.session.steps == [.init(title: "A", state: .done), .init(title: "C2", state: .pending)])
    #expect(transcript.session.progress == .init(done: 1, total: 2))
    transcript.feed(plan(update(#""taskId":"1","status":"deleted""#), update(#""taskId":"3","status":"deleted""#), at: 1213))
    #expect(transcript.session.progress == nil)
}

@Test func claudeTaskResultsGiveTheRealID() throws {
    let transcript = ClaudeTranscript(try process())
    transcript.feed(plan(create(#""subject":"A""#), create(#""subject":"B""#), at: 1210))
    transcript.feed(row("user", at: 1211, #"[{"type":"tool_result","tool_use_id":"call1210.0-0"}]"#, extra: #","toolUseResult":{"task":{"id":"8"}}"#))
    transcript.feed(row("user", at: 1211, #"[{"type":"tool_result","tool_use_id":"call1210.0-1","is_error":true}]"#, extra: #","toolUseResult":"Error""#))
    transcript.feed(plan(update(#""taskId":"8","status":"completed""#), create(#""subject":"C""#), update(#""taskId":"9","status":"in_progress""#), at: 1212))
    #expect(transcript.session.steps == [.init(title: "A", state: .done), .init(title: "C", state: .inProgress)])
}

/// The plan of an earlier turn stays out of sight until the assistant goes on with it.
@Test func claudeTasksLiveOnBetweenTurns() throws {
    let transcript = ClaudeTranscript(try process())
    transcript.feed(row("user", at: 1100, #""old""#) + plan(create(#""subject":"A""#), create(#""subject":"B""#), at: 1110))
    transcript.feed(row("user", at: 1201, #""go on""#))
    #expect(transcript.session.steps.isEmpty)
    #expect(transcript.session.progress == nil)
    #expect(transcript.session.activity == "Thinking")
    transcript.feed(plan(update(#""taskId":"1","status":"completed""#), update(#""taskId":"2","status":"completed""#), at: 1210))
    #expect(transcript.session.steps.map(\.title) == ["A", "B"])
    transcript.feed(row("user", at: 1220, #""next""#) + plan(create(#""subject":"C""#), at: 1221))
    #expect(transcript.session.steps.map(\.title) == ["C"])
}

@Test func plansAreBounded() {
    var session = AgentSession(id: "a", kind: .codex, project: "p", phase: .working, startedAt: .now, tokens: 0)
    session.setPlan((0..<300).map { .init(title: String(repeating: "word ", count: 9_000), state: $0 < 3 ? .done : .pending) })
    #expect(session.steps.count == 100)
    #expect(session.steps[0].title.count == 120)
    #expect(session.progress == .init(done: 3, total: 300))
}

@Test func currentAndNextStep() {
    func steps(_ states: AgentSession.Step.State...) -> (String?, String?) {
        var session = AgentSession(id: "a", kind: .codex, project: "p", phase: .working, startedAt: .now, tokens: 0)
        session.setPlan(states.enumerated().map { .init(title: "\($0.offset)", state: $0.element) })
        return (session.currentStep?.title, session.nextStep?.title)
    }
    #expect(steps() == (nil, nil))
    #expect(steps(.done, .inProgress, .pending) == ("1", "2"))
    #expect(steps(.done, .pending, .pending) == ("1", "2"))
    #expect(steps(.pending, .done, .inProgress) == ("2", "0"))
    #expect(steps(.done, .inProgress) == ("1", nil))
    #expect(steps(.done, .done) == (nil, nil))
}

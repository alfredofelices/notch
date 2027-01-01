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

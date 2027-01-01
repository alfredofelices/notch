import Foundation
import Testing
@testable import NotchCore

struct CodexTranscriptTests {
    private let start = #"{"type":"event_msg","payload":{"type":"task_started","turn_id":"a","started_at":100}}"#
    private func tokens(_ n: Int) -> String {
        #"{"type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"output_tokens":\#(n)}}}}"#
    }

    @Test func turns() {
        let parser = CodexTranscript(fallbackID: "fallback")
        let rows = [
            #"{"type":"session_meta","payload":{"id":"session","cwd":"/work/project","originator":"Codex Desktop"}}"#,
            tokens(80), start, tokens(120),
            #"{"type":"event_msg","payload":{"type":"token_count","info":null}}"#,
            #"{"type":"response_item","payload":{"type":"function_call","name":"update_plan","arguments":"{\"plan\":[{\"status\":\"completed\"},{\"status\":\"pending\"}]}"}}"#
        ]
        for byte in (rows.joined(separator: "\n") + "\n").utf8 { parser.feed(Data([byte])) }
        #expect(parser.desktop)
        #expect(parser.session?.project == "project")
        #expect(parser.session?.tokens == 40)
        #expect(parser.session?.activity == "Planning")
        #expect(parser.session?.progress == .init(done: 1, total: 2))
        parser.feed(Data("""
        {"timestamp":"1970-01-01T00:02:00.000Z","type":"event_msg","payload":{"type":"task_complete","turn_id":"a"}}

        """.utf8))
        #expect(parser.session == nil)
        #expect(parser.completion == 20)
        parser.feed(Data((start + "\n" + tokens(130) + "\n").utf8))
        #expect(parser.session?.tokens == 10)
        #expect(parser.session?.progress == nil)
        #expect(parser.session?.activity == "Thinking")
        parser.feed(Data((#"{"type":"event_msg","payload":{"type":"turn_aborted"}}"# + "\n").utf8))
        #expect(parser.session == nil)
        #expect(parser.completion == nil)
    }

    @Test func skipsChildren() {
        for field in [#""thread_source":"subagent""#, #""source":{"subagent":{}}"#, #""parent_thread_id":"x""#] {
            let parser = CodexTranscript(fallbackID: "test")
            parser.feed(Data((#"{"type":"session_meta","payload":{\#(field)}}"# + "\n" + start + "\n").utf8))
            #expect(parser.session == nil)
        }
    }

    @Test func skipsLargeAndBrokenLines() {
        let parser = CodexTranscript(fallbackID: "test")
        for _ in 0..<32 { parser.feed(Data(repeating: 32, count: 65536)) }
        parser.feed(Data((start + "\n{\n" + start).utf8))
        #expect(parser.session == nil)
        parser.feed(Data([10]))
        #expect(parser.session?.id == "test")
    }
}

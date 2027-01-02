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

    private func call(_ name: String, _ key: String, _ value: String) throws -> Data {
        let type = key == "input" ? "custom_tool_call" : "function_call"
        return try JSONSerialization.data(withJSONObject: [
            "type": "response_item", "payload": ["type": type, "name": name, key: value]]) + Data("\n".utf8)
    }

    @Test func planSteps() throws {
        let parser = CodexTranscript(fallbackID: "test")
        parser.feed(Data((start + "\n").utf8))
        parser.feed(try call("update_plan", "arguments", #"{"plan":[{"step":"One","status":"completed"},{"step":"Two\n lines","status":"in_progress"},{"step":3,"status":"odd"}]}"#))
        let steps: [AgentSession.Step] = [
            .init(title: "One", state: .done), .init(title: "Two lines", state: .inProgress), .init(title: "", state: .pending)]
        #expect(parser.session?.steps == steps)
        for broken in ["{", "[]", #"{"plan":"x"}"#, #"{"plan":[1]}"#] {
            parser.feed(try call("update_plan", "arguments", broken))
            #expect(parser.session?.steps == steps)
        }
        parser.feed(try call("update_plan", "arguments", #"{"plan":[]}"#))
        #expect(parser.session?.steps.isEmpty == true)
        #expect(parser.session?.progress == nil)
    }

    @Test func planStepsInAScript() throws {
        let parser = CodexTranscript(fallbackID: "test")
        parser.feed(Data((start + "\n").utf8))
        parser.feed(try call("exec", "input", #"""
            const r = await tools.update_plan({explanation: "step: 'no', [a]", plan: [
              {step: "Say \"hi\" [x]", status: "completed"}, {"status": "in_progress", "step": 'It\'s {two}'},
              {step: `Three
                lines`, status: `pending`},
            ]});
            text({step: "no", status: "pending"});
            """#))
        let steps: [AgentSession.Step] = [
            .init(title: #"Say "hi" [x]"#, state: .done), .init(title: "It's {two}", state: .inProgress), .init(title: "Three lines", state: .pending)]
        #expect(parser.session?.steps == steps)
        #expect(parser.session?.activity == "Planning")
        for other in ["tools.update_plan({plan})", "tools.update_plan(", #"tools.x({plan: [{step: "no", status: "pending"}]})"#] {
            parser.feed(try call("exec", "input", other))
            #expect(parser.session?.steps == steps)
        }
    }
}

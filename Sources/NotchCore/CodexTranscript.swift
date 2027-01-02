import Foundation

public final class CodexTranscript {
    private let lines = TranscriptLines()
    private var id: String
    private var project = ""
    private var turn: String?
    private var total: Int?
    private var baseline: Int?
    /// Started by another session, which is the one to show.
    public private(set) var child = false
    public private(set) var desktop = false
    public private(set) var session: AgentSession?
    public private(set) var completion: TimeInterval?

    public init(fallbackID: String) { id = fallbackID }

    public func feed(_ chunk: Data) {
        completion = nil
        lines.feed(chunk, consume: parse)
    }

    /// The rows that follow are not the next ones, so the token count before them is unknown.
    public func skipAhead() { total = nil }

    private func parse(_ row: Record) {
        guard !child, let payload = row["payload"] as? Record else { return }
        let type = payload["type"] as? String
        switch row["type"] as? String {
        case "session_meta":
            child = payload["thread_source"] as? String == "subagent"
                || payload["source"] as? String == "subagent"
                || (payload["source"] as? Record)?["subagent"] != nil
                || payload["parent_thread_id"] is String
            if child { session = nil; return }
            id = payload["id"] as? String ?? id
            total = 0
            desktop = ["Codex Desktop", "codex_desktop"].contains(payload["originator"] as? String ?? "")
            fallthrough
        case "turn_context":
            if let cwd = payload["cwd"] as? String {
                project = (cwd as NSString).lastPathComponent
                session?.project = project
            }
        case "event_msg":
            switch type {
            case "task_started":
                guard let key = payload["turn_id"] as? String, key != turn,
                      let seconds = payload["started_at"] as? Double, seconds.isFinite else { return }
                turn = key
                baseline = total
                session = AgentSession(id: id, kind: .codex, project: project, phase: .working,
                    startedAt: Date(timeIntervalSince1970: seconds), tokens: 0, activity: "Thinking")
            case "task_complete", "turn_aborted":
                if let key = payload["turn_id"] as? String, key != turn { return }
                if type == "task_complete", let session {
                    completion = (timestamp(row) ?? Date()).timeIntervalSince(session.startedAt)
                }
                session = nil
                turn = nil
            case "token_count":
                guard let info = payload["info"] as? Record,
                      let usage = info["total_token_usage"] as? Record,
                      let count = usage["output_tokens"] as? Int, count >= 0 else { return }
                total = count
                if baseline == nil { baseline = count }
                session?.tokens = max(0, count - (baseline ?? 0))
            case "agent_message", "agent_reasoning": session?.activity = "Thinking"
            default: break
            }
        case "response_item" where session != nil:
            if type == "web_search_call" { session?.activity = "Searching the web"; return }
            guard type == "function_call" || type == "custom_tool_call",
                  let name = payload["name"] as? String else { return }
            session?.activity = activity(for: name)
            if name == "update_plan", let args = payload["arguments"] as? String,
               let input = try? JSONSerialization.jsonObject(with: Data(args.utf8)) as? Record,
               let plan = input["plan"] as? [Record] {
                session?.setPlan(plan.map { .init(title: $0["step"] as? String ?? "", state: .init($0["status"]) ?? .pending) })
            } else if name == "exec", let script = payload["input"] as? String, let plan = Self.plan(inScript: script) {
                session?.activity = activity(for: "update_plan")
                session?.setPlan(plan)
            }
        default: break
        }
    }

    /// Newer versions call their tools from JavaScript, as in `tools.update_plan({plan: [{step: "…", status: "pending"}]})`.
    /// `nil` unless the plan is written out in the call.
    private static func plan(inScript script: String) -> [AgentSession.Step]? {
        guard let call = script.range(of: "tools.update_plan(", options: .backwards) else { return nil }
        let field = /(\w+)["']?\s*:\s*("(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|`(?:[^`\\]|\\.)*`)|\]/.dotMatchesNewlines()
        var steps: [AgentSession.Step] = []
        var title: String?, state: AgentSession.Step.State?
        for match in script[call.upperBound...].matches(of: field) {
            // The end of the list.
            guard let key = match.1, let quoted = match.2 else { return steps.isEmpty ? nil : steps }
            let value = quoted.dropFirst().dropLast().replacing(/\\[nrt]/, with: " ").replacing(/\\(.)/) { $0.1 }
            switch key {
            case "step": title = String(value)
            case "status": state = .init(String(value)) ?? .pending
            default: continue
            }
            if let written = title, let known = state {
                steps.append(.init(title: written, state: known))
                (title, state) = (nil, nil)
            }
        }
        return nil
    }
}

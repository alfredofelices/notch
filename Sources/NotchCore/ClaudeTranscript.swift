import Foundation

typealias Record = [String: Any]

final class TranscriptLines {
    private var partial = Data()
    private var skipping = false

    /// Lines without `marker`, when given, are dropped before they are parsed.
    func feed(_ chunk: Data, where marker: Data? = nil, consume: (Record) -> Void) {
        var rest = chunk[...]
        while !rest.isEmpty {
            let end = rest.startIndex + rest.withUnsafeBytes { bytes in
                guard let start = bytes.baseAddress, let newline = memchr(start, 10, bytes.count)
                else { return bytes.count }
                return start.distance(to: newline)
            }
            if partial.count + end - rest.startIndex > 1_048_576 { skipping = true }
            if !skipping { partial.append(rest[..<end]) }
            guard end < rest.endIndex else { return }
            if !skipping, marker.map({ partial.range(of: $0) != nil }) ?? true, let row = try? JSONSerialization.jsonObject(with: partial) as? Record {
                consume(row)
            }
            partial.removeAll(keepingCapacity: true)
            skipping = false
            rest = rest[(end + 1)...]
        }
    }
}

func activity(for tool: String) -> String {
    switch tool {
    case "Read", "Glob", "Grep", "read_file", "list_dir", "grep_files": "Reading files"
    case "Edit", "Write", "NotebookEdit", "apply_patch": "Editing files"
    case "Bash", "exec_command", "write_stdin", "shell", "shell_command": "Running a command"
    case "WebSearch", "WebFetch", "web_search": "Searching the web"
    case "TodoWrite", "TaskCreate", "TaskUpdate", "EnterPlanMode", "ExitPlanMode", "update_plan": "Planning"
    case "Agent", "Task", "spawn_agent", "delegate_task": "Delegating"
    default: "Using a tool"
    }
}

extension AgentSession.Step.State {
    init?(_ status: Any?) {
        switch status as? String {
        case "pending": self = .pending
        case "in_progress": self = .inProgress
        case "completed": self = .done
        default: return nil
        }
    }
}

func timestamp(_ row: Record) -> Date? {
    guard let value = row["timestamp"] as? String else { return nil }
    return (try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        ?? (try? Date(value, strategy: .iso8601))
}

public struct ClaudeProcess: Decodable {
    public let pid: Int32
    public let sessionId: String
    public let cwd: String
    public let startedAt: Double
    public let statusUpdatedAt: Double?
    public let status: String?
    public let parentSessionId: String?
    public let parentPid: Int32?
    public let kind: String?

    public var phase: AgentSession.Phase? {
        guard parentSessionId == nil, parentPid == nil, kind != "subagent" else { return nil }
        switch status {
        case "busy": return .working
        case "waiting": return .needsInput
        default: return nil
        }
    }

    public var transcript: String? {
        guard cwd.hasPrefix("/"), !sessionId.isEmpty,
              sessionId.utf8.allSatisfy({ $0.isASCIIIdentifier || $0 == 45 }) else { return nil }
        let folder = String(decoding: cwd.utf16.map { unit -> UInt8 in
            guard let byte = UInt8(exactly: unit), byte.isASCIIIdentifier else { return 45 }
            return byte
        }, as: UTF8.self)
        return "\(folder)/\(sessionId).jsonl"
    }
}

private extension UInt8 {
    var isASCIIIdentifier: Bool { (48...57).contains(self) || (65...90).contains(self) || (97...122).contains(self) }
}

private struct PlanTask {
    var id: String
    /// The tool call that created it. Its result tells the real id.
    var call: String?
    var title = ""
    /// The title in the form for when it is in progress.
    var activeTitle = ""
    var state = AgentSession.Step.State.pending

    var step: AgentSession.Step {
        .init(title: state == .inProgress && !activeTitle.isEmpty ? activeTitle : title, state: state)
    }
}

public final class ClaudeTranscript {
    private let lines = TranscriptLines()
    private var usage: [String: Int] = [:]
    /// Lives on between turns, like the task list of Claude Code, but shows only once a turn touches it.
    private var tasks: [PlanTask] = []
    private var nextTask = 1
    public private(set) var session: AgentSession
    public private(set) var completed = false
    /// How long a turn took that ended in the last chunk because the next prompt began.
    public private(set) var completion: TimeInterval?
    private var completedAt: Date?
    /// Older rows belong to earlier turns.
    private var earliest: Date
    private var findsStart: Bool

    /// Pass `isUnderway` when the turn may have begun before the status last changed.
    public init(_ process: ClaudeProcess, isUnderway: Bool = false) {
        earliest = Date(timeIntervalSince1970: (isUnderway ? process.startedAt : process.statusUpdatedAt ?? process.startedAt) / 1000)
        findsStart = isUnderway
        session = AgentSession(id: process.sessionId, kind: .claudeCode,
            project: (process.cwd as NSString).lastPathComponent, phase: process.phase ?? .working,
            startedAt: Date(timeIntervalSince1970: (process.statusUpdatedAt ?? process.startedAt) / 1000),
            tokens: 0, activity: "Thinking")
    }

    public func setPhase(_ phase: AgentSession.Phase) { session.phase = phase }

    public func feed(_ chunk: Data) {
        completion = nil
        lines.feed(chunk, consume: parse)
    }

    /// Tool results, notes from the app and summaries are user rows too.
    private func isPrompt(_ row: Record, _ message: Record) -> Bool {
        guard row["type"] as? String == "user", row["isMeta"] as? Bool != true,
              row["isCompactSummary"] as? Bool != true else { return false }
        guard let blocks = message["content"] as? [Record] else { return message["content"] is String }
        return !blocks.isEmpty && !blocks.contains {
            $0["type"] as? String == "tool_result" || ($0["text"] as? String)?.hasPrefix("[Request interrupted") == true
        }
    }

    private func parse(_ row: Record) {
        guard row["isSidechain"] as? Bool != true, let message = row["message"] as? Record else { return }
        let date = timestamp(row)
        let blocks = message["content"] as? [Record] ?? []
        if isPrompt(row, message), tasks.allSatisfy({ $0.state == .done }) { tasks.removeAll() }
        if let date, date < earliest {
            _ = updatePlan(row, blocks)
            return
        }
        if let date, findsStart {
            session.startedAt = min(session.startedAt, date)
            findsStart = false
        }
        if let date, isPrompt(row, message) {
            if completed, let completedAt { completion = completedAt.timeIntervalSince(session.startedAt) }
            earliest = date
            session.startedAt = date
            session.tokens = 0
            session.setPlan([])
            session.activity = "Thinking"
            completed = false
            usage.removeAll()
            return
        }
        if updatePlan(row, blocks) { session.setPlan(tasks.map(\.step)) }
        guard row["type"] as? String == "assistant", let id = message["id"] as? String else { return }
        completed = message["stop_reason"] as? String == "end_turn"
        completedAt = date
        if let count = (message["usage"] as? Record)?["output_tokens"] as? Int,
           count > usage[id, default: 0], count <= Int.max - session.tokens {
            session.tokens += count - usage[id, default: 0]
            usage[id] = count
        }
        session.activity = "Thinking"
        for block in blocks where block["type"] as? String == "tool_use" {
            if let name = block["name"] as? String { session.activity = activity(for: name) }
        }
    }

    /// Whether a row changed the plan.
    private func updatePlan(_ row: Record, _ blocks: [Record]) -> Bool {
        var changed = false
        for block in blocks {
            switch block["type"] as? String {
            case "tool_use" where row["type"] as? String == "assistant":
                guard let name = block["name"] as? String, let input = block["input"] as? Record else { continue }
                if updatePlan(name, input, call: block["id"] as? String) { changed = true }
            case "tool_result":
                guard let call = block["tool_use_id"] as? String,
                      let index = tasks.firstIndex(where: { $0.call == call }) else { continue }
                if block["is_error"] as? Bool == true {
                    tasks.remove(at: index)
                    changed = true
                } else if let id = ((row["toolUseResult"] as? Record)?["task"] as? Record)?["id"] as? String {
                    tasks[index].id = id
                    if let number = Int(id), number < Int.max { nextTask = max(nextTask, number + 1) }
                }
            default: continue
            }
        }
        return changed
    }

    private func updatePlan(_ tool: String, _ input: Record, call: String?) -> Bool {
        switch tool {
        case "TodoWrite":
            guard let todos = input["todos"] as? [Record] else { return false }
            tasks = todos.enumerated().map { index, todo in
                PlanTask(id: String(index + 1), title: todo["content"] as? String ?? "",
                         activeTitle: todo["activeForm"] as? String ?? "", state: .init(todo["status"]) ?? .pending)
            }
        case "TaskCreate":
            tasks.append(PlanTask(id: String(nextTask), call: call, title: input["subject"] as? String ?? "",
                                  activeTitle: input["activeForm"] as? String ?? ""))
            nextTask += 1
        case "TaskUpdate":
            guard let id = input["taskId"] as? String else { return false }
            if input["status"] as? String == "deleted" {
                tasks.removeAll { $0.id == id }
                return true
            }
            let state = AgentSession.Step.State(input["status"])
            var index = tasks.lastIndex { $0.id == id }
            if index == nil, state != nil {
                // Created before the part of the transcript that was read.
                tasks.append(PlanTask(id: id))
                index = tasks.count - 1
            }
            guard let index else { return false }
            if let state { tasks[index].state = state }
            if let title = input["subject"] as? String { tasks[index].title = title }
            if let title = input["activeForm"] as? String { tasks[index].activeTitle = title }
        default: return false
        }
        return true
    }
}

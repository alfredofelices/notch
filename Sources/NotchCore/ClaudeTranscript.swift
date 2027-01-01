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

public final class ClaudeTranscript {
    private let lines = TranscriptLines()
    private var usage: [String: Int] = [:]
    private var tasks: [String: Bool] = [:]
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
        if let date, date < earliest { return }
        if let date, findsStart {
            session.startedAt = min(session.startedAt, date)
            findsStart = false
        }
        if let date, isPrompt(row, message) {
            if completed, let completedAt { completion = completedAt.timeIntervalSince(session.startedAt) }
            earliest = date
            session.startedAt = date
            session.tokens = 0
            session.progress = nil
            session.activity = "Thinking"
            completed = false
            usage.removeAll()
            tasks.removeAll()
            nextTask = 1
            return
        }
        guard row["type"] as? String == "assistant", let id = message["id"] as? String else { return }
        completed = message["stop_reason"] as? String == "end_turn"
        completedAt = date
        if let count = (message["usage"] as? Record)?["output_tokens"] as? Int,
           count > usage[id, default: 0], count <= Int.max - session.tokens {
            session.tokens += count - usage[id, default: 0]
            usage[id] = count
        }
        session.activity = "Thinking"
        for block in message["content"] as? [Record] ?? [] where block["type"] as? String == "tool_use" {
            guard let name = block["name"] as? String else { continue }
            session.activity = activity(for: name)
            guard let input = block["input"] as? Record else { continue }
            switch name {
            case "TodoWrite":
                guard let todos = input["todos"] as? [Record] else { continue }
                tasks = Dictionary(uniqueKeysWithValues: todos.enumerated().map {
                    (String($0.offset + 1), $0.element["status"] as? String == "completed")
                })
            case "TaskCreate":
                tasks[String(nextTask)] = false
                nextTask += 1
            case "TaskUpdate":
                guard let id = input["taskId"] as? String, let status = input["status"] as? String else { continue }
                tasks[id] = status == "deleted" ? nil : status == "completed"
            default: continue
            }
            session.progress = tasks.isEmpty ? nil : .init(done: tasks.values.filter { $0 }.count, total: tasks.count)
        }
    }
}

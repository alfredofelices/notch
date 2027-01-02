import Foundation

/// Something a coding assistant waits for: a permission, or answers to its questions.
/// Holds text from the conversation: only for the open island, never for the closed one, the lock screen, logs or disk.
public struct AgentRequest: Equatable, Identifiable, Sendable {
    public struct Permission: Equatable, Sendable {
        /// A short fixed phrase, such as "Run a command".
        public var action: String
        /// What exactly would happen: the whole command, path or address. Never cut, so the view must say when it does not fit.
        public var text: String
    }

    public struct Question: Equatable, Sendable {
        public struct Option: Equatable, Sendable {
            public var label: String
            public var detail: String
        }

        public var text: String
        public var options: [Option]
    }

    public enum Content: Equatable, Sendable {
        case permission(Permission)
        /// One or more, each with exactly one answer.
        case questions([Question])
    }

    public enum Answer: Equatable, Sendable {
        case allow, deny
        /// The label chosen for each question, in order.
        case choices([String])
    }

    public let id: UUID
    public let kind: AgentKind
    public let sessionID: String
    /// The last component of the working folder.
    public let project: String
    public let content: Content
    public let receivedAt: Date
    public let transcriptPath: String?
    public let tool: String
    /// The tool's input as JSON with sorted keys, to find the same call in the transcript and to send it back.
    public let input: Data

    /// Reads what a `PermissionRequest` hook is given. `nil` for anything that has to be answered in the assistant itself.
    public init?(hook data: Data, kind: AgentKind, id: UUID = UUID(), receivedAt: Date = .now) {
        guard let hook = try? JSONSerialization.jsonObject(with: data) as? Record,
              hook["hook_event_name"] as? String == "PermissionRequest",
              let session = hook["session_id"] as? String, let tool = hook["tool_name"] as? String,
              let input = hook["tool_input"] as? Record, let content = Self.content(of: tool, input),
              let encoded = Self.encode(input) else { return nil }
        self.id = id
        self.kind = kind
        sessionID = session
        project = (hook["cwd"] as? String).map { URL(filePath: $0).lastPathComponent } ?? ""
        self.content = content
        self.receivedAt = receivedAt
        transcriptPath = hook["transcript_path"] as? String
        self.tool = tool
        self.input = encoded
    }

    /// What the hook prints. `nil` when the answer does not fit the request.
    public func response(to answer: Answer) -> Data? {
        var decision: Record
        switch (answer, content) {
        case (.allow, .permission): decision = ["behavior": "allow"]
        case (.deny, _): decision = ["behavior": "deny", "message": "The user denied this from Notch."]
        case (.choices(let labels), .questions(let questions)):
            guard labels.count == questions.count,
                  zip(labels, questions).allSatisfy({ label, question in question.options.contains { $0.label == label } }),
                  var input = try? JSONSerialization.jsonObject(with: input) as? Record else { return nil }
            input["answers"] = Dictionary(zip(questions.map(\.text), labels), uniquingKeysWith: { first, _ in first })
            decision = ["behavior": "allow", "updatedInput": input]
        default: return nil
        }
        return Self.encode(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision] as Record])
    }

    public static func encode(_ value: [String: Any]) -> Data? {
        guard JSONSerialization.isValidJSONObject(value) else { return nil }
        return try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    private static func content(of tool: String, _ input: Record) -> Content? {
        func text(_ key: String) -> String? { (input[key] as? String).map(visible) }
        switch tool {
        case "AskUserQuestion": return questions(input)
        // Approving a plan also chooses how to go on, which only the assistant can ask.
        case "ExitPlanMode", "EnterPlanMode": return nil
        case "Bash":
            guard let command = text("command") else { return nil }
            // Anything else it asks for, such as leaving the sandbox, must be in sight too.
            let harmless: Set = ["command", "description", "timeout", "run_in_background"]
            let rest = input.filter { !harmless.contains($0.key) && ($0.value as? Bool) != false && !($0.value is NSNull) }
            let extra = rest.isEmpty ? "" : "\n" + visible(encode(rest).map { String(decoding: $0, as: UTF8.self) } ?? "")
            return .permission(.init(action: "Run a command", text: command + extra))
        // Codex sends the whole patch. Its files tell enough, as for the edits of Claude Code.
        case "apply_patch":
            let files = ((input["command"] ?? input["input"]) as? String ?? "").split(separator: "\n").compactMap { line in
                ["Add", "Update", "Delete"].first { line.hasPrefix("*** \($0) File: ") }
                    .map { "\($0) \(line.dropFirst("*** \($0) File: ".count))" }
            }
            return files.isEmpty ? nil : .permission(.init(action: "Edit files", text: visible(files.joined(separator: "\n")) + unseen))
        case "Edit", "MultiEdit", "NotebookEdit":
            return (text("file_path") ?? text("notebook_path")).map { .permission(.init(action: "Edit a file", text: $0 + unseen)) }
        case "Write": return text("file_path").map { .permission(.init(action: "Write a file", text: $0 + unseen)) }
        case "Read": return text("file_path").map { .permission(.init(action: "Read a file", text: $0)) }
        case "WebFetch": return text("url").map { .permission(.init(action: "Open a web page", text: $0)) }
        case "WebSearch": return text("query").map { .permission(.init(action: "Search the web", text: $0)) }
        default:
            guard let data = encode(input) else { return nil }
            return .permission(.init(action: "Use a tool", text: visible("\(tool) \(String(decoding: data, as: UTF8.self))")))
        }
    }

    /// A change rarely fits, so the user is told that the island does not show it.
    private static let unseen = "\n(changes not shown)"

    private static func questions(_ input: Record) -> Content? {
        guard let list = input["questions"] as? [Record], !list.isEmpty else { return nil }
        var questions: [Question] = []
        for item in list {
            guard item["multiSelect"] as? Bool != true, let text = item["question"] as? String,
                  let options = item["options"] as? [Record], (2...4).contains(options.count) else { return nil }
            let read = options.compactMap { option in
                (option["label"] as? String).map { Question.Option(label: $0, detail: option["description"] as? String ?? "") }
            }
            guard read.count == options.count, Set(read.map(\.label)).count == read.count else { return nil }
            questions.append(.init(text: text, options: read))
        }
        // Answers go by the text of their question.
        guard Set(questions.map(\.text)).count == questions.count else { return nil }
        return .questions(questions)
    }

    /// Spells out characters that could make a command look like another one.
    static func visible(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control where scalar != "\n" && scalar != "\t", .format, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator:
                result += "\\u{\(String(scalar.value, radix: 16))}"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}

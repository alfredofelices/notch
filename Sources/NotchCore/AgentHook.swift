import Foundation

public struct AgentHook: Sendable {
    private let path: String
    private let shellPath: String
    public let kind: AgentKind

    public init(socket: URL, kind: AgentKind = .claudeCode, home: URL = .homeDirectory) {
        self.kind = kind
        path = socket.path
        shellPath = path.hasPrefix(home.path + "/") ? "$HOME" + path.dropFirst(home.path.count) : path
    }

    private var quotedPath: String {
        let prefix = shellPath.hasPrefix("$HOME/") ? "$HOME" : ""
        let escaped = shellPath.dropFirst(prefix.count).map { "\\\"$`".contains($0) ? "\\" + String($0) : String($0) }.joined()
        return "\"\(prefix)\(escaped)\""
    }

    private var group: Record {
        let endpoint = kind == .codex ? "codex" : "claude"
        let timeout = kind == .codex ? 35 : 600
        let limit = kind == .codex ? 30 : 590
        let command = "/usr/bin/curl -s -m \(limit) -H Expect: --unix-socket \(quotedPath) --data-binary @- http://notch/\(endpoint) || true"
        let hook: Record = ["type": "command", "command": command, "timeout": timeout]
        return ["matcher": "*", "hooks": [hook]]
    }

    /// The trust reminder applies only to the same command, matcher and timeout.
    public var definition: Data {
        AgentRequest.encode(group) ?? Data()
    }

    private enum Failure: Error { case invalid }

    private func isOurs(_ hook: Record) throws -> Bool {
        guard let type = hook["type"] as? String else { throw Failure.invalid }
        guard type == "command" else { return false }
        guard let command = hook["command"] as? String else { throw Failure.invalid }
        let paths = [quotedPath, shellPath, path, "'\(shellPath)'", "'\(path)'", "\"\(path)\""]
        return paths.contains { value in
            let argument = NSRegularExpression.escapedPattern(for: value)
            return command.range(of: #"(?:^|\s)--unix-socket(?:\s+|=)"# + argument + #"(?:\s|$)"#,
                                 options: .regularExpression) != nil
        }
    }

    /// The original settings tell us which empty containers belong to the user.
    public func updating(_ data: Data, install: Bool, original: Data? = nil) throws -> Data {
        guard let previous = try JSONSerialization.jsonObject(with: data) as? Record,
              var events = (previous["hooks"] ?? Record()) as? Record,
              let groups = (events["PermissionRequest"] ?? []) as? [Record] else { throw Failure.invalid }
        var root = previous
        let hadHooks = root["hooks"] != nil
        let hadEvent = events["PermissionRequest"] != nil
        var kept: [Record] = []
        var insertion: Int?
        for var group in groups {
            guard (group["matcher"] ?? "") is String, let hooks = group["hooks"] as? [Record] else { throw Failure.invalid }
            let others = try hooks.filter { try !isOurs($0) }
            if hooks.count != others.count {
                if insertion == nil { insertion = kept.count }
                if others.isEmpty { continue }
                group["hooks"] = others
            }
            kept.append(group)
        }
        if install {
            kept.insert(group, at: insertion ?? kept.count)
        } else if insertion == nil { return data }

        let baseline = original.flatMap { try? JSONSerialization.jsonObject(with: $0) as? Record }
        let oldEvents = baseline?["hooks"] as? Record
        events["PermissionRequest"] = kept.isEmpty && oldEvents?["PermissionRequest"] == nil ? nil : kept
        root["hooks"] = events.isEmpty && oldEvents == nil ? nil : events
        if (previous as NSDictionary).isEqual(to: root) { return data }
        if let baseline, let original, AgentRequest.encode(baseline) == AgentRequest.encode(root) { return original }

        // Keep the user's formatting for the common case of adding one new key.
        if install, !hadEvent, var text = String(data: data, encoding: .utf8) {
            let pattern = hadHooks ? #""hooks"\s*:\s*\{"# : #"^\s*\{"#
            if let range = text.range(of: pattern, options: .regularExpression) {
                let key = hadHooks ? "PermissionRequest" : "hooks"
                let value: Any = hadHooks ? kept : events
                let entry = try JSONSerialization.data(withJSONObject: [key: value], options: .withoutEscapingSlashes)
                let index = range.upperBound
                let comma = text[index...].first(where: { !$0.isWhitespace }) == "}" ? "" : ","
                text.insert(contentsOf: String(decoding: entry.dropFirst().dropLast(), as: UTF8.self) + comma, at: index)
                if let result = verified(Data(text.utf8), root) { return result }
            }
        }
        let rewritten = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes])
        guard let result = verified(rewritten, root) else { throw Failure.invalid }
        return result
    }

    private func verified(_ data: Data, _ expected: Record) -> Data? {
        guard let value = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
              value.isEqual(to: expected) else { return nil }
        return data
    }
}

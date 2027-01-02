import Foundation

public struct ClaudeHook: Sendable {
    private let path: String
    private let shellPath: String

    public init(socket: URL, home: URL = .homeDirectory) {
        path = socket.path
        shellPath = path.hasPrefix(home.path + "/") ? "$HOME" + path.dropFirst(home.path.count) : path
    }

    private var quotedPath: String {
        let prefix = shellPath.hasPrefix("$HOME/") ? "$HOME" : ""
        let escaped = shellPath.dropFirst(prefix.count).map { "\\\"$`".contains($0) ? "\\" + String($0) : String($0) }.joined()
        return "\"\(prefix)\(escaped)\""
    }

    private var command: String {
        "/usr/bin/curl -s -m 590 -H Expect: --unix-socket \(quotedPath) --data-binary @- http://notch/claude || true"
    }

    private enum Failure: Error { case invalid }

    /// The original settings tell us which empty containers belong to the user.
    public func updating(_ data: Data, install: Bool, original: Data? = nil) throws -> Data {
        guard let previous = try JSONSerialization.jsonObject(with: data) as? Record,
              var events = (previous["hooks"] ?? Record()) as? Record,
              let groups = (events["PermissionRequest"] ?? []) as? [Record] else { throw Failure.invalid }
        var root = previous
        let hadHooks = root["hooks"] != nil
        let hadEvent = events["PermissionRequest"] != nil
        var kept: [Record] = []
        var found = false
        for var group in groups {
            guard (group["matcher"] ?? "") is String, let hooks = group["hooks"] as? [Record] else { throw Failure.invalid }
            let others = try hooks.filter { hook in
                guard let type = hook["type"] as? String else { throw Failure.invalid }
                guard type == "command" else { return true }
                guard let value = hook["command"] as? String else { throw Failure.invalid }
                guard value.contains("--unix-socket") else { return true }
                return ![quotedPath, shellPath, path].contains { socket in
                    [" ", "'", "\""].contains { prefix in
                        let token = prefix + socket
                        return value.hasSuffix(token) || [" ", "'", "\"", "\n"].contains { value.contains(token + $0) }
                    }
                }
            }
            if hooks.count != others.count {
                found = true
                if others.isEmpty { continue }
                group["hooks"] = others
            }
            kept.append(group)
        }
        if install {
            let hook: Record = ["type": "command", "command": command, "timeout": 600]
            kept.append(["matcher": "*", "hooks": [hook]] as Record)
        } else if !found { return data }

        let baseline = original.flatMap { try? JSONSerialization.jsonObject(with: $0) as? Record }
        let oldEvents = baseline?["hooks"] as? Record
        events["PermissionRequest"] = kept.isEmpty && oldEvents?["PermissionRequest"] == nil ? nil : kept
        root["hooks"] = events.isEmpty && oldEvents == nil ? nil : events
        if (previous as NSDictionary).isEqual(to: root) { return data }
        if let baseline, (baseline as NSDictionary).isEqual(to: root), let original { return original }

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

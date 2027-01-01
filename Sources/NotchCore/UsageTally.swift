import Foundation

/// Tokens a coding assistant wrote, and read to do so. Reading includes what it took from its cache.
public struct TokenUsage: Equatable, Sendable {
    public var written: Int
    public var read: Int

    public init(written: Int = 0, read: Int = 0) { (self.written, self.read) = (written, read) }

    public static func + (a: Self, b: Self) -> Self { Self(written: a.written + b.written, read: a.read + b.read) }
}

/// Adds up the tokens of one transcript by day. Feed it the file in order, in chunks of any size.
public final class UsageTally {
    /// One answer of Claude Code. It is written several times as it grows, and again in resumed sessions.
    public struct Answer: Equatable, Sendable {
        public let day: Date
        public let usage: TokenUsage
    }

    public let kind: AgentKind
    /// Claude Code's answers by their id, for the caller to count once across files.
    public private(set) var answers: [String: Answer] = [:]
    /// Codex's tokens, which belong to this file only.
    public private(set) var days: [Date: TokenUsage] = [:]

    private let calendar: Calendar
    private let lines = TranscriptLines()
    private var total: TokenUsage?

    public init(_ kind: AgentKind, calendar: Calendar = .current) { (self.kind, self.calendar) = (kind, calendar) }

    public func feed(_ data: Data) {
        // Most lines are conversation, which is skipped without being parsed.
        lines.feed(data, where: kind == .claudeCode ? Self.claudeMarker : Self.codexMarker) { row in
            guard let day = timestamp(row).map(calendar.startOfDay) else { return }
            kind == .claudeCode ? claude(row, day) : codex(row, day)
        }
    }

    private static let claudeMarker = Data(#""output_tokens""#.utf8)
    private static let codexMarker = Data(#""token_count""#.utf8)

    private func claude(_ row: Record, _ day: Date) {
        guard row["type"] as? String == "assistant", let message = row["message"] as? Record,
              let id = message["id"] as? String, let usage = message["usage"] as? Record else { return }
        let read = count(usage, "input_tokens") + count(usage, "cache_creation_input_tokens") + count(usage, "cache_read_input_tokens")
        let written = count(usage, "output_tokens")
        let old = answers[id]
        answers[id] = Answer(day: old?.day ?? day, usage: TokenUsage(
            written: max(written, old?.usage.written ?? 0), read: max(read, old?.usage.read ?? 0)))
    }

    private func codex(_ row: Record, _ day: Date) {
        guard let payload = row["payload"] as? Record, payload["type"] as? String == "token_count",
              let info = payload["info"] as? Record, let sum = info["total_token_usage"] as? Record else { return }
        let now = usage(sum)
        // A session that continues another starts with the sum of both.
        let new = if let total {
            TokenUsage(written: max(0, now.written - total.written), read: max(0, now.read - total.read))
        } else {
            (info["last_token_usage"] as? Record).map(usage) ?? now
        }
        total = now
        days[day, default: TokenUsage()] = days[day, default: TokenUsage()] + new
    }

    private func usage(_ record: Record) -> TokenUsage {
        TokenUsage(written: count(record, "output_tokens"), read: count(record, "input_tokens"))
    }

    private func count(_ record: Record, _ key: String) -> Int { min(max(0, record[key] as? Int ?? 0), 1_000_000_000_000) }
}

import Foundation
import NotchCore
import Observation

struct DayUsage: Equatable, Identifiable {
    let day: Date
    var tokens: [AgentKind: TokenUsage] = [:]

    var id: Date { day }
    var total: TokenUsage { tokens.values.reduce(TokenUsage(), +) }

    mutating func add(_ usage: TokenUsage, by kind: AgentKind) {
        tokens[kind] = (tokens[kind] ?? TokenUsage()) + usage
    }
}

/// Tokens of the last seven days, from the files that Claude Code and Codex keep. Reads only when asked to.
@MainActor @Observable final class UsageMonitor {
    /// Oldest first, today last. Empty until the first reading.
    private(set) var week: [DayUsage] = []
    let isAvailable = UsageReader.roots.contains { FileManager.default.fileExists(atPath: $0.path) }
    @ObservationIgnored private let reader = UsageReader()

    func refresh() async {
        let week = await reader.week()
        if week != self.week { self.week = week }
    }

    func forget() {
        week = []
        Task { await reader.forget() }
    }
}

private actor UsageReader {
    static let roots: [(path: String, kind: AgentKind)] = [
        (NSHomeDirectory() + "/.claude/projects", .claudeCode),
        (NSHomeDirectory() + "/.codex/sessions", .codex),
        (NSHomeDirectory() + "/.codex/archived_sessions", .codex),
    ]

    private struct File {
        let tally: UsageTally
        var offset: UInt64 = 0
    }

    /// By file name, as Codex moves a finished session to another folder.
    private var files: [String: File] = [:]

    func forget() { files = [:] }

    func week() -> [DayUsage] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        guard let first = days.first else { return [] }

        var seen = Set<String>()
        for root in Self.roots {
            let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
            let folder = FileManager.default.enumerator(at: URL(fileURLWithPath: root.path), includingPropertiesForKeys: keys)
            while let url = folder?.nextObject() as? URL {
                guard !Task.isCancelled else { break }
                guard url.pathExtension == "jsonl", let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true, let size = values.fileSize,
                      let modified = values.contentModificationDate, modified >= first else { continue }
                let name = root.kind == .codex ? url.lastPathComponent : url.path
                seen.insert(name)
                read(url, size: UInt64(size), name: name, kind: root.kind)
            }
        }
        if !Task.isCancelled { files = files.filter { seen.contains($0.key) } }

        var result = Dictionary(uniqueKeysWithValues: days.map { ($0, DayUsage(day: $0)) })
        var answers: [String: UsageTally.Answer] = [:]
        for file in files.values {
            for (day, usage) in file.tally.days { result[day]?.add(usage, by: .codex) }
            answers.merge(file.tally.answers) { $0.usage.written >= $1.usage.written ? $0 : $1 }
        }
        for answer in answers.values { result[answer.day]?.add(answer.usage, by: .claudeCode) }
        return days.compactMap { result[$0] }
    }

    private func read(_ url: URL, size: UInt64, name: String, kind: AgentKind) {
        var file = files[name] ?? File(tally: UsageTally(kind))
        if size < file.offset { file = File(tally: UsageTally(kind)) }
        guard size > file.offset, let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: file.offset)) != nil else { return }
        while file.offset < size, !Task.isCancelled {
            let isDone = autoreleasepool {
                guard let data = try? handle.read(upToCount: 1 << 20), !data.isEmpty else { return true }
                file.offset += UInt64(data.count)
                file.tally.feed(data)
                return false
            }
            if isDone { break }
        }
        files[name] = file
    }
}

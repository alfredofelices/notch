import CoreServices
import Foundation
import NotchCore

private final class Tail<Parser>: @unchecked Sendable {
    private var inode: ino_t?
    private var offset: Int64 = 0
    private var skipping = false
    private(set) var parser: Parser?
    var lastWrite = Date.distantPast
    init(_ initial: Parser? = nil) { parser = initial }
    var exit: DispatchSourceProcess?
    var expiry: DispatchWorkItem?
    private var writes: DispatchSourceFileSystemObject?
    private var pending = false

    deinit { exit?.cancel(); expiry?.cancel(); writes?.cancel() }

    // FSEvents may batch modifications until the writer closes its descriptor.
    func follow(_ path: String, on queue: DispatchQueue, changed: @escaping @Sendable () -> Void) {
        guard writes == nil else { return }
        let fd = open(path, O_EVTONLY | O_NOFOLLOW)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: queue)
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            guard let self, !self.pending else { return }
            self.pending = true
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.writes != nil else { return }
                self.pending = false
                changed()
            }
        }
        writes = source
        source.resume()
    }

    func unfollow() {
        writes?.cancel()
        writes = nil
        pending = false
    }

    @discardableResult
    func read(_ path: String, make: () -> Parser, feed: (Parser, Data) -> Void,
              findStart: ((FileHandle, Int64, Parser) -> Int64)? = nil) -> Bool {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return false }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return false }
        if inode != info.st_ino || info.st_size < offset {
            if inode != nil || parser == nil { parser = make() }
            unfollow()
            inode = info.st_ino
            offset = max(0, info.st_size - 1_048_576)
            if offset > 0, let findStart, let parser { offset = findStart(file, info.st_size, parser) }
            skipping = offset > 0
        }
        guard let parser else { return false }
        do {
            try file.seek(toOffset: UInt64(offset))
            while offset < info.st_size {
                let isDone = try autoreleasepool {
                    guard var data = try file.read(upToCount: min(65536, Int(info.st_size - offset))), !data.isEmpty else { return true }
                    offset += Int64(data.count)
                    if skipping {
                        guard let end = data.firstIndex(of: 10) else { return false }
                        data = data[(end + 1)...]
                        skipping = false
                    }
                    feed(parser, data)
                    return false
                }
                if isDone { break }
            }
            return true
        } catch { return false }
    }
}

/// All mutable state, including FSEvents callbacks, belongs to queue.
final class AgentReader: @unchecked Sendable {
    typealias Publish = @MainActor @Sendable (AgentReader, [AgentSession], [String: pid_t], [Notice]) -> Void
    private let publish: Publish
    private let queue = DispatchQueue(label: "notch.agents", qos: .utility)
    private let claude = NSHomeDirectory() + "/.claude/sessions"
    private let projects = NSHomeDirectory() + "/.claude/projects"
    private let codex = NSHomeDirectory() + "/.codex/sessions"
    private var stream: FSEventStreamRef?
    private var processes: [pid_t: Tail<ClaudeTranscript>] = [:]
    private var rolls: [String: Tail<CodexTranscript>] = [:]
    private var notices: [Notice] = []
    private var initial = true

    init(publish: @escaping Publish) { self.publish = publish }

    func start() {
        queue.async { [self] in
            watch()
            discover()
            initial = false
            update()
        }
    }

    func stop() {
        queue.async { [self] in
            if let stream {
                FSEventStreamStop(stream)
                FSEventStreamInvalidate(stream)
                FSEventStreamRelease(stream)
                self.stream = nil
            }
            processes.removeAll()
            rolls.removeAll()
        }
    }

    private func watch() {
        var roots = Set<String>()
        for var path in [claude, projects, codex] {
            while !FileManager.default.fileExists(atPath: path) && path != "/" {
                path = (path as NSString).deletingLastPathComponent
            }
            roots.insert(path)
        }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: { _ = Unmanaged<AgentReader>.fromOpaque($0!).retain(); return $0 },
            release: { Unmanaged<AgentReader>.fromOpaque($0!).release() }, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, context, count, paths, flags, _ in
            guard let context else { return }
            let reader = Unmanaged<AgentReader>.fromOpaque(context).takeUnretainedValue()
            let strings = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            var changed = Set<String>()
            var rescan = false
            for i in 0..<count {
                if flags[i] & UInt32(kFSEventStreamEventFlagMustScanSubDirs) != 0 { rescan = true }
                let path = String(cString: strings[i])
                if path.hasPrefix(reader.claude) || path.hasPrefix(reader.projects) || path.hasPrefix(reader.codex) {
                    changed.insert(path)
                }
            }
            if rescan { reader.discover() }
            if rescan || !changed.isEmpty { reader.refresh(changed) }
        }, &context, Array(roots) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1, UInt32(kFSEventStreamCreateFlagFileEvents))
        if let stream {
            FSEventStreamSetDispatchQueue(stream, queue)
            FSEventStreamStart(stream)
        }
    }

    private func discover() {
        refreshClaude()
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy/MM/dd"
        for day in [Date(), Date(timeIntervalSinceNow: -86400)] {
            let folder = codex + "/" + format.string(from: day)
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] {
                refreshCodex(folder + "/" + name)
            }
        }
    }

    private func refresh(_ paths: Set<String>) {
        guard stream != nil else { return }
        if paths.contains(where: { $0 == claude || $0.hasPrefix(claude + "/") ||
            ($0.hasPrefix(projects + "/") && $0.hasSuffix(".jsonl")) }) {
            refreshClaude()
        }
        for path in paths where path.hasPrefix(codex + "/") { refreshCodex(path) }
        update()
    }

    private func processRecord(_ path: String) -> ClaudeProcess? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              let data = try? file.read(upToCount: 65536) else { return nil }
        return try? JSONDecoder().decode(ClaudeProcess.self, from: data)
    }

    private func refreshClaude() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: claude)) ?? []
        var alive = Set<pid_t>()
        for name in names where name.hasSuffix(".json") {
            guard let pid = pid_t(name.dropLast(5)), pid > 1, let info = processInfo(pid),
                  let record = processRecord(claude + "/" + name),
                  record.pid == pid, let relative = record.transcript,
                  Double(info.kp_proc.p_starttime.tv_sec) <= record.startedAt / 1000 + 1 else { continue }
            let path = projects + "/" + relative
            let old = processes[pid]?.parser?.session
            guard let phase = record.phase else {
                if record.status == "idle", let old, let tail = processes[pid], old.id == record.sessionId,
                   tail.read(path, make: { ClaudeTranscript(record) }, feed: { $0.feed($1) }),
                   tail.parser?.completed == true {
                    done(.claudeCode, Date().timeIntervalSince(old.startedAt))
                }
                continue
            }
            alive.insert(pid)
            if old?.id != record.sessionId {
                let tail = Tail(ClaudeTranscript(record, isUnderway: initial))
                let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: queue)
                source.setEventHandler { [weak self, weak tail] in
                    guard let self, self.processes[pid] === tail else { return }
                    self.processes[pid] = nil
                    self.update()
                }
                tail.exit = source
                processes[pid] = tail
                source.resume()
            }
            guard let tail = processes[pid] else { continue }
            let wasActive = old?.id == record.sessionId
            tail.read(path, make: { ClaudeTranscript(record) }, feed: { parser, data in
                parser.feed(data)
                if wasActive, let duration = parser.completion { done(.claudeCode, duration) }
            })
            tail.follow(path, on: queue) { [weak self] in self?.refresh([path]) }
            tail.parser?.setPhase(phase)
            if !initial, phase == .needsInput, old?.phase != phase { notices.append(.agentNeedsInput(.claudeCode)) }
        }
        processes = processes.filter { alive.contains($0.key) }
    }

    private func refreshCodex(_ path: String) {
        let name = (path as NSString).lastPathComponent
        guard name.hasPrefix("rollout-"), name.hasSuffix(".jsonl") else { return }
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { rolls[path] = nil; return }
        let modified = Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec))
        guard modified.timeIntervalSinceNow > -86400, rolls[path] != nil || rolls.count < 64 else { rolls[path] = nil; return }
        let tail = rolls[path] ?? Tail<CodexTranscript>()
        let previous = tail.parser
        let wasActive = previous?.session != nil
        guard tail.read(path, make: { CodexTranscript(fallbackID: String(name.dropLast(6).suffix(36))) },
                        feed: { parser, data in
            parser.feed(data)
            if wasActive, previous === parser, let duration = parser.completion { done(.codex, duration) }
        }, findStart: Self.startOfCodexTurn) else { rolls[path] = nil; return }
        rolls[path] = tail
        tail.lastWrite = modified
        tail.expiry?.cancel()
        guard tail.parser?.child == false else { tail.unfollow(); return }
        // Kept between turns, as Codex leaves the file open.
        tail.follow(path, on: queue) { [weak self] in self?.refresh([path]) }
        let delay = modified.timeIntervalSinceNow + Self.quietLimit
        guard tail.parser?.session != nil, delay > 0 else { return }
        let expiry = DispatchWorkItem { [weak self] in self?.update() }
        tail.expiry = expiry
        queue.asyncAfter(deadline: .now() + min(Self.quietLimit, delay) + 1, execute: expiry)
    }

    /// Codex does not say when it is killed, so a silent session is hidden until it writes again.
    private static let quietLimit: TimeInterval = 900

    /// Long turns begin far from the end of the file. Who the session belongs to is in its first line.
    private static func startOfCodexTurn(_ file: FileHandle, size: Int64, parser: CodexTranscript) -> Int64 {
        let chunk: Int64 = 1_048_576, overlap: Int64 = 64
        try? file.seek(toOffset: 0)
        if let head = try? file.read(upToCount: 262_144), let end = head.firstIndex(of: 10) {
            parser.feed(head[...end])
            parser.skipAhead()
        }
        let marker = Data("\"task_started\"".utf8)
        var start = size - chunk
        while true {
            let found: Int64? = autoreleasepool {
                try? file.seek(toOffset: UInt64(start))
                guard let data = try? file.read(upToCount: Int(chunk + overlap)),
                      let range = data.range(of: marker, options: .backwards) else { return nil }
                return start + Int64(range.lowerBound - data.startIndex)
            }
            if let found { return max(0, found - 4096) }
            guard start > 0, size - start < 64 * chunk else { return size - chunk }
            start = max(0, start - chunk)
        }
    }

    private func done(_ kind: AgentKind, _ duration: TimeInterval) {
        if !initial && duration >= 15 { notices.append(.agentDone(kind, took: duration)) }
    }

    private func update() {
        var sessions: [AgentSession] = []
        var hosts: [String: pid_t] = [:]
        for (pid, tail) in processes {
            guard let session = tail.parser?.session else { continue }
            sessions.append(session)
            hosts[session.id] = pid
        }
        for tail in rolls.values where tail.lastWrite.timeIntervalSinceNow > -Self.quietLimit {
            guard let parser = tail.parser, let session = parser.session else { continue }
            sessions.append(session)
            if parser.desktop { hosts[session.id] = 0 }
        }
        sessions.sort {
            if $0.phase != $1.phase { return $0.phase == .needsInput }
            if $0.startedAt != $1.startedAt { return $0.startedAt < $1.startedAt }
            return $0.id < $1.id
        }
        // Two processes can have the same session open.
        var seen = Set<String>()
        sessions = sessions.filter { seen.insert($0.id).inserted }
        DispatchQueue.main.async { [sessions, hosts, notices] in self.publish(self, sessions, hosts, notices) }
        notices.removeAll()
    }
}

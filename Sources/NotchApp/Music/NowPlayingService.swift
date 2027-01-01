import AppKit
import ImageIO
import NotchCore
import Observation
import os

@MainActor @Observable final class NowPlayingService: NowPlayingSource {
    private(set) var track: Track?
    private(set) var artwork: NSImage?
    private(set) var health: SourceHealth = .starting

    @ObservationIgnored private var stream: Task<Void, Never>?
    @ObservationIgnored private var wake: NSObjectProtocol?
    @ObservationIgnored private var adapter: Adapter?
    @ObservationIgnored private var artworkUpdate: Task<Void, Never>?
    @ObservationIgnored private var lastCommand: Task<Void, Never>?

    func start() {
        guard stream == nil else { return }
        guard let adapter = Adapter(bundle: .main) else {
            health = .unavailable
            return
        }
        self.adapter = adapter
        wake = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stop()
                self?.start()
            }
        }
        health = .starting
        stream = Task { [weak self] in
            var backoff = RestartBackoff()
            var failures = 0
            while !Task.isCancelled {
                for await track in adapter.run(["stream", "--micros", "--debounce=50"]) {
                    guard !Task.isCancelled else { return }
                    failures = 0
                    backoff.reset()
                    self?.health = .healthy
                    self?.publish(track)
                }
                guard !Task.isCancelled else { return }
                self?.publish(nil)
                failures += 1
                if failures >= 3 { self?.health = .unavailable }
                try? await Task.sleep(for: .seconds(backoff.next()))
            }
        }
    }

    func stop() {
        if let wake { NSWorkspace.shared.notificationCenter.removeObserver(wake) }
        wake = nil
        stream?.cancel()
        stream = nil
        adapter = nil
        publish(nil)
    }

    private func publish(_ next: Track?) {
        let changed = next?.artwork != track?.artwork
        track = next
        guard changed else { return }
        artworkUpdate?.cancel()
        guard let data = next?.artwork else {
            clearArtwork(after: next == nil ? .zero : .milliseconds(600))
            return
        }
        // The previous art stays until the new one is ready, so skipping never flashes the placeholder.
        artworkUpdate = Task { [weak self] in
            let image = await Task.detached(priority: .utility) {
                guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil as CGImage? }
                return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: 256
                ] as CFDictionary)
            }.value
            guard !Task.isCancelled, let self, track?.artwork == data else { return }
            artwork = image.map { NSImage(cgImage: $0, size: .zero) }
        }
    }

    /// Players often send a new title before its art.
    private func clearArtwork(after delay: Duration) {
        guard delay > .zero else {
            artwork = nil
            return
        }
        artworkUpdate = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, track?.artwork == nil else { return }
            artwork = nil
        }
    }

    func togglePlayPause() { command(["send", "2"]) }
    func next() { command(["send", "4"]) }
    func previous() { command(["send", "5"]) }

    func seek(to seconds: TimeInterval) {
        guard seconds.isFinite, let duration = track?.duration,
              let micros = Int64(exactly: (min(duration, max(0, seconds)) * 1e6).rounded()) else { return }
        command(["seek", String(micros)])
    }

    private func command(_ arguments: [String]) {
        guard let adapter else { return }
        // One at a time, so a seek cannot land after the skip that followed it. The limit keeps one
        // stuck command from blocking the rest.
        let previous = lastCommand
        lastCommand = Task {
            await previous?.value
            await withTaskGroup(of: Void.self) { group in
                group.addTask { for await _ in adapter.run(arguments) {} }
                group.addTask { try? await Task.sleep(for: .seconds(3)) }
                await group.next()
                group.cancelAll()
            }
        }
    }
}

private struct Adapter: Sendable {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Notch", category: "MediaRemote")
    private let paths: [String]

    init?(bundle: Bundle) {
        guard let script = bundle.url(forResource: "mediaremote-adapter", withExtension: "pl"),
              let framework = bundle.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework"),
              FileManager.default.fileExists(atPath: framework.appendingPathComponent("MediaRemoteAdapter").path)
        else { return nil }
        paths = [script.path, framework.path]
    }

    // Fork before exec so even a crash during launch closes the watchdog pipe.
    // The adapter keeps its PID across exec. Never signal a reaped/reused PID.
    private static let bootstrap = #"""
    use strict;
    my $adapter = $$;
    my $pid = fork();
    die unless defined $pid;
    if (!$pid) {
        close STDOUT;
        close STDERR;
        $0 = "Notch media watchdog";
        while (1) {
            my $read = sysread(STDIN, my $byte, 1);
            last if defined $read ? !$read : !$!{EINTR};
        }
        kill 9, $adapter if getppid() == $adapter;
        exit 0;
    }
    open STDIN, "<", "/dev/null" or die;
    exec { "/usr/bin/perl" } "/usr/bin/perl", @ARGV;
    die;
    """#

    func run(_ arguments: [String]) -> AsyncStream<Track?> {
        // Every value is the complete state, so only the newest matters.
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let lifetime = Pipe()
            let isOver = OSAllocatedUnfairLock(initialState: false)
            continuation.onTermination = { _ in
                isOver.withLock {
                    $0 = true
                    try? lifetime.fileHandleForWriting.close()
                }
            }
            DispatchQueue.global(qos: .utility).async {
                defer { continuation.finish() }
                let process = Process()
                let output = Pipe()
                let errors = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
                process.arguments = ["-e", Self.bootstrap, "--"] + paths + arguments
                process.standardInput = lifetime
                process.standardOutput = output
                process.standardError = errors
                let started = isOver.withLockUnchecked { isOver in
                    guard !isOver else { return false }
                    do {
                        try process.run()
                        return true
                    } catch {
                        Self.log.error("Could not start media adapter")
                        return false
                    }
                }
                guard started else { return }
                DispatchQueue.global(qos: .utility).async {
                    let stderr = errors.fileHandleForReading
                    while case let chunk = stderr.availableData, !chunk.isEmpty {
                        Self.log.error("Adapter emitted \(chunk.count) bytes on stderr")
                    }
                }
                var buffer = Data()
                var reducer = NowPlayingReducer()
                let stdout = output.fileHandleForReading
                while case let chunk = stdout.availableData, !chunk.isEmpty {
                    var start = chunk.startIndex
                    for newline in chunk.indices where chunk[newline] == 10 {
                        buffer.append(chunk[start..<newline])
                        if reducer.consume(line: buffer) { continuation.yield(reducer.track) }
                        buffer.removeAll(keepingCapacity: true)
                        start = chunk.index(after: newline)
                    }
                    buffer.append(chunk[start...])
                }
                process.waitUntilExit()
            }
        }
    }
}

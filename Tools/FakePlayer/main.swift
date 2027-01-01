// A stand-in music app for testing: plays silence, publishes now playing information and
// appends every remote command it receives to a log file.
//
//   FakePlayer <log-path> [--seconds N] [--live]
//
// --seconds N  quit after N seconds (default 45)
// --live       publish a live stream, with no duration

import AppKit
import AVFoundation
import MediaPlayer

struct Options {
    var logURL: URL
    var seconds: TimeInterval = 45
    var isLive = false

    init?(_ arguments: [String]) {
        var rest = arguments.dropFirst()
        guard let path = rest.popFirst(), !path.hasPrefix("--") else { return nil }
        logURL = URL(fileURLWithPath: path)
        while let argument = rest.popFirst() {
            switch argument {
            case "--live":
                isLive = true
            case "--seconds":
                guard let value = rest.popFirst().flatMap(Double.init), value.isFinite, value > 0 else { return nil }
                seconds = value
            default:
                return nil
            }
        }
    }
}

/// Built outside the main actor because the system asks for the image on its own queue.
nonisolated func makeArtwork() -> MPMediaItemArtwork {
    let size = NSSize(width: 64, height: 64)
    return MPMediaItemArtwork(boundsSize: size) { @Sendable _ in
        NSImage(size: size, flipped: false) { rect in
            NSColor.systemTeal.setFill()
            rect.fill()
            return true
        }
    }
}

@MainActor final class FakePlayer {
    private let log: FileHandle
    private let isLive: Bool
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var track = 1
    private var isPlaying = true
    private var position: TimeInterval = 10

    init(options: Options) throws {
        FileManager.default.createFile(atPath: options.logURL.path, contents: nil)
        log = try FileHandle(forWritingTo: options.logURL)
        isLive = options.isLive
    }

    func start() throws {
        try playSilence()
        registerCommands()
        publish()
        write("ready")
    }

    /// The system only treats an app as a player while it is producing audio.
    private func playSilence() throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100),
              let channels = buffer.floatChannelData
        else { throw CocoaError(.featureUnsupported) }
        buffer.frameLength = buffer.frameCapacity
        for channel in 0..<Int(format.channelCount) {
            channels[channel].update(repeating: 0, count: Int(buffer.frameLength))
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        node.scheduleBuffer(buffer, at: nil, options: .loops)
        node.play()
    }

    private func registerCommands() {
        let center = MPRemoteCommandCenter.shared()
        on(center.playCommand, "play") { $0.isPlaying = true }
        on(center.pauseCommand, "pause") { $0.isPlaying = false }
        on(center.togglePlayPauseCommand, "toggle") { $0.isPlaying.toggle() }
        on(center.nextTrackCommand, "next") { $0.track += 1; $0.position = 0 }
        on(center.previousTrackCommand, "previous") { $0.track -= 1; $0.position = 0 }

        center.changePlaybackPositionCommand.isEnabled = !isLive
        guard !isLive else { return }
        _ = center.changePlaybackPositionCommand.addTarget { @Sendable [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            DispatchQueue.main.async {
                self?.handle("seek") { $0.position = position }
                self?.write("pos \(position)")
            }
            return .success
        }
    }

    private func on(_ command: MPRemoteCommand, _ name: String, _ change: @escaping @MainActor @Sendable (FakePlayer) -> Void) {
        command.isEnabled = true
        _ = command.addTarget { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.handle(name, change) }
            return .success
        }
    }

    private func handle(_ name: String, _ change: @MainActor (FakePlayer) -> Void) {
        write(name)
        change(self)
        publish()
    }

    private func publish() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: "Test Song \(track)",
            MPMediaItemPropertyArtist: "Test Artist",
            MPMediaItemPropertyAlbumTitle: "Test Album",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPMediaItemPropertyArtwork: makeArtwork(),
        ]
        if isLive {
            info[MPNowPlayingInfoPropertyIsLiveStream] = true
        } else {
            info[MPMediaItemPropertyPlaybackDuration] = 200.0
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    private func write(_ line: String) {
        log.write(Data((line + "\n").utf8))
    }
}

guard let options = Options(CommandLine.arguments) else {
    FileHandle.standardError.write(Data("usage: FakePlayer <log-path> [--seconds N] [--live]\n".utf8))
    exit(2)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let player = try FakePlayer(options: options)
try player.start()
Timer.scheduledTimer(withTimeInterval: options.seconds, repeats: false) { _ in exit(0) }
app.run()

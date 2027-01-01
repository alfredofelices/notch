import AppKit
import AVFoundation
import Observation

struct Recording: Identifiable, Equatable, Sendable {
    let url: URL
    let date: Date
    let length: TimeInterval
    var id: URL { url }
}

/// Records the microphone to files in the Music folder, and plays them back. Uses the microphone only while recording.
@MainActor @Observable final class VoiceRecorder: NSObject {
    private(set) var startedAt: Date?
    private(set) var recordings: [Recording] = []
    private(set) var playing: URL?
    /// Short, for the user.
    private(set) var problem: String?
    private(set) var isDenied = false
    /// Loudness from 0 to 1, newest last. Only kept up while the page is on screen.
    private(set) var levels = Array(repeating: 0.0, count: 26)

    var isRecording: Bool { startedAt != nil }

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private let folder: URL

    init(folder: URL = .musicDirectory.appending(path: "Notch Recordings")) {
        self.folder = folder
        super.init()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
    }

    @objc private func willSleep() { stop() }

    func toggle() { isRecording ? stop() : start() }

    private func start() {
        guard !isAsking else { return }
        problem = nil
        isAsking = true
        Task {
            // macOS asks the first time only.
            isDenied = !(await AVCaptureDevice.requestAccess(for: .audio))
            isAsking = false
            if !isDenied { record() }
        }
    }

    private func record() {
        stopPlaying()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let now = Date.now
            let recorder = try AVAudioRecorder(url: newFile(at: now), settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000,
            ])
            recorder.delegate = self
            recorder.isMeteringEnabled = true
            guard recorder.record() else { throw CocoaError(.fileWriteUnknown) }
            self.recorder = recorder
            levels = levels.map { _ in 0 }
            startedAt = now
        } catch {
            NSLog("Could not record: %@", String(describing: error))
            problem = "Could not start recording"
        }
    }

    private func newFile(at date: Date) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return folder.appending(path: "Recording \(formatter.string(from: date)).m4a")
    }

    func stop() {
        guard let recorder else { return }
        self.recorder = nil
        recorder.delegate = nil
        recorder.stop()
        startedAt = nil
        Task { await reload() }
    }

    /// Called while the page shows a recording in progress.
    func measure() {
        guard let recorder else { return }
        recorder.updateMeters()
        // Speech into a laptop sits between about -50 and -10 decibels.
        let level = min(1, max(0, (Double(recorder.averagePower(forChannel: 0)) + 50) / 42))
        levels = levels.dropFirst() + [level]
    }

    func reload() async {
        let folder = folder
        let found = await Task.detached {
            let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
            return urls.filter { $0.pathExtension == "m4a" }
                .compactMap { url in
                    (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate).map { (url, $0) }
                }
                .sorted { $0.1 > $1.1 }.prefix(3)
                .compactMap { url, date in
                    // The file being recorded cannot be opened yet.
                    (try? AVAudioPlayer(contentsOf: url)).map { Recording(url: url, date: date, length: $0.duration) }
                }
        }.value
        if found != recordings { recordings = found }
    }

    func togglePlaying(_ recording: Recording) {
        let wasPlaying = playing == recording.url
        stopPlaying()
        guard !wasPlaying, !isRecording else { return }
        player = try? AVAudioPlayer(contentsOf: recording.url)
        player?.delegate = self
        if player?.play() == true { playing = recording.url } else { problem = "Could not play it" }
    }

    private func stopPlaying() {
        player?.stop()
        player = nil
        playing = nil
    }

    func delete(_ recording: Recording) {
        if playing == recording.url { stopPlaying() }
        do {
            try FileManager.default.trashItem(at: recording.url, resultingItemURL: nil)
        } catch {
            problem = "Could not delete it"
        }
        Task { await reload() }
    }

    func showFolder() {
        if let newest = recordings.first { NSWorkspace.shared.activateFileViewerSelecting([newest.url]) }
    }

    func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }

    func shutDown() {
        stop()
        stopPlaying()
    }
}

extension VoiceRecorder: AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    /// Only reached when recording ends by itself, such as when the disk is full or the microphone goes away.
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let ended = ObjectIdentifier(recorder)
        Task { @MainActor in
            guard let current = self.recorder, ObjectIdentifier(current) == ended else { return }
            stop()
            problem = "Recording stopped early"
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor in
            if let current = self.player, ObjectIdentifier(current) == ended { stopPlaying() }
        }
    }
}

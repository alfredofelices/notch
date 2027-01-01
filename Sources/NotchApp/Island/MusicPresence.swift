import Foundation
import NotchCore
import Observation

/// Decides whether the closed islands show music, including leaving a while after a pause.
@MainActor @Observable final class MusicPresence {
    private(set) var isShown = false
    @ObservationIgnored private let source: any NowPlayingSource
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var pausedSince: Date?
    @ObservationIgnored private var hasPlayed = false
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var isClosed = false

    init(source: any NowPlayingSource, preferences: Preferences) {
        self.source = source
        self.preferences = preferences
        observe()
    }

    func close() {
        isClosed = true
        expiry?.cancel()
    }

    /// Observation reports only the next change, and before it happens, so read again on the next turn.
    private func observe() {
        guard !isClosed else { return }
        let (track, _) = withObservationTracking { (source.track, preferences.pausedMusic) } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        update(isPlaying: track?.isPlaying)
    }

    private func update(isPlaying: Bool?) {
        expiry?.cancel()
        expiry = nil
        var shown = false
        switch isPlaying {
        case nil:
            hasPlayed = false
            pausedSince = nil
        case true?:
            hasPlayed = true
            pausedSince = nil
            shown = true
        case false?:
            // A track that was already paused when first seen should not pop up.
            guard hasPlayed else { break }
            let since = pausedSince ?? .now
            pausedSince = since
            let pausedFor = Date.now.timeIntervalSince(since)
            let limit = preferences.pausedMusic.limit
            shown = ActivityArbiter.showsMusic(isPlaying: false, pausedFor: pausedFor, limit: limit)
            if shown, limit.isFinite { scheduleExpiry(after: limit - pausedFor) }
        }
        if shown != isShown { isShown = shown }
    }

    private func scheduleExpiry(after delay: TimeInterval) {
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay + 0.05))
            guard !Task.isCancelled, let self else { return }
            update(isPlaying: source.track?.isPlaying)
        }
    }
}

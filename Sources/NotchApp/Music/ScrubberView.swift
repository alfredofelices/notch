import NotchCore
import SwiftUI

struct ScrubberView: View {
    let track: Track
    @Binding var isInteracting: Bool
    let onSeek: (TimeInterval) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Resets by itself when the gesture is cancelled, which `onEnded` does not report.
    @GestureState private var isGestureActive = false
    /// The track the drag began on. Cleared when it changes, so a late release cannot seek the next song.
    @State private var dragTrack: TrackIdentity?
    @State private var isDragging = false
    @State private var dragFraction: Double = 0
    @State private var isVisible = false
    @State private var pendingSeek: PendingSeek?
    @State private var clearSeekTask: Task<Void, Never>?

    private struct PendingSeek: Equatable {
        let target: TimeInterval
        let issuedAt: Date
        let originTimestamp: Date
        let originElapsed: TimeInterval
    }

    private struct TrackIdentity: Equatable {
        let title: String
        let artist: String?
        let bundleID: String
        let duration: TimeInterval?

        init(_ track: Track) {
            title = track.title
            artist = track.artist
            bundleID = track.bundleID
            duration = track.duration
        }
    }

    private var validDuration: TimeInterval? {
        guard let d = track.duration, d.isFinite, d > 0 else { return nil }
        return d
    }

    var body: some View {
        Group {
            if let duration = validDuration {
                TimelineView(.animation(minimumInterval: 1.0, paused: !track.isPlaying || !isVisible)) { context in
                    scrubberRow(duration: duration, now: context.date)
                }
            } else {
                liveRow
            }
        }
        .frame(height: 18)
        .onAppear {
            isVisible = true
        }
        .onDisappear {
            isVisible = false
            clearSeekTask?.cancel()
            clearSeekTask = nil
            pendingSeek = nil
            dragTrack = nil
            endDragging()
        }
        .onChange(of: TrackIdentity(track)) {
            clearPendingSeek()
            dragTrack = nil
            endDragging()
        }
        .onChange(of: isGestureActive) {
            if !isGestureActive { endDragging() }
        }
        .onChange(of: track.timestamp) {
            clearPendingSeekIfCaughtUp(at: .now)
        }
        .onChange(of: track.elapsed) {
            clearPendingSeekIfCaughtUp(at: .now)
        }
    }

    private var liveRow: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.ink.opacity(0.6))
                .frame(width: 5, height: 5)
            Text("LIVE")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Color.ink.opacity(0.55))
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live stream")
    }

    private func scrubberRow(duration: TimeInterval, now: Date) -> some View {
        let elapsed = displayedElapsed(duration: duration, now: now)
        let fraction = clampedFraction(elapsed / duration)
        // Use whole-second subtraction so elapsed and remaining always sum to the track duration.
        let wholeDuration = duration.isFinite ? Int(min(max(0, duration.rounded(.down)), 359_999)) : 0
        let wholeElapsed = elapsed.isFinite ? Int(min(max(0, elapsed.rounded(.down)), Double(wholeDuration))) : 0
        let wholeRemaining = max(0, wholeDuration - wholeElapsed)

        return HStack(spacing: 8) {
            Text(PlaybackClock.label(Double(wholeElapsed)))
                .font(.system(size: 10, weight: .regular).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.55))
                .frame(minWidth: 30, alignment: .leading)

            bar(duration: duration, fraction: fraction)

            Text("-\(PlaybackClock.label(Double(wholeRemaining)))")
                .font(.system(size: 10, weight: .regular).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.55))
                .frame(minWidth: 35, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(PlaybackClock.label(Double(wholeElapsed))) of \(PlaybackClock.label(Double(wholeDuration)))")
        .accessibilityAdjustableAction { direction in
            let step: TimeInterval = direction == .increment ? 10 : -10
            let target = min(max(elapsed + step, 0), duration)
            commitSeek(target: target, duration: duration)
        }
    }

    private func bar(duration: TimeInterval, fraction: Double) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let barHeight: CGFloat = isDragging ? 9 : 5
            let safeWidth = width.isFinite && width > 0 ? width : 0
            let fillWidth = max(0, min(safeWidth, safeWidth * fraction))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.ink.opacity(0.22))
                    .frame(height: barHeight)

                Capsule(style: .continuous)
                    .fill(Color.ink.opacity(isDragging ? 0.96 : 0.86))
                    .frame(width: fillWidth > 0 ? max(barHeight, fillWidth) : 0, height: barHeight)
                    .mask(Capsule(style: .continuous).frame(width: safeWidth, height: barHeight))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle().inset(by: -2))
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.82), value: isDragging)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isGestureActive) { _, active, _ in active = true }
                    .onChanged { value in
                        guard safeWidth > 0 else { return }
                        if value.translation == .zero, !isDragging {
                            dragTrack = TrackIdentity(track)
                            isDragging = true
                            isInteracting = true
                        }
                        guard dragTrack == TrackIdentity(track) else { return }
                        dragFraction = clampedFraction(value.location.x / safeWidth)
                    }
                    .onEnded { value in
                        let isSameTrack = dragTrack == TrackIdentity(track)
                        dragTrack = nil
                        endDragging()
                        guard safeWidth > 0, isSameTrack else { return }
                        commitSeek(target: clampedFraction(value.location.x / safeWidth) * duration, duration: duration)
                    }
            )
        }
        .frame(height: 18)
    }

    private func endDragging() {
        guard isDragging else { return }
        isDragging = false
        isInteracting = false
    }

    private func displayedElapsed(duration: TimeInterval, now: Date) -> TimeInterval {
        if isDragging {
            return clampedFraction(dragFraction) * duration
        }
        if let pending = pendingSeek {
            let expired = now.timeIntervalSince(pending.issuedAt) >= 1.5
            let sourceUpdated = track.timestamp != pending.originTimestamp || track.elapsed != pending.originElapsed
            let caughtUp = sourceUpdated && abs(PlaybackClock.elapsed(of: track, at: now) - pending.target) < 1.5
            if !expired && !caughtUp {
                return min(max(pending.target, 0), duration)
            }
        }
        return min(max(PlaybackClock.elapsed(of: track, at: now), 0), duration)
    }

    private func commitSeek(target: TimeInterval, duration: TimeInterval) {
        let clamped = target.isFinite ? min(max(target, 0), duration) : 0
        pendingSeek = PendingSeek(
            target: clamped,
            issuedAt: .now,
            originTimestamp: track.timestamp,
            originElapsed: track.elapsed
        )
        clearSeekTask?.cancel()
        clearSeekTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            pendingSeek = nil
        }
        onSeek(clamped)
    }

    private func clearPendingSeekIfCaughtUp(at now: Date) {
        guard let pending = pendingSeek else { return }
        let sourceUpdated = track.timestamp != pending.originTimestamp || track.elapsed != pending.originElapsed
        if sourceUpdated && abs(PlaybackClock.elapsed(of: track, at: now) - pending.target) < 1.5 {
            clearPendingSeek()
        }
    }

    private func clearPendingSeek() {
        clearSeekTask?.cancel()
        clearSeekTask = nil
        pendingSeek = nil
    }

    private func clampedFraction(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

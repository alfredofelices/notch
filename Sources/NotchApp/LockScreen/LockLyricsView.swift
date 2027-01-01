import NotchCore
import SwiftUI

/// Lines that scroll with the song. Between two lines it only waits.
struct LockLyricsView: View {
    private let lyrics: Lyrics
    private let track: Track
    private let seek: (TimeInterval) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var current: Int?
    /// The user scrolled by hand, so the lines stay where they are for a while.
    @State private var isBrowsing = false
    @State private var phase = ScrollPhase.idle

    /// A line starts to move just before it is sung.
    private static let lead: TimeInterval = 0.2
    /// Where the current line rests, as a share of the height.
    private static let anchor = UnitPoint(x: 0, y: 0.4)

    init(lyrics: Lyrics, track: Track, seek: @escaping (TimeInterval) -> Void) {
        self.lyrics = lyrics
        self.track = track
        self.seek = seek
        _current = State(initialValue: lyrics.index(at: PlaybackClock.elapsed(of: track, at: .now) + Self.lead))
    }

    private struct Playback: Equatable {
        let lyrics: Lyrics
        let isPlaying: Bool
        let elapsed: TimeInterval
        let timestamp: Date
        let rate: Double
    }

    var body: some View {
        GeometryReader { area in
            ScrollViewReader { scroll in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(lyrics.lines.indices, id: \.self) { index in
                            LyricsRow(text: lyrics.lines[index].text, isCurrent: index == current, canSeek: track.duration != nil) {
                                isBrowsing = false
                                current = index
                                seek(lyrics.lines[index].time)
                            }
                            .id(index)
                        }
                    }
                    .padding(.top, area.size.height * 0.3)
                    .padding(.bottom, area.size.height * 0.6)
                }
                .onScrollPhaseChange { _, new in
                    phase = new
                    if new == .interacting { isBrowsing = true }
                }
                .onAppear {
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) { scroll.scrollTo(current ?? 0, anchor: Self.anchor) }
                }
                .onChange(of: current) { follow(scroll) }
                .onChange(of: isBrowsing) { follow(scroll) }
                .onChange(of: lyrics) { follow(scroll) }
            }
        }
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                   .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .task(id: Playback(lyrics: lyrics, isPlaying: track.isPlaying, elapsed: track.elapsed,
                           timestamp: track.timestamp, rate: track.rate)) { await advance() }
        .task(id: phase) {
            guard isBrowsing, phase == .idle else { return }
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { isBrowsing = false }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lyrics")
    }

    private func elapsed() -> TimeInterval { PlaybackClock.elapsed(of: track, at: .now) + Self.lead }

    /// Sleeps from line to line, and ends when paused or after the last one.
    private func advance() async {
        while !Task.isCancelled {
            let now = elapsed()
            let index = lyrics.index(at: now)
            if current != index { current = index }
            let next = index.map { $0 + 1 } ?? 0
            guard track.isPlaying, track.rate > 0, next < lyrics.lines.count,
                  // The clock stops at the end of the track.
                  lyrics.lines[next].time <= (track.duration ?? .infinity) + Self.lead else { return }
            let wait = (lyrics.lines[next].time - now) / track.rate
            try? await Task.sleep(for: .seconds(min(max(wait, 0.05), 3600)), tolerance: .milliseconds(30))
        }
    }

    private func follow(_ scroll: ScrollViewProxy) {
        guard !isBrowsing else { return }
        withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.9)) {
            scroll.scrollTo(current ?? 0, anchor: Self.anchor)
        }
    }
}

private struct LyricsRow: View {
    let text: String
    let isCurrent: Bool
    /// The player takes no position for a track of unknown length.
    let canSeek: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Text(text.isEmpty ? "•••" : text)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Scaled, not resized, so that no line wraps anew or pushes the others.
                .scaleEffect(isCurrent || reduceMotion ? 1 : 0.84, anchor: .leading)
                .opacity(isCurrent ? 1 : 0.45)
                .padding(.vertical, 6)
                .padding(.horizontal, LockPlayerLayout.margin + 2)
                .contentShape(.rect)
                .animation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.5, dampingFraction: 0.85), value: isCurrent)
        }
        .buttonStyle(LockButtonStyle(pressedScale: 0.98))
        .disabled(!canSeek)
        .accessibilityLabel(text.isEmpty ? "Instrumental" : text)
        .accessibilityHint(canSeek ? "Plays from this line" : "")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

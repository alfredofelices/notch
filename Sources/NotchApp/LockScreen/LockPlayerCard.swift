import NotchCore
import SwiftUI

/// Chooses the layout of the card, and shows the card only while there is a track.
struct LockPlayerStage: View {
    let model: LockModel
    let source: any NowPlayingSource
    let lyrics: Lyrics?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wantsLyrics = false
    /// Outlives the lyrics of the last song for a moment, so the card keeps its shape while the next ones load.
    @State private var offersLyrics = false

    private var hasLyrics: Bool { lyrics?.lines.isEmpty == false }
    private var layout: LockPlayerLayout {
        model.isExpanded ? (wantsLyrics && offersLyrics ? .lyrics : .artwork) : .compact
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
            if let track = source.track {
                LockPlayerCard(
                    layout: layout, track: track, artwork: source.artwork, lyrics: lyrics, offersLyrics: offersLyrics,
                    source: source,
                    toggleExpanded: { model.isExpanded.toggle() },
                    toggleLyrics: { wantsLyrics.toggle() }
                )
                // With Reduce Motion each layout is a card of its own, and they crossfade.
                .id(reduceMotion ? layout : .compact)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
            }
        }
        .animation(reduceMotion ? IslandMotion.reduced : model.isExpanded ? IslandMotion.open : IslandMotion.close, value: layout)
        .animation(reduceMotion ? IslandMotion.reduced : IslandMotion.close, value: source.track == nil)
        .animation(IslandMotion.reduced, value: offersLyrics)
        .onChange(of: source.track == nil) { _, isGone in if isGone { model.isExpanded = false } }
        .task(id: hasLyrics) {
            if !hasLyrics {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
            }
            offersLyrics = hasLyrics
        }
    }
}

@MainActor enum LockPlayerLayout {
    case compact, artwork, lyrics

    static let width: CGFloat = 360
    static let margin: CGFloat = 20
    /// Top of the scrubber, from the bottom of the card. The same everywhere, so only what is above it moves.
    static let controlsHeight: CGFloat = 80

    var height: CGFloat { self == .compact ? 168 : LockPlayerView.maxSize.height }
    var artSize: CGFloat { self == .artwork ? 264 : 56 }
    var artRadius: CGFloat { self == .artwork ? 18 : 12 }
    var artOrigin: CGPoint {
        self == .artwork ? CGPoint(x: (Self.width - artSize) / 2, y: 26) : CGPoint(x: Self.margin, y: 20)
    }
    var titleX: CGFloat { self == .artwork ? Self.margin : Self.margin + artSize + 12 }
    var titleCenter: CGFloat { self == .artwork ? 320 : artOrigin.y + artSize / 2 }
}

/// One set of views that move between the layouts, so that a change can turn around halfway.
private struct LockPlayerCard: View {
    let layout: LockPlayerLayout
    let track: Track
    let artwork: NSImage?
    let lyrics: Lyrics?
    let offersLyrics: Bool
    let source: any NowPlayingSource
    let toggleExpanded: () -> Void
    let toggleLyrics: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var namespace
    @State private var isScrubbing = false
    @State private var isArtPressed = false

    private static let radius: CGFloat = 36

    var body: some View {
        ZStack(alignment: .topLeading) {
            title
            if layout == .lyrics, let lyrics {
                LockLyricsView(lyrics: lyrics, track: track) { source.seek(to: $0) }
                    .frame(height: layout.height - LockPlayerLayout.controlsHeight - 88 - 8)
                    .offset(y: 88)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.18)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))))
            }
            art
            VStack(spacing: 2) {
                ScrubberView(track: track, isInteracting: $isScrubbing) { source.seek(to: $0) }
                controls
            }
            .padding(.horizontal, LockPlayerLayout.margin)
            .frame(height: LockPlayerLayout.controlsHeight, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: LockPlayerLayout.width, height: layout.height, alignment: .topLeading)
        .background { LockGlass(cornerRadius: Self.radius) }
        // Around the glass too: whatever is drawn outside the card would take clicks.
        .clipShape(.rect(cornerRadius: Self.radius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Now playing")
    }

    private var art: some View {
        let isLarge = layout == .artwork
        let pressScale = isArtPressed && !reduceMotion ? 0.95 : 1
        let pausedScale = isLarge && !track.isPlaying && !reduceMotion ? 0.9 : 1
        return ArtworkTile(image: artwork, size: layout.artSize, cornerRadius: layout.artRadius, namespace: namespace)
            .shadow(color: .black.opacity(isLarge ? 0.35 : 0.15), radius: isLarge ? 16 : 4, y: isLarge ? 8 : 2)
            .accessibilityHidden(true)
            // Over the artwork, not around it: inside a button it would jump to its new size on release.
            .overlay {
                Button(action: toggleExpanded) { Color.clear.contentShape(.rect) }
                    .buttonStyle(PressReportingStyle(isPressed: $isArtPressed))
                    .accessibilityLabel("Artwork")
                    .accessibilityHint(layout == .compact ? "Shows the large player" : "Shows the small player")
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.7)) { $0.scaleEffect(pressScale) }
            .animation(IslandMotion.open) { $0.scaleEffect(pausedScale) }
            .offset(x: layout.artOrigin.x, y: layout.artOrigin.y)
    }

    private var title: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                TrackTitleView(text: track.title, font: .system(size: 15, weight: .semibold), color: .white)
                if let artist = track.artist, !artist.isEmpty {
                    TrackTitleView(text: artist, font: .system(size: 13, weight: .medium), color: .white.opacity(0.7))
                }
            }
            WaveformView(isPlaying: track.isPlaying, barWidth: 2.5, barSpacing: 2.5, maxHeight: 18)
                .accessibilityHidden(true)
        }
        .frame(width: LockPlayerLayout.width - layout.titleX - LockPlayerLayout.margin, height: 44)
        .offset(x: layout.titleX, y: layout.titleCenter - 22)
    }

    private var controls: some View {
        HStack(spacing: 30) {
            control("backward.fill", size: 21, label: "Previous") { source.previous() }
            control(track.isPlaying ? "pause.fill" : "play.fill", size: 30, label: track.isPlaying ? "Pause" : "Play") {
                source.togglePlayPause()
            }
            .contentTransition(.symbolEffect(.replace))
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: track.isPlaying)
            control("forward.fill", size: 21, label: "Next") { source.next() }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .trailing) {
            let isShown = layout != .compact && offersLyrics
            lyricsButton.opacity(isShown ? 1 : 0).allowsHitTesting(isShown).accessibilityHidden(!isShown)
        }
    }

    private func control(_ symbol: String, size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .contentShape(.circle)
        }
        .buttonStyle(LockButtonStyle(hasHalo: true))
        .accessibilityLabel(label)
    }

    private var lyricsButton: some View {
        let isOn = layout == .lyrics
        return Button(action: toggleLyrics) {
            Image(systemName: isOn ? "quote.bubble.fill" : "quote.bubble")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(isOn ? 1 : 0.75))
                .frame(width: 32, height: 32)
                .background(.white.opacity(isOn ? 0.2 : 0), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(LockButtonStyle(hasHalo: true))
        .accessibilityLabel("Lyrics")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

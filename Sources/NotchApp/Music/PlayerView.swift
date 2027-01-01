import AppKit
import NotchCore
import SwiftUI

/// Expanded player. Fills `IslandGeometry.expandedSize`.
struct PlayerView: View {
    let source: any NowPlayingSource
    let topInset: CGFloat
    let namespace: Namespace.ID
    /// True while the scrubber is dragged, so the island stays open.
    @Binding var isInteracting: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasNotch: Bool { topInset > 0 }
    private var topPadding: CGFloat { hasNotch ? topInset + 4 : 16 }
    private var bottomPadding: CGFloat { hasNotch ? 8 : 14 }
    private var artSize: CGFloat { hasNotch ? 40 : 52 }
    private var artRadius: CGFloat { hasNotch ? 9 : 12 }
    private var headerToScrubberGap: CGFloat { hasNotch ? 8 : 12 }
    private var scrubberToControlsGap: CGFloat { hasNotch ? 2 : 6 }

    var body: some View {
        Group {
            if let track = source.track {
                playerContent(track: track)
            } else {
                emptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.clear)
    }

    private func playerContent(track: Track) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Button {
                    openSourceApp(bundleID: track.bundleID)
                } label: {
                    ArtworkTile(
                        image: source.artwork,
                        size: artSize,
                        cornerRadius: artRadius,
                        namespace: namespace
                    )
                }
                .buttonStyle(ArtworkButtonStyle())
                .accessibilityLabel("Open player app")
                .accessibilityHint("Opens the app currently playing audio")

                VStack(alignment: .leading, spacing: 2) {
                    TrackTitleView(
                        text: track.title,
                        font: .system(size: 13, weight: .semibold),
                        color: .ink
                    )

                    if let artist = track.artist, !artist.isEmpty {
                        TrackTitleView(
                            text: artist,
                            font: .system(size: 12, weight: .regular),
                            color: Color.ink.opacity(0.55)
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                WaveformView(
                    levels: nil,
                    isPlaying: track.isPlaying,
                    barWidth: 2.5,
                    barSpacing: 2.5,
                    maxHeight: 16
                )
                .accessibilityHidden(true)
            }

            Spacer().frame(height: headerToScrubberGap)

            ScrubberView(
                track: track,
                isInteracting: $isInteracting,
                onSeek: { seconds in source.seek(to: seconds) }
            )

            Spacer().frame(height: scrubberToControlsGap)

            HStack(spacing: 24) {
                controlButton(
                    symbol: "backward.fill",
                    pointSize: 15,
                    label: "Previous",
                    action: { source.previous() }
                )

                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8)) {
                        source.togglePlayPause()
                    }
                } label: {
                    Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(TransportButtonStyle())
                .accessibilityLabel(track.isPlaying ? "Pause" : "Play")

                controlButton(
                    symbol: "forward.fill",
                    pointSize: 15,
                    label: "Next",
                    action: { source.next() }
                )
            }
        }
        .padding(.top, topPadding)
        .padding(.bottom, bottomPadding)
        .padding(.horizontal, 16)
    }

    private var emptyState: some View {
        let isUnavailable = source.health == .unavailable
        return VStack(spacing: 6) {
            Image(systemName: isUnavailable ? "exclamationmark.triangle" : "music.note")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.ink.opacity(0.4))
            Text(isUnavailable ? "Music access unavailable" : "Nothing playing")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.ink.opacity(0.55))
        }
        .padding(.top, hasNotch ? topInset : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func controlButton(
        symbol: String,
        pointSize: CGFloat,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: pointSize, weight: .semibold))
                .foregroundStyle(.ink)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(TransportButtonStyle())
        .accessibilityLabel(label)
    }

    private func openSourceApp(bundleID: String) {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}

private struct TransportButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1.0)
            .opacity(configuration.isPressed ? 0.72 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct ArtworkButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

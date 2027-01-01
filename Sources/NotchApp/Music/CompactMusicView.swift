import NotchCore
import SwiftUI

/// Closed island while music is active. Fills `IslandGeometry.compactSize`.
struct CompactMusicView: View {
    let source: any NowPlayingSource
    let wingWidth: CGFloat
    let namespace: Namespace.ID

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if source.track != nil {
                    ArtworkTile(image: source.artwork, size: 20, cornerRadius: 5, namespace: namespace)
                }
            }
            .frame(width: wingWidth)

            Spacer(minLength: 0)

            Group {
                if let track = source.track {
                    WaveformView(
                        levels: nil,
                        isPlaying: track.isPlaying,
                        barWidth: 2,
                        barSpacing: 2,
                        maxHeight: 13
                    )
                }
            }
            .frame(width: wingWidth)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.clear)
    }
}

struct ArtworkTile: View {
    let image: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat
    let namespace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
            } else {
                ZStack {
                    Color.ink.opacity(0.09)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.42, weight: .medium))
                        .foregroundStyle(Color.ink.opacity(0.45))
                }
                .transition(.opacity)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.ink.opacity(0.09), lineWidth: 0.5))
        .animation(
            reduceMotion ? .easeInOut(duration: 0.15) : .easeInOut(duration: 0.25),
            value: image.map(ObjectIdentifier.init)
        )
        // Inside the fixed frame, so the art changes size as it moves between the two players.
        .matchedGeometryEffect(id: "artwork", in: namespace)
        .frame(width: size, height: size)
    }
}

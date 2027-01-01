#if DEBUG
import AppKit
import CoreGraphics
import NotchCore
import Observation

/// In-memory `NowPlayingSource` with generated artwork for UI checks and snapshots.
@MainActor @Observable final class DemoSource: NowPlayingSource {
    struct Entry {
        var track: Track
        var artwork: NSImage?
    }

    private(set) var track: Track?
    private(set) var artwork: NSImage?
    private(set) var health: SourceHealth = .healthy

    private var entries: [Entry]
    private var index = 0

    init(entries: [Entry]? = nil, startIndex: Int = 0, health: SourceHealth = .healthy) {
        let items = entries ?? Self.defaultEntries()
        self.entries = items
        self.health = health
        if !items.isEmpty {
            let safeIndex = min(max(startIndex, 0), items.count - 1)
            self.index = safeIndex
            self.track = items[safeIndex].track
            self.artwork = items[safeIndex].artwork
        }
    }

    static func empty(health: SourceHealth = .healthy) -> DemoSource {
        DemoSource(entries: [], health: health)
    }

    static func defaultEntries(now: Date = .now) -> [Entry] {
        [
            Entry(
                track: Track(
                    title: "Glass Horizon",
                    artist: "Solstice",
                    album: "Stillness",
                    bundleID: "com.apple.Music",
                    isPlaying: true,
                    duration: 242,
                    elapsed: 78,
                    timestamp: now
                ),
                artwork: makeArtwork(palette: .indigoTeal)
            ),
            Entry(
                track: Track(
                    title: "A Long Journey Across the Quiet Northern Fjords Before Dawn Breaks",
                    artist: "The Observatory Ensemble & Chamber Strings",
                    album: "Latitude 68",
                    bundleID: "com.spotify.client",
                    isPlaying: true,
                    duration: 318,
                    elapsed: 142,
                    timestamp: now
                ),
                artwork: makeArtwork(palette: .amberCrimson)
            ),
            Entry(
                track: Track(
                    title: "Rain on Skylight",
                    artist: "Nocturne",
                    album: "Glass Roof",
                    bundleID: "com.apple.Music",
                    isPlaying: true,
                    duration: 185,
                    elapsed: 64,
                    timestamp: now
                ),
                artwork: nil
            ),
            Entry(
                track: Track(
                    title: "Night Radio — Ambient Stream",
                    artist: "Station 04",
                    album: nil,
                    bundleID: "com.apple.Safari",
                    isPlaying: true,
                    duration: nil,
                    elapsed: 512,
                    timestamp: now
                ),
                artwork: makeArtwork(palette: .violetSlate)
            ),
        ]
    }

    func start() {}
    func stop() {}

    func togglePlayPause() {
        guard var current = track else { return }
        let now = Date.now
        current.elapsed = PlaybackClock.elapsed(of: current, at: now)
        current.timestamp = now
        current.isPlaying.toggle()
        updateCurrent(current)
    }

    func next() {
        guard !entries.isEmpty else { return }
        index = (index + 1) % entries.count
        selectCurrent()
    }

    func previous() {
        guard !entries.isEmpty else { return }
        index = (index - 1 + entries.count) % entries.count
        selectCurrent()
    }

    func seek(to seconds: TimeInterval) {
        guard var current = track, seconds.isFinite else { return }
        let clamped = current.duration.map { min(max(seconds, 0), $0) } ?? max(seconds, 0)
        current.elapsed = clamped
        current.timestamp = .now
        updateCurrent(current)
    }

    private func selectCurrent() {
        var entry = entries[index]
        entry.track.timestamp = .now
        entries[index] = entry
        track = entry.track
        artwork = entry.artwork
    }

    private func updateCurrent(_ updated: Track) {
        track = updated
        if index < entries.count {
            entries[index].track = updated
        }
    }

    enum Palette {
        case indigoTeal
        case amberCrimson
        case violetSlate

        var colors: [CGColor] {
            switch self {
            case .indigoTeal:
                return [
                    NSColor(calibratedRed: 0.08, green: 0.14, blue: 0.34, alpha: 1).cgColor,
                    NSColor(calibratedRed: 0.16, green: 0.48, blue: 0.62, alpha: 1).cgColor,
                    NSColor(calibratedRed: 0.46, green: 0.84, blue: 0.80, alpha: 1).cgColor,
                ]
            case .amberCrimson:
                return [
                    NSColor(calibratedRed: 0.18, green: 0.06, blue: 0.12, alpha: 1).cgColor,
                    NSColor(calibratedRed: 0.72, green: 0.22, blue: 0.18, alpha: 1).cgColor,
                    NSColor(calibratedRed: 0.96, green: 0.66, blue: 0.28, alpha: 1).cgColor,
                ]
            case .violetSlate:
                return [
                    NSColor(calibratedRed: 0.07, green: 0.07, blue: 0.16, alpha: 1).cgColor,
                    NSColor(calibratedRed: 0.32, green: 0.22, blue: 0.56, alpha: 1).cgColor,
                    NSColor(calibratedRed: 0.64, green: 0.58, blue: 0.86, alpha: 1).cgColor,
                ]
            }
        }
    }

    static func makeArtwork(palette: Palette, pixels: Int = 256) -> NSImage {
        let size = NSSize(width: pixels, height: pixels)
        let image = NSImage(size: size)
        image.lockFocus()
        if let ctx = NSGraphicsContext.current?.cgContext {
            let rect = CGRect(origin: .zero, size: size)
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = palette.colors as CFArray
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }

            // Soft luminous orb
            let orbCenter = CGPoint(x: size.width * 0.68, y: size.height * 0.66)
            let glowColors = [
                NSColor(white: 1, alpha: 0.55).cgColor,
                NSColor(white: 1, alpha: 0.0).cgColor,
            ] as CFArray
            if let glow = CGGradient(colorsSpace: space, colors: glowColors, locations: [0, 1]) {
                ctx.drawRadialGradient(
                    glow,
                    startCenter: orbCenter,
                    startRadius: 0,
                    endCenter: orbCenter,
                    endRadius: size.width * 0.42,
                    options: []
                )
            }

            // Minimal geometric ring motif
            ctx.setStrokeColor(NSColor(white: 1, alpha: 0.24).cgColor)
            ctx.setLineWidth(2)
            let ringRadius = size.width * 0.28
            ctx.strokeEllipse(in: CGRect(
                x: rect.midX - ringRadius,
                y: rect.midY - ringRadius,
                width: ringRadius * 2,
                height: ringRadius * 2
            ))
            ctx.setStrokeColor(NSColor(white: 1, alpha: 0.12).cgColor)
            ctx.setLineWidth(1.5)
            let outerRadius = size.width * 0.40
            ctx.strokeEllipse(in: CGRect(
                x: rect.midX - outerRadius,
                y: rect.midY - outerRadius,
                width: outerRadius * 2,
                height: outerRadius * 2
            ))
        }
        image.unlockFocus()
        return image
    }
}
#endif

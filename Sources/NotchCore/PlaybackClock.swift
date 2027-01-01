import Foundation

public enum PlaybackClock {
    public static func elapsed(of track: Track, at now: Date) -> TimeInterval {
        let moved = track.isPlaying ? now.timeIntervalSince(track.timestamp) * track.rate : 0
        let position = max(0, track.elapsed + moved)
        guard position.isFinite else { return 0 }
        return track.duration.map { min(position, $0) } ?? position
    }

    public static func progress(of track: Track, at now: Date) -> Double? {
        track.duration.map { elapsed(of: track, at: now) / $0 }
    }

    public static func label(_ seconds: TimeInterval) -> String {
        let total = seconds.isFinite ? Int(min(max(0, seconds), 359_999)) : 0
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        let pad = { (n: Int) in n < 10 ? "0\(n)" : "\(n)" }
        return h > 0 ? "\(h):\(pad(m)):\(pad(s))" : "\(m):\(pad(s))"
    }
}

import Foundation

public struct Track: Equatable, Sendable {
    public var title: String
    public var artist: String?
    public var album: String?
    public var bundleID: String
    public var isPlaying: Bool
    public var artwork: Data?
    /// `nil` when missing, zero or not finite, such as for live streams.
    public var duration: TimeInterval?
    public var elapsed: TimeInterval
    public var timestamp: Date
    public var rate: Double

    public init(title: String, artist: String? = nil, album: String? = nil, bundleID: String, isPlaying: Bool, artwork: Data? = nil,
                duration: TimeInterval? = nil, elapsed: TimeInterval = 0, timestamp: Date, rate: Double = 1) {
        self.title = title
        self.artist = artist
        self.album = album
        self.bundleID = bundleID
        self.isPlaying = isPlaying
        self.artwork = artwork
        self.duration = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.elapsed = elapsed
        self.timestamp = timestamp
        self.rate = rate
    }
}

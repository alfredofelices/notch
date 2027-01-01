import Foundation

public struct NowPlayingReducer: Sendable {
    public private(set) var track: Track?
    private var fields = Fields()

    public init() {}

    public mutating func reset() { self = Self() }

    @discardableResult
    public mutating func consume(line: Data) -> Bool {
        do {
            let update = try JSONDecoder().decode(Update.self, from: line)
            guard update.type == "data" else { return false }
            var next = update.diff ? fields : Fields()
            let now = Date.now
            try next.merge(update.payload, now: now)
            // Play state, rate and the new clock anchor can arrive in separate messages, in any order.
            if update.diff, let track {
                let reportsElapsed = try update.payload.decodeIfPresent(Double.self, forKey: .elapsedTimeMicros) != nil
                let clockChanged = track.isPlaying != next.playing || track.rate != next.rate
                if !reportsElapsed, clockChanged { next.elapsed = PlaybackClock.elapsed(of: track, at: now) }
                if reportsElapsed || clockChanged, !update.payload.contains(.timestampEpochMicros) { next.timestamp = now }
            }
            fields = next
            track = next.track
            return true
        } catch {
            return false
        }
    }
}

private enum Key: String, CodingKey {
    case title, artist, album, bundleIdentifier, parentApplicationBundleIdentifier
    case playing, playbackRate, durationMicros, elapsedTimeMicros, timestampEpochMicros, artworkData
}

private struct Update: Decodable {
    enum CodingKeys: CodingKey { case type, diff, payload }
    let type: String
    let diff: Bool
    let payload: KeyedDecodingContainer<Key>

    init(from decoder: Decoder) throws {
        let line = try decoder.container(keyedBy: CodingKeys.self)
        type = try line.decode(String.self, forKey: .type)
        diff = try line.decode(Bool.self, forKey: .diff)
        payload = try line.nestedContainer(keyedBy: Key.self, forKey: .payload)
    }
}

private struct Fields: Sendable {
    var title, artist, album, bundle, parent: String?
    var artwork: Data?
    var playing = false
    var rate = 1.0
    var elapsed = 0.0
    var timestamp = Date.now
    var duration: Double?

    var track: Track? {
        guard let title else { return nil }
        return Track(title: title, artist: artist, album: album, bundleID: parent ?? bundle ?? "",
                     isPlaying: playing, artwork: artwork, duration: duration, elapsed: elapsed,
                     timestamp: timestamp, rate: rate)
    }

    mutating func merge(_ values: KeyedDecodingContainer<Key>, now: Date) throws {
        for key in values.allKeys {
            switch key {
            case .title: title = try values.decodeIfPresent(String.self, forKey: key)
            case .artist: artist = try values.decodeIfPresent(String.self, forKey: key)
            case .album: album = try values.decodeIfPresent(String.self, forKey: key)
            case .bundleIdentifier: bundle = try values.decodeIfPresent(String.self, forKey: key)
            case .parentApplicationBundleIdentifier: parent = try values.decodeIfPresent(String.self, forKey: key)
            case .artworkData: artwork = try values.decodeIfPresent(Data.self, forKey: key)
            case .playing: playing = try values.decodeIfPresent(Bool.self, forKey: key) ?? false
            case .playbackRate: rate = try values.decodeIfPresent(Double.self, forKey: key) ?? 1
            case .durationMicros: duration = try values.decodeIfPresent(Double.self, forKey: key).map { $0 / 1e6 }
            case .elapsedTimeMicros: if let micros = try values.decodeIfPresent(Double.self, forKey: key) { elapsed = micros / 1e6 }
            case .timestampEpochMicros:
                timestamp = try values.decodeIfPresent(Double.self, forKey: key)
                    .map { Date(timeIntervalSince1970: $0 / 1e6) } ?? now
            }
        }
    }
}

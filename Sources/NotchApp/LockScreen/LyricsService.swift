import Foundation
import NotchCore
import Observation

/// Synced lyrics for the current track, from LRCLIB. Asks only while `isActive`.
@MainActor @Observable final class LyricsService {
    /// A nil response means HTTP 404.
    typealias Loader = @MainActor @Sendable (URL) async throws -> Data?

    private struct Song: Hashable {
        let title: String
        let artist: String
        let album: String?
        let duration: Double?

        init?(_ track: Track) {
            title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, let artist = track.artist?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !artist.isEmpty else { return nil }
            self.artist = artist
            album = track.album?.trimmingCharacters(in: .whitespacesAndNewlines)
            duration = track.duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }

        // Decode and sort potentially large responses away from the main actor.
        func decode(_ data: Data, search: Bool) async throws -> Lyrics? {
            if search { return try LyricsParser.search(from: data, title: title, artist: artist, duration: duration) }
            return try LyricsParser.get(from: data, title: title, artist: artist, duration: duration)
        }

        func url(search: Bool) -> URL {
            var query = [URLQueryItem(name: "artist_name", value: artist), URLQueryItem(name: "track_name", value: title)]
            if !search {
                if let album, !album.isEmpty { query.append(.init(name: "album_name", value: album)) }
                if let duration, let seconds = Int(exactly: duration.rounded()), seconds > 0 {
                    query.append(.init(name: "duration", value: String(seconds)))
                }
            }
            var components = URLComponents()
            components.scheme = "https"
            components.host = "lrclib.net"
            components.path = search ? "/api/search" : "/api/get"
            components.queryItems = query
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            return components.url!
        }
    }

    private struct Entry {
        let song: Song
        let lyrics: Lyrics?
    }

    @ObservationIgnored private let source: any NowPlayingSource
    @ObservationIgnored private let load: Loader
    @ObservationIgnored private var observing = false
    @ObservationIgnored private var pending: Song?
    @ObservationIgnored private var fetch: Task<Void, Never>?
    @ObservationIgnored private var cache: [Entry] = []
    @ObservationIgnored private var retryAfter: [Song: ContinuousClock.Instant] = [:]
    private var current: Entry?

    /// Observation delivers changes on the next turn. Check the live track even before then.
    var lyrics: Lyrics? {
        guard let current, current.song == source.track.flatMap(Song.init) else { return nil }
        return current.lyrics
    }

    @ObservationIgnored var isActive = false {
        didSet { if oldValue != isActive { update() } }
    }

    init(source: any NowPlayingSource, load: @escaping Loader = { try await LyricsService.download($0) }) {
        self.source = source
        self.load = load
    }

    private func update() {
        if isActive && !observing {
            observing = true
            withObservationTracking { _ = source.track } onChange: { [weak self] in
                Task { @MainActor in
                    self?.observing = false
                    self?.update()
                }
            }
        }
        let song = isActive ? source.track.flatMap(Song.init) : nil
        if let song, song == pending || song == current?.song { return }
        fetch?.cancel()
        fetch = nil
        pending = nil
        current = nil
        guard let song else { return }
        if let hit = cache.first(where: { $0.song == song }) {
            current = hit
            return
        }
        retryAfter = retryAfter.filter { $0.value > .now }
        guard retryAfter[song] == nil else { return }
        pending = song
        fetch = Task { [weak self, load] in
            do {
                try await Task.sleep(for: .milliseconds(700))
                guard self?.wants(song) == true else { return }
                var result: Lyrics?
                if let data = try await load(song.url(search: false)) { result = try await song.decode(data, search: false) }
                if result == nil {
                    // Another release of the song may have synced lyrics.
                    guard self?.wants(song) == true else { return }
                    if let data = try await load(song.url(search: true)) { result = try await song.decode(data, search: true) }
                }
                try Task.checkCancellation()
                guard let self, wants(song) else { return }
                let entry = Entry(song: song, lyrics: result)
                cache.append(entry)
                if cache.count > 20 { cache.removeFirst() }
                current = entry
                pending = nil
            } catch {
                guard let self, wants(song) else { return }
                retryAfter[song] = .now + .seconds(60)
                pending = nil
            }
        }
    }

    private func wants(_ song: Song) -> Bool {
        !Task.isCancelled && isActive && source.track.flatMap(Song.init) == song
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private nonisolated static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        configuration.httpAdditionalHeaders = ["User-Agent": "Notch", "Accept-Language": "en"]
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private nonisolated static func download(_ url: URL) async throws -> Data? {
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(from: url)
        defer { bytes.task.cancel() }
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 404 { return nil }
        guard status == 200 else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < LyricsParser.byteLimit else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }
}

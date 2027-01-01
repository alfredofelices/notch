import Foundation

public enum LyricsParser {
    public static let byteLimit = 1_000_000
    private static let lineLimit = 5_000
    /// A line with many timestamps counts once for each.
    private static let textLimit = 200_000

    private struct Result: Decodable {
        let trackName: String?
        let artistName: String?
        let duration: Double?
        let instrumental: Bool?
        let syncedLyrics: String?

        var lyrics: Lyrics? {
            guard instrumental != true, let syncedLyrics else { return nil }
            return parse(syncedLyrics)
        }

        /// `missing` is the answer for a name that the response leaves out.
        func matches(title: String, artist: String, duration: Double?, missing: Bool) -> Bool {
            if let duration, duration > 0, let length = self.duration, length > 0, abs(duration - length) > 3 { return false }
            return (trackName.map { normalized($0) == normalized(title) } ?? missing)
                && (artistName.map { normalized($0) == normalized(artist) } ?? missing)
        }
    }

    /// A valid answer without synced lyrics, or for another song, is a cacheable miss. Invalid JSON throws.
    public static func get(from data: Data, title: String, artist: String, duration: Double?) throws -> Lyrics? {
        guard data.count <= byteLimit else { throw URLError(.dataLengthExceedsMaximum) }
        let result = try JSONDecoder().decode(Result.self, from: data)
        return result.matches(title: title, artist: artist, duration: duration, missing: true) ? result.lyrics : nil
    }

    public static func search(from data: Data, title: String, artist: String, duration: Double?) throws -> Lyrics? {
        guard data.count <= byteLimit else { throw URLError(.dataLengthExceedsMaximum) }
        guard !normalized(title).isEmpty, !normalized(artist).isEmpty else { return nil }
        for result in try JSONDecoder().decode([Result].self, from: data) {
            guard result.matches(title: title, artist: artist, duration: duration, missing: false), let lyrics = result.lyrics else { continue }
            return lyrics
        }
        return nil
    }

    private static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter { !$0.isPunctuation && !$0.isWhitespace }
    }

    static func parse(_ lrc: String) -> Lyrics? {
        guard lrc.utf8.count <= byteLimit else { return nil }
        let rows = lrc.split(maxSplits: lineLimit, whereSeparator: \.isNewline)
        guard rows.count <= lineLimit else { return nil }
        let offsetTag = /\[offset:\s*([+-]?[0-9]{1,10})\]/.ignoresCase()
        let timestamp = /\[([0-9]{1,4}):([0-5][0-9](?:\.[0-9]{1,3})?)\]/
        let word = /<[0-9]{1,4}:[0-5][0-9](?:\.[0-9]{1,3})?>/
        var offset = 0.0
        var lines: [Lyrics.Line] = []
        var size = 0
        for row in rows {
            var rest = row.drop(while: \.isWhitespace)
            if let tag = rest.prefixMatch(of: offsetTag),
               let milliseconds = Double(tag.1) {
                offset = milliseconds / 1000
                continue
            }
            var times: [Double] = []
            while let stamp = rest.prefixMatch(of: timestamp),
                  let minutes = Double(stamp.1), let seconds = Double(stamp.2) {
                guard lines.count + times.count < lineLimit else { return nil }
                times.append(minutes * 60 + seconds)
                rest = rest[stamp.range.upperBound...].drop(while: \.isWhitespace)
            }
            guard !times.isEmpty else { continue }
            let text = rest.replacing(word, with: "")
                .trimmingCharacters(in: .whitespaces)
            size += text.utf8.count * times.count
            guard size <= textLimit else { return nil }
            for time in times { lines.append(.init(time: time, text: text)) }
        }
        guard lines.contains(where: { !$0.text.isEmpty }) else { return nil }
        // Positive LRC offsets advance the display, including lines above the tag.
        for index in lines.indices { lines[index].time -= offset }
        lines.sort { $0.time < $1.time }
        return Lyrics(lines: lines)
    }
}

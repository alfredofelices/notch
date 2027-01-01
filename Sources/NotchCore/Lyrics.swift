import Foundation

/// Time-synced lyrics of one track, in order.
public struct Lyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        /// Seconds from the start of the track.
        public var time: TimeInterval
        /// Empty for an instrumental break.
        public var text: String

        public init(time: TimeInterval, text: String) {
            self.time = time
            self.text = text
        }
    }

    public var lines: [Line]

    public init(lines: [Line]) { self.lines = lines }

    /// The line being sung, or `nil` before the first one.
    public func index(at elapsed: TimeInterval) -> Int? {
        var low = 0, high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle].time <= elapsed { low = middle + 1 } else { high = middle }
        }
        return low == 0 ? nil : low - 1
    }
}

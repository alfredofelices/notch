import Foundation
import NotchCore
import Testing

private func update(_ payload: String, diff: Bool = true) -> Data {
    Data(#"{"type":"data","diff":\#(diff),"payload":\#(payload)}"#.utf8)
}

@Test func mergesAndFreezesSplitPause() throws {
    var reducer = NowPlayingReducer()
    let start = Date.now.addingTimeInterval(-5)
    reducer.consume(line: update(#"{"title":"A","artist":"B","bundleIdentifier":"helper","parentApplicationBundleIdentifier":"browser","playing":true,"durationMicros":200000000,"elapsedTimeMicros":10000000,"timestampEpochMicros":\#(start.timeIntervalSince1970 * 1e6),"artworkData":"YQ=="}"#, diff: false))
    let song = try #require(reducer.track)
    #expect(song.duration == 200 && song.elapsed == 10 && song.rate == 1)
    #expect(abs(song.timestamp.timeIntervalSince(start)) < 0.001)
    #expect(song.bundleID == "browser" && song.artwork == Data("a".utf8))
    reducer.consume(line: update(#"{"playing":false,"artist":null,"parentApplicationBundleIdentifier":null}"#))
    let paused = try #require(reducer.track)
    #expect(paused.title == "A" && paused.artist == nil && paused.bundleID == "helper")
    #expect(!paused.isPlaying && paused.elapsed >= 14.99 && paused.elapsed < 16)
    reducer.consume(line: update(#"{"playbackRate":0,"timestampEpochMicros":1000000}"#))
    #expect(reducer.track?.elapsed == paused.elapsed)
}

@Test func malformedUpdatesAreAtomic() {
    var reducer = NowPlayingReducer()
    reducer.consume(line: update(#"{"title":"Live","durationMicros":0,"bundleIdentifier":"x"}"#, diff: false))
    let before = reducer.track
    #expect(before?.duration == nil && before?.elapsed == 0)
    for line in [Data(), Data("bad".utf8), update(#"{"title":"B","playing":3}"#), update("[]")] {
        let valid = reducer.consume(line: line)
        #expect(!valid && reducer.track == before)
    }
    reducer.reset()
    #expect(reducer.track == nil)
}

@Test func recordedSession() throws {
    let url = try #require(Bundle.module.url(forResource: "session", withExtension: "jsonl", subdirectory: "Fixtures"))
    let lines = try Data(contentsOf: url).split(separator: 10)
    var reducer = NowPlayingReducer()
    // The recorder also captured the player quitting after the seek.
    for line in lines.dropLast() {
        let valid = reducer.consume(line: line)
        #expect(valid)
    }
    let track = try #require(reducer.track)
    #expect(track.title == "Test Song 1" && track.elapsed == 42 && track.isPlaying)
    reducer.consume(line: try #require(lines.last))
    #expect(reducer.track == nil)
}

private func playing(elapsed: Double, since seconds: Double, rate: Double = 1) -> NowPlayingReducer {
    var reducer = NowPlayingReducer()
    let start = Date.now.addingTimeInterval(-seconds).timeIntervalSince1970 * 1e6
    reducer.consume(line: update(#"{"title":"A","bundleIdentifier":"x","playing":true,"playbackRate":\#(rate),"durationMicros":200000000,"elapsedTimeMicros":\#(elapsed * 1e6),"timestampEpochMicros":\#(start)}"#, diff: false))
    return reducer
}

private func position(_ reducer: NowPlayingReducer) throws -> TimeInterval {
    PlaybackClock.elapsed(of: try #require(reducer.track), at: .now)
}

@Test func rateChangeBeforePauseKeepsPosition() throws {
    var reducer = playing(elapsed: 10, since: 30)
    reducer.consume(line: update(#"{"playbackRate":0,"timestampEpochMicros":\#(Date.now.timeIntervalSince1970 * 1e6)}"#))
    reducer.consume(line: update(#"{"playing":false}"#))
    #expect(abs(try position(reducer) - 40) < 0.5)
}

@Test func speedChangeKeepsPosition() throws {
    var reducer = playing(elapsed: 10, since: 30)
    reducer.consume(line: update(#"{"playbackRate":2}"#))
    #expect(abs(try position(reducer) - 40) < 0.5)
}

@Test func seekWithoutTimestampStartsNow() throws {
    var reducer = playing(elapsed: 0, since: 60)
    reducer.consume(line: update(#"{"elapsedTimeMicros":20000000}"#))
    #expect(abs(try position(reducer) - 20) < 0.5)
}

@Test func vanishedElapsedKeepsPosition() throws {
    var reducer = playing(elapsed: 10, since: 30)
    reducer.consume(line: update(#"{"elapsedTimeMicros":null}"#))
    #expect(abs(try position(reducer) - 40) < 0.5)
    reducer.consume(line: update(#"{"playing":false,"elapsedTimeMicros":null}"#))
    #expect(abs(try position(reducer) - 40) < 0.5)
}

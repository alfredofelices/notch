import Foundation
import Testing
@testable import NotchCore

@Test func readsSyncedLyrics() throws {
    let json = #"{"syncedLyrics":"[ar:Someone]\r\n[01:02.30][00:05] <00:05.00>Hello <00:05.450>world \r\n[00:05]Again\r\n[00:07.125]\r\n[offset:+250]"}"#
    let lyrics = try #require(try LyricsParser.get(from: Data(json.utf8), title: "Song", artist: "Someone", duration: 100))
    #expect(lyrics.lines == [
        .init(time: 4.75, text: "Hello world"),
        .init(time: 4.75, text: "Again"),
        .init(time: 6.875, text: ""),
        .init(time: 62.05, text: "Hello world"),
    ])
    #expect(lyrics.index(at: 4) == nil)
    #expect(lyrics.index(at: 4.75) == 1)
    #expect(lyrics.index(at: 80) == 3)
    #expect(LyricsParser.parse("[offset:-500]\n[00:00]Hi")?.lines.first?.time == 0.5)
}

@Test(arguments: [
    #"{"instrumental":true,"syncedLyrics":"[00:00]Music"}"#,
    #"{"syncedLyrics":null,"plainLyrics":"[00:01]Plain"}"#,
    #"{"syncedLyrics":"[00:00]  \n[00:02]"}"#,
    #"{"syncedLyrics":"[99:60]bad\n[00:NaN]bad\n[00:00.01\n[ti:title]\nwords"}"#,
])
func ignoresUnsyncedLyrics(json: String) throws {
    #expect(try LyricsParser.get(from: Data(json.utf8), title: "Song", artist: "Someone", duration: 100) == nil)
}

@Test func selectsMatchingSyncedLyrics() throws {
    let data = Data("""
    [
        {"artistName":"Other","trackName":"Si","syncedLyrics":"[00:01]Wrong artist"},
        {"artistName":"A B","trackName":"Si (live)","syncedLyrics":"[00:01]Wrong song"},
        {"artistName":"A B","trackName":"Si","plainLyrics":"Plain"},
        {"artistName":"A B","trackName":"Si","duration":96.9,"syncedLyrics":"[00:01]Short"},
        {"artistName":"A.B.","trackName":"¡Sí!","duration":103,"syncedLyrics":"[00:02]Right"}
    ]
    """.utf8)
    func match(_ duration: Double?) throws -> String? {
        try LyricsParser.search(from: data, title: "SI", artist: "a-b", duration: duration)?.lines.first?.text
    }
    #expect(try match(100) == "Right")
    #expect(try match(nil) == "Short")
    #expect(try match(107) == nil)
}

@Test func limitsLyricResponses() {
    #expect(throws: (any Error).self) { try LyricsParser.get(from: Data("broken".utf8), title: "Song", artist: "Someone", duration: 100) }
    let huge = Data(repeating: 32, count: LyricsParser.byteLimit) + Data("{}".utf8)
    #expect(throws: URLError.self) { try LyricsParser.get(from: huge, title: "Song", artist: "Someone", duration: 100) }
    #expect(LyricsParser.parse(String(repeating: "[00:01]", count: 5001) + "Text") == nil)
    #expect(LyricsParser.parse(String(repeating: "[00:01]Text\n", count: 5001)) == nil)
    #expect(LyricsParser.parse(String(repeating: "[00:01]", count: 4000) + String(repeating: "a", count: 1000)) == nil)
}

@Test(arguments: [
    (#""trackName":"SONG!","artistName":"someone","duration":102"#, true),
    (#""trackName":"Song""#, true),
    (#""trackName":"Other","artistName":"Someone""#, false),
    (#""trackName":"Song","artistName":"Other""#, false),
    (#""trackName":"Song","artistName":"Someone","duration":140"#, false),
])
func refusesLyricsOfAnotherSong(fields: String, isMatch: Bool) throws {
    let data = Data("{\(fields),\"syncedLyrics\":\"[00:01]Text\"}".utf8)
    #expect(try (LyricsParser.get(from: data, title: "Song", artist: "Someone", duration: 100) != nil) == isMatch)
}

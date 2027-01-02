#if DEBUG
import AppKit
import NotchCore
import SwiftUI

extension Snapshots {
    /// Tray and recorder, with made-up files in a temporary folder.
    @MainActor static func fileItems(now: Date) -> [(name: String, size: CGSize, view: AnyView)] {
        let size = IslandGeometry.expandedSize
        func tray(_ names: [String]) -> TrayService {
            let folder = FileManager.default.temporaryDirectory.appending(path: "notch-snapshots-\(UUID())")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var list = TrayList()
            for name in names { list.add(TrayItem(path: "/Users/demo/\(name)")) }
            try? JSONEncoder().encode(list).write(to: folder.appending(path: "tray.json"))
            defer { try? FileManager.default.removeItem(at: folder) }
            return TrayService(folder: folder)
        }
        let files = ["Budget.xlsx", "Notes.txt", "A very long name for a photo of the sea.jpg", "Song.mp3", "Invoice 2027.pdf", "Site.zip", "b.png"]
        let recordings = [("a", 42.0, 600.0), ("b", 754, 90_000), ("c", 3_671, 900_000)].map {
            Recording(url: URL(filePath: "/Users/demo/\($0.0).m4a"), date: now.addingTimeInterval(-$0.2), length: $0.1)
        }
        let levels = (0..<26).map { abs(sin(Double($0) * 0.7)) * 0.9 }
        let idle = RecorderPageView.Content(recordings: recordings, playing: recordings[1].url)
        let pages: [(String, RecorderPageView.Content)] = [
            ("empty", .init()), ("idle", idle), ("recording", .init(startedAt: now.addingTimeInterval(-3_725), levels: levels)),
            ("denied", .init(isDenied: true)), ("problem", .init(recordings: recordings, problem: "Recording stopped early")),
        ]
        var items: [(name: String, size: CGSize, view: AnyView)] = []
        for (suffix, inset) in [("", 0), ("-notch38", 38)] as [(String, CGFloat)] {
            let trays: [(String, [String], DropTargets?)] = [
                ("empty", [], nil), ("one", [files[2]], nil), ("five", Array(files.prefix(5)), nil), ("seven", files, nil),
                ("drop-keep", files, .init(canAirDrop: true, isOverAirDrop: false)),
                ("drop-airdrop", [], .init(canAirDrop: true, isOverAirDrop: true)),
                ("drop-promise", [], .init(canAirDrop: false, isOverAirDrop: false)),
            ]
            for (name, names, drop) in trays {
                items.append(("tray\(suffix)-\(name)", size, AnyView(TrayPageView(tray: tray(names), drop: drop, topInset: inset))))
            }
            for (name, content) in pages {
                items.append(("recorder\(suffix)-\(name)", size, AnyView(RecorderPageView(content: content, topInset: inset))))
            }
        }
        items.append(("recording-compact", CGSize(width: 292, height: 30),
                      AnyView(CompactRecordingView(startedAt: now.addingTimeInterval(-83), wingWidth: 56))))
        return items
    }
}
#endif

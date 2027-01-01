import AppKit
import NotchCore
import Observation

enum SourceHealth: Sendable { case starting, healthy, unavailable }

/// Where music information comes from. Conforming types are `@Observable`.
@MainActor protocol NowPlayingSource: AnyObject, Observable {
    var track: Track? { get }
    var artwork: NSImage? { get }
    var health: SourceHealth { get }
    func start()
    func stop()
    func togglePlayPause()
    func next()
    func previous()
    func seek(to seconds: TimeInterval)
}

import Foundation
import Observation

/// How the open island looks. The closed island stays black, like the notch it imitates.
public enum IslandLook: String, CaseIterable, Sendable { case dark, light, glass, clearGlass }

public enum HapticStrength: String, CaseIterable, Sendable { case off, light, strong }

/// How long music stays in the closed island after a pause.
public enum PausedMusic: String, CaseIterable, Sendable {
    case hideAtOnce, tenSeconds, oneMinute, keep

    public var limit: TimeInterval {
        switch self {
        case .hideAtOnce: 0
        case .tenSeconds: 10
        case .oneMinute: 60
        case .keep: .infinity
        }
    }
}

/// The idle island on a display without a notch. A narrow one leaves more room for menus.
public enum IslandWidth: String, CaseIterable, Sendable {
    case narrow, medium, wide

    public var points: CGFloat {
        switch self {
        case .narrow: 100
        case .medium: 140
        case .wide: 180
        }
    }
}

/// Everything the user can change, saved as it changes. Anything unreadable falls back to its default.
@MainActor @Observable public final class Preferences {
    public var look: IslandLook { didSet { save(look.rawValue, "look") } }
    public var haptics: HapticStrength { didSet { save(haptics.rawValue, "haptics") } }
    public var roundsScreenCorners: Bool { didSet { save(roundsScreenCorners, "roundsScreenCorners") } }

    /// When off, the island opens only with a click.
    public var opensOnHover: Bool { didSet { save(opensOnHover, "opensOnHover") } }
    /// Two fingers on the closed island change the song.
    public var swipesSongs: Bool { didSet { save(swipesSongs, "swipesSongs") } }
    public var pausedMusic: PausedMusic { didSet { save(pausedMusic.rawValue, "pausedMusic") } }
    public var showsOnAllDisplays: Bool { didSet { save(showsOnAllDisplays, "showsOnAllDisplays") } }
    public var hidesInFullscreen: Bool { didSet { save(hidesInFullscreen, "hidesInFullscreen") } }

    public var width: IslandWidth { didSet { save(width.rawValue, "width") } }

    public var showsTimers: Bool { didSet { save(showsTimers, "showsTimers") } }
    public var showsAgents: Bool { didSet { save(showsAgents, "showsAgents") } }
    /// Requests of Claude Code and Codex can be answered in the island. Adds a hook to their settings.
    public var answersAgents: Bool { didSet { save(answersAgents, "answersAgents") } }
    /// More than one activity at a time, in balls beside the island.
    public var showsBalls: Bool { didSet { save(showsBalls, "showsBalls") } }

    /// Pages of the open island.
    public var showsUsage: Bool { didSet { save(showsUsage, "showsUsage") } }
    public var showsMac: Bool { didSet { save(showsMac, "showsMac") } }
    public var showsTray: Bool { didSet { save(showsTray, "showsTray") } }
    public var showsRecorder: Bool { didSet { save(showsRecorder, "showsRecorder") } }

    public var noticesPower: Bool { didSet { save(noticesPower, "noticesPower") } }
    public var noticesHeadphones: Bool { didSet { save(noticesHeadphones, "noticesHeadphones") } }
    public var noticesVolume: Bool { didSet { save(noticesVolume, "noticesVolume") } }
    /// Takes the volume and brightness keys, so that macOS does not show its own display. Needs Accessibility.
    public var replacesSystemHUD: Bool { didSet { save(replacesSystemHUD, "replacesSystemHUD") } }
    public var noticesBrightness: Bool { didSet { save(noticesBrightness, "noticesBrightness") } }
    public var noticesAgents: Bool { didSet { save(noticesAgents, "noticesAgents") } }

    public var showsLockPlayer: Bool { didSet { save(showsLockPlayer, "showsLockPlayer") } }
    public var showsLockWidgets: Bool { didSet { save(showsLockWidgets, "showsLockWidgets") } }
    /// Looks up the title and artist online.
    public var showsLyrics: Bool { didSet { save(showsLyrics, "showsLyrics") } }

    public var hasSeenWelcome: Bool { didSet { save(hasSeenWelcome, "hasSeenWelcome") } }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func flag(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap(T.init) ?? fallback
        }
        look = choice("look", .dark)
        haptics = choice("haptics", .light)
        roundsScreenCorners = flag("roundsScreenCorners", false)
        opensOnHover = flag("opensOnHover", true)
        swipesSongs = flag("swipesSongs", true)
        pausedMusic = choice("pausedMusic", .tenSeconds)
        showsOnAllDisplays = flag("showsOnAllDisplays", true)
        hidesInFullscreen = flag("hidesInFullscreen", true)
        width = choice("width", .narrow)
        showsTimers = flag("showsTimers", true)
        showsAgents = flag("showsAgents", true)
        answersAgents = flag("answersAgents", false)
        showsBalls = flag("showsBalls", true)
        showsUsage = flag("showsUsage", true)
        showsMac = flag("showsMac", true)
        showsTray = flag("showsTray", true)
        showsRecorder = flag("showsRecorder", true)
        noticesPower = flag("noticesPower", true)
        noticesHeadphones = flag("noticesHeadphones", true)
        noticesVolume = flag("noticesVolume", true)
        noticesBrightness = flag("noticesBrightness", true)
        replacesSystemHUD = flag("replacesSystemHUD", false)
        noticesAgents = flag("noticesAgents", true)
        showsLockPlayer = flag("showsLockPlayer", true)
        showsLockWidgets = flag("showsLockWidgets", true)
        showsLyrics = flag("showsLyrics", true)
        hasSeenWelcome = flag("hasSeenWelcome", false)
    }

    /// Everything above except `hasSeenWelcome`. The weather city and Launch at Login are kept elsewhere.
    public func reset() {
        look = .dark
        haptics = .light
        roundsScreenCorners = false
        opensOnHover = true
        swipesSongs = true
        pausedMusic = .tenSeconds
        showsOnAllDisplays = true
        hidesInFullscreen = true
        width = .narrow
        showsTimers = true
        showsAgents = true
        answersAgents = false
        showsBalls = true
        showsUsage = true
        showsMac = true
        showsTray = true
        showsRecorder = true
        noticesPower = true
        noticesHeadphones = true
        noticesVolume = true
        noticesBrightness = true
        replacesSystemHUD = false
        noticesAgents = true
        showsLockPlayer = true
        showsLockWidgets = true
        showsLyrics = true
    }

    public func allows(_ notice: Notice) -> Bool {
        switch notice {
        case .charging, .lowBattery: noticesPower
        case .headphones: noticesHeadphones
        case .volume: noticesVolume
        case .brightness: noticesBrightness
        case .agentDone, .agentNeedsInput: noticesAgents && showsAgents
        }
    }

    private func save(_ value: Any, _ key: String) { defaults.set(value, forKey: key) }
}

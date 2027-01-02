import Foundation
import NotchCore
import Testing

@MainActor @Test func preferencesSurviveAndReset() throws {
    let name = "local.notch.tests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    defaults.set("plaid", forKey: "look")
    let preferences = Preferences(defaults: defaults)
    #expect(preferences.look == .dark)
    preferences.look = .glass
    preferences.noticesVolume = false
    preferences.hasSeenWelcome = true
    #expect(!preferences.replacesSystemHUD)
    preferences.replacesSystemHUD = true

    let reloaded = Preferences(defaults: defaults)
    #expect(reloaded.look == .glass)
    #expect(!reloaded.allows(.volume(level: 1, isMuted: false)))
    #expect(reloaded.allows(.brightness(level: 1)))

    reloaded.reset()
    let fresh = Preferences(defaults: defaults)
    #expect(fresh.look == .dark)
    #expect(!fresh.replacesSystemHUD)
    #expect(fresh.noticesVolume)
    #expect(fresh.hasSeenWelcome)
}

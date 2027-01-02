import AppKit
import NotchCore
import Observation
import SwiftUI

@MainActor @Observable final class LockModel {
    /// Large artwork, with lyrics when there are any. The widgets make room for it.
    var isExpanded = false
}

/// The player on the lock screen. Sits at the bottom of its transparent window, `maxSize` large, and grows upwards.
/// Anything outside the card must stay fully transparent, so that clicks reach the password field.
struct LockPlayerView: View {
    static let maxSize = CGSize(width: 420, height: 430)

    @Bindable var model: LockModel
    let source: any NowPlayingSource
    let lyrics: LyricsService
    let preferences: Preferences

    var body: some View {
        LockPlayerStage(model: model, source: source, lyrics: preferences.showsLyrics ? lyrics.lyrics : nil)
    }
}

/// Small widgets under the clock. Takes no clicks. Centred at the top of its transparent window.
struct LockWidgetsView: View {
    static let maxSize = CGSize(width: 760, height: 96)

    let model: LockModel
    let system: SystemServices

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            if !model.isExpanded {
                LockWidgetsRow(
                    weather: system.weather.report,
                    battery: system.power.battery,
                    timer: system.preferences.showsTimers ? system.timers.timers.first : nil,
                    agents: system.preferences.showsAgents ? system.agents.sessions : []
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .animation(reduceMotion ? IslandMotion.reduced : IslandMotion.close, value: model.isExpanded)
        .onAppear { system.weather.refreshIfStale() }
        // A Mac often sleeps locked, with the report from before.
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification)) { _ in
            system.weather.refreshIfStale()
        }
    }
}

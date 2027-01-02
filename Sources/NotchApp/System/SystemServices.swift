import NotchCore
import Observation

/// Everything the island shows besides music.
@MainActor final class SystemServices {
    let preferences = Preferences()
    let notices: NoticeCenter
    let weather = WeatherService()
    let power: PowerMonitor
    let timers = ClockTimerMonitor()
    let agents: AgentMonitor
    let usage = UsageMonitor()
    let mac = MacMonitor()
    let tray = TrayService()
    let recorder = VoiceRecorder()
    let keys: SystemKeyInterceptor
    private let volume: VolumeMonitor
    private let brightness: BrightnessMonitor
    private let headphones: HeadphoneMonitor
    private var isRunning = false

    init() {
        notices = NoticeCenter(preferences: preferences)
        power = PowerMonitor(notices: notices)
        agents = AgentMonitor(notices: notices)
        volume = VolumeMonitor(notices: notices)
        brightness = BrightnessMonitor(notices: notices)
        keys = SystemKeyInterceptor(preferences: preferences, volume: volume, brightness: brightness)
        headphones = HeadphoneMonitor(notices: notices)
    }

    func start() {
        power.start()
        volume.start()
        brightness.start()
        headphones.start()
        isRunning = true
        followPreferences()
    }

    /// What is switched off is not read either.
    private func followPreferences() {
        guard isRunning else { return }
        let (showsTimers, showsAgents, showsUsage) = withObservationTracking {
            _ = (preferences.noticesPower, preferences.noticesHeadphones, preferences.noticesVolume,
                 preferences.noticesBrightness, preferences.replacesSystemHUD, preferences.noticesAgents)
            return (preferences.showsTimers, preferences.showsAgents, preferences.showsUsage)
        } onChange: { [weak self] in
            Task { @MainActor in self?.followPreferences() }
        }
        keys.update()
        notices.clearIfUnwanted()
        showsTimers ? timers.start() : timers.stop()
        showsAgents ? agents.start() : agents.stop()
        if !showsUsage { usage.forget() }
    }

    func stop() {
        isRunning = false
        keys.stop()
        power.stop()
        volume.stop()
        brightness.stop()
        headphones.stop()
        timers.stop()
        agents.stop()
        recorder.shutDown()
        notices.clear()
    }
}

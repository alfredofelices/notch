import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let source: any NowPlayingSource = NowPlayingService()
    private let system = SystemServices()
    private lazy var welcome = WelcomeWindow(preferences: system.preferences)
    private lazy var settings = SettingsWindow(preferences: system.preferences, weather: system.weather) { [weak self] in self?.welcome.show() }
    private var statusItem: StatusItem?
    private var displays: DisplayManager?
    private var lockScreen: LockScreenController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        EditMenu.install()
        statusItem = StatusItem(source: source, weather: system.weather, recorder: system.recorder) { [weak self] in self?.settings.show() }
        displays = DisplayManager(source: source, system: system)
        lockScreen = LockScreenController(source: source, system: system)
        source.start()
        system.start()
        if !system.preferences.hasSeenWelcome { welcome.show() }
    }

    /// Opening the app again shows its settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        displays?.close()
        lockScreen?.close()
        source.stop()
        system.stop()
    }
}

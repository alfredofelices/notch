import AppKit
import NotchCore

/// Keeps one island per display, hidden where a fullscreen app is showing.
@MainActor final class DisplayManager {
    private let source: any NowPlayingSource
    private let system: SystemServices
    private let music: MusicPresence
    private let ringing: RingingHaptics
    private var corners: [CGDirectDisplayID: (frame: CGRect, masks: ScreenCorners)] = [:]
    private var controllers: [CGDirectDisplayID: IslandController] = [:]
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    private var isClosed = false
    private var pendingRefresh: Task<Void, Never>?

    /// Display changes arrive in bursts.
    private static let displayDebounce = Duration.milliseconds(200)
    /// A space change can be announced while both spaces are still on screen.
    private static let spaceSettle = Duration.milliseconds(500)

    init(source: any NowPlayingSource, system: SystemServices) {
        self.source = source
        self.system = system
        music = MusicPresence(source: source, preferences: system.preferences)
        ringing = RingingHaptics(system: system)
        let workspace = NSWorkspace.shared.notificationCenter
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.scheduleRefresh(after: Self.displayDebounce) }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.scheduleRefresh(after: Self.displayDebounce) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.scheduleRefresh(after: Self.displayDebounce) }
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observe(workspace, name) {
                $0.updateVisibility()
                $0.scheduleRefresh(after: Self.spaceSettle)
            }
        }
        observePreferences()
    }

    func close() {
        isClosed = true
        ringing.close()
        music.close()
        corners.values.forEach { $0.masks.close() }
        corners = [:]
        pendingRefresh?.cancel()
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
        controllers.values.forEach { $0.close() }
        controllers = [:]
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (DisplayManager) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        observers.append((center, token))
    }

    private func observePreferences() {
        guard !isClosed else { return }
        let preferences = system.preferences
        withObservationTracking {
            _ = (preferences.showsOnAllDisplays, preferences.hidesInFullscreen, preferences.roundsScreenCorners)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observePreferences() }
        }
        refresh()
    }

    private func fullscreenDisplays(among ids: Set<CGDirectDisplayID>) -> Set<CGDirectDisplayID> {
        system.preferences.hidesInFullscreen ? FullscreenDetector.fullscreenDisplays(among: ids) : []
    }

    private func scheduleRefresh(after delay: Duration) {
        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func updateVisibility() {
        let fullscreen = fullscreenDisplays(among: Set(controllers.keys))
        for (id, controller) in controllers { controller.setHidden(fullscreen.contains(id)) }
    }

    private func refresh() {
        let all = Dictionary(NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen) } },
                                 uniquingKeysWith: { first, _ in first })
        let screens = all.filter { system.preferences.showsOnAllDisplays || $0.key == CGMainDisplayID() }
        let fullscreen = fullscreenDisplays(among: Set(screens.keys))
        updateCorners(on: all)

        for (id, controller) in controllers where screens[id] == nil {
            controller.close()
            controllers[id] = nil
        }
        for (id, screen) in screens {
            // Compares what was derived from the metrics, so moving the Dock does not rebuild the island.
            if let current = controllers[id], current.geometry != IslandGeometry(screen: ScreenMetrics(screen)) {
                current.close()
                controllers[id] = nil
            }
            let controller = controllers[id] ?? IslandController(screen: screen, source: source, system: system, music: music)
            controllers[id] = controller
            controller.setHidden(fullscreen.contains(id))
            controller.refresh()
        }
    }

    private func updateCorners(on screens: [CGDirectDisplayID: NSScreen]) {
        for (id, current) in corners where !system.preferences.roundsScreenCorners || screens[id]?.frame != current.frame {
            current.masks.close()
            corners[id] = nil
        }
        guard system.preferences.roundsScreenCorners else { return }
        for (id, screen) in screens where corners[id] == nil { corners[id] = (screen.frame, ScreenCorners(screen: screen)) }
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

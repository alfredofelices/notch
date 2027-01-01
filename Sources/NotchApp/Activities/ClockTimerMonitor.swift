import AppKit
import notify
import NotchCore
import Observation

/// Follows the timers of the macOS Clock app. Read only.
@MainActor @Observable final class ClockTimerMonitor {
    /// Most important first.
    private(set) var timers: [ClockTimer] = []

    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var fileWatch: (any DispatchSourceFileSystemObject)?
    @ObservationIgnored private var token = NOTIFY_TOKEN_INVALID
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private var closeWatch: Task<Void, Never>?
    @ObservationIgnored private var recheck: Task<Void, Never>?
    @ObservationIgnored private var nextChange: Task<Void, Never>?

    private static let domain = "com.apple.mobiletimerd"
    private static let notification = "com.apple.mobiletimer-framework.preferences-and-notifications-changed"

    func start() {
        guard !isRunning else { return }
        isRunning = true
        notify_register_dispatch(Self.notification, &token, .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.storeChanged() }
        }
        observers = [NSWorkspace.didWakeNotification, NSWorkspace.didActivateApplicationNotification].map { name in
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { name == NSWorkspace.didWakeNotification ? self?.storeChanged() : self?.read() }
            }
        }
        watchFile()
        read()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        if token != NOTIFY_TOKEN_INVALID { notify_cancel(token) }
        token = NOTIFY_TOKEN_INVALID
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        closeWatch?.cancel()
        closeWatch = nil
        fileWatch?.cancel()
        fileWatch = nil
        recheck?.cancel()
        nextChange?.cancel()
        timers = []
    }

    /// Preferences files are replaced, never edited, so each change needs a new watch.
    private func watchFile() {
        fileWatch?.cancel()
        fileWatch = nil
        let file = URL.libraryDirectory.appending(path: "Preferences/\(Self.domain).plist").path
        let descriptor = open(file, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let watch = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                                                              eventMask: [.write, .extend, .delete, .rename, .link], queue: .main)
        watch.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.storeChanged() } }
        watch.setCancelHandler { close(descriptor) }
        watch.resume()
        fileWatch = watch
    }

    /// The notice can come just before the new values do, so look again shortly after.
    private func storeChanged() {
        read()
        recheck?.cancel()
        recheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self, isRunning else { return }
            watchFile()
            read()
        }
    }

    private func read() {
        guard isRunning else { return }
        CFPreferencesAppSynchronize(Self.domain as CFString)
        let value = CFPreferencesCopyAppValue("MTTimers" as CFString, Self.domain as CFString)
        let current = ActivityArbiter.sorted(ClockTimerParser.timers(from: value, now: .now))
        if current != timers { timers = current }

        updateCloseWatch()
        nextChange?.cancel()
        guard let date = ClockTimerParser.nextChange(of: current) else { return }
        nextChange = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow) + 0.05))
            guard !Task.isCancelled else { return }
            self?.read()
        }
    }

    /// macOS saves a change several seconds after making it, but answers with the new values at once.
    /// So look often while a timer exists or the user is in Clock, and not at all otherwise.
    private func updateCloseWatch() {
        let isNeeded = !timers.isEmpty || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.clock"
        guard isNeeded else {
            closeWatch?.cancel()
            closeWatch = nil
            return
        }
        guard closeWatch == nil else { return }
        closeWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500), tolerance: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                read()
            }
        }
    }
}

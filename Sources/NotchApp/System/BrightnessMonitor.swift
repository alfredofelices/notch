import AppKit
import NotchCore

@MainActor final class BrightnessMonitor: NSObject {
    private static weak var active: BrightnessMonitor?
    private let notices: NoticeCenter
    private var display: CGDirectDisplayID?
    private var last: Float = 0

    init(notices: NoticeCenter) { self.notices = notices }

    func start() {
        guard Self.active !== self, DisplayServices.shared != nil else { return }
        Self.active = self
        NotificationCenter.default.addObserver(self, selector: #selector(configure),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        configure()
    }

    func stop() {
        NotificationCenter.default.removeObserver(self)
        disconnect()
        if Self.active === self { Self.active = nil }
    }

    private func disconnect() {
        if let display { _ = DisplayServices.shared?.unregister(display, display) }
        display = nil
    }

    @objc private func configure() {
        disconnect()
        guard let api = DisplayServices.shared else { return }
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success,
              let id = ids.prefix(Int(count)).first(where: { CGDisplayIsBuiltin($0) != 0 }),
              api.canChange(id) else { return }
        var level: Float = 0
        guard api.get(id, &level) == 0 else { return }
        last = level
        // Lunar uses the display ID as the observer token, never an object pointer.
        guard api.register(id, id, Self.changed) == 0 else { return }
        display = id
    }

    func adjust(_ key: SystemKey.Key, fine: Bool) -> Bool {
        var level: Float = 0
        guard let display, let api = DisplayServices.shared, let set = api.set,
              api.canChange(display), api.get(display, &level) == 0, level.isFinite else { return false }
        let next = key.level(from: level, fine: fine)
        guard next == level || set(display, next) == 0 else { return false }
        // A consumed event need not appear in the HID event history.
        last = next
        notices.post(.brightness(level: Double(next)))
        return true
    }

    private nonisolated static let changed: CFNotificationCallback = { _, observer, _, _, info in
        guard let observer, let value = (info as NSDictionary?)?["value"] as? Double else { return }
        let id = UInt32(truncatingIfNeeded: UInt(bitPattern: observer))
        let isKeyPress = wasKeyPressed()
        DispatchQueue.main.async {
            guard let monitor = BrightnessMonitor.active, monitor.display == id else { return }
            monitor.changed(to: Float(value), isKeyPress: isKeyPress)
        }
    }

    private func changed(to level: Float, isKeyPress: Bool) {
        guard level.isFinite, abs(level - last) > 0.001 else { return }
        // An older notification may still be queued after the next key repeat.
        var current = level
        if isKeyPress, let display, let api = DisplayServices.shared,
           api.get(display, &current) == 0, current.isFinite {
            guard abs(current - last) > 0.001 else { return }
        } else {
            current = level
        }
        last = current
        if isKeyPress { notices.post(.brightness(level: Double(min(1, max(0, current))))) }
    }

    /// Only asks when events happened, never which keys, so it needs no permission.
    private nonisolated static func wasKeyPressed() -> Bool {
        func age(_ type: CGEventType) -> TimeInterval {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: type)
        }
        guard let systemDefined = CGEventType(rawValue: 14) else { return false } // NX_SYSDEFINED
        let clicks: [CGEventType] = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp]
        return SystemKeyPress.isRecent(systemEventAge: age(systemDefined), clickAges: clicks.map(age))
    }
}

private struct DisplayServices {
    static let shared = DisplayServices()
    let canChange: @convention(c) (UInt32) -> Bool
    let get: @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    typealias Setter = @convention(c) (UInt32, Float) -> Int32
    let set: Setter?
    let register: @convention(c) (UInt32, UInt32, CFNotificationCallback) -> Int32
    let unregister: @convention(c) (UInt32, UInt32) -> Int32

    private init?() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let can = dlsym(handle, "DisplayServicesCanChangeBrightness"),
              let read = dlsym(handle, "DisplayServicesGetBrightness"),
              let add = dlsym(handle, "DisplayServicesRegisterForBrightnessChangeNotifications"),
              let remove = dlsym(handle, "DisplayServicesUnregisterForBrightnessChangeNotifications")
        else { return nil }
        canChange = unsafeBitCast(can, to: type(of: canChange))
        get = unsafeBitCast(read, to: type(of: get))
        set = dlsym(handle, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: Setter.self) }
        register = unsafeBitCast(add, to: type(of: register))
        unregister = unsafeBitCast(remove, to: type(of: unregister))
    }
}

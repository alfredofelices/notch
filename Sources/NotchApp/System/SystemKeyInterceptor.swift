import AppKit
import NotchCore
import Observation

@MainActor @Observable final class SystemKeyInterceptor: NSObject {
    private(set) var trusted = false
    private let preferences: Preferences
    private let volume: VolumeMonitor
    private let brightness: BrightnessMonitor
    private var tap: CFMachPort?
    private var consumed = Set<SystemKey.Key>()
    private var watching = false
    @ObservationIgnored private lazy var feedback = NSSound(contentsOfFile:
        "/System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources/volume.aiff", byReference: true)

    init(preferences: Preferences, volume: VolumeMonitor, brightness: BrightnessMonitor) {
        self.preferences = preferences
        self.volume = volume
        self.brightness = brightness
    }

    func requestAccess() {
        let options = ["AXTrustedCheckOptionPrompt": true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
        update()
    }

    func update() {
        guard preferences.replacesSystemHUD else { return stop() }
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                name: NSApplication.didBecomeActiveNotification, object: nil)
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(refresh),
                name: .init("com.apple.accessibility.api"), object: nil, suspensionBehavior: .deliverImmediately)
        }
        refresh()
    }

    func stop() {
        guard watching else { return }
        watching = false
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        removeTap()
    }

    private func removeTap() {
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        consumed.removeAll()
    }

    @objc private func refresh() {
        guard watching else { return }
        trusted = AXIsProcessTrusted()
        guard trusted, preferences.noticesVolume || preferences.noticesBrightness else { return removeTap() }
        if let tap, CFMachPortIsValid(tap) { return }
        removeTap()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: 1 << 14, callback: Self.callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return }
        tap = port
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private nonisolated static let callback: CGEventTapCallBack = { _, type, event, context in
        let original = Unmanaged.passUnretained(event)
        guard let context else { return original }
        // The source is installed only on the main run loop.
        let handler = Unmanaged<SystemKeyInterceptor>.fromOpaque(context).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            MainActor.assumeIsolated {
                handler.consumed.removeAll()
                if let tap = handler.tap { CGEvent.tapEnable(tap: tap, enable: true) }
            }
            return original
        }
        guard type.rawValue == 14, let keyEvent = NSEvent(cgEvent: event),
              keyEvent.type == .systemDefined, keyEvent.subtype.rawValue == 8,
              let press = SystemKey(data1: keyEvent.data1) else { return original }
        let flags = keyEvent.modifierFlags
        let handled = MainActor.assumeIsolated { handler.handle(press, flags: flags) }
        return handled ? nil : original
    }

    private func handle(_ press: SystemKey, flags: NSEvent.ModifierFlags) -> Bool {
        let key = press.key
        if !press.isDown { return consumed.remove(key) != nil }
        if press.isRepeat {
            guard consumed.contains(key) else { return false }
            if key == .mute { return true }
        }
        consumed.remove(key)
        let modifiers = flags.intersection([.command, .control, .option, .shift])
        let fine = modifiers == [.option, .shift] && key != .mute
        let shift = modifiers == .shift && !key.isBrightness && key != .mute
        guard preferences.replacesSystemHUD, modifiers.isEmpty || fine || shift else { return false }
        if key.isBrightness {
            guard preferences.noticesBrightness, brightness.adjust(key, fine: fine) else { return false }
        } else {
            guard preferences.noticesVolume, volume.adjust(key, fine: fine) else { return false }
            if key != .mute {
                Task { @MainActor in
                    if UserDefaults.standard.bool(forKey: "com.apple.sound.beep.feedback") != flags.contains(.shift) {
                        feedback?.stop()
                        feedback?.play()
                    }
                }
            }
        }
        consumed.insert(key)
        return true
    }
}

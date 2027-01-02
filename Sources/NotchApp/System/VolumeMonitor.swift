import AudioToolbox
import NotchCore

@MainActor final class VolumeMonitor {
    private struct Reading {
        let level: Float
        let muted: Bool
    }

    private let notices: NoticeCenter
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var device: AudioObjectID = 0
    private var last: Reading?
    private var settleUntil: ContinuousClock.Instant = .now
    private var isRunning = false
    private var selectors: Set<AudioObjectPropertySelector> = []
    private var lateAttach: Task<Void, Never>?
    private static weak var active: VolumeMonitor?

    /// A C function, because Core Audio cannot match a Swift closure again to remove it.
    /// Called on a Core Audio thread.
    private nonisolated static let listener: AudioObjectPropertyListenerProc = { object, _, _, _ in
        DispatchQueue.main.async { VolumeMonitor.active?.propertyChanged(on: object) }
        return noErr
    }

    init(notices: NoticeCenter) { self.notices = notices }

    private var output: AudioObjectPropertyAddress {
        .init(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
              mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private func property(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput,
              mElement: kAudioObjectPropertyElementMain)
    }

    func start() {
        guard !isRunning else { return }
        var address = output
        guard AudioObjectAddPropertyListener(system, &address, Self.listener, nil) == noErr else { return }
        Self.active = self
        isRunning = true
        adoptOutput(settle: false)
    }

    func stop() {
        guard isRunning else { return }
        var address = output
        AudioObjectRemovePropertyListener(system, &address, Self.listener, nil)
        isRunning = false
        if Self.active === self { Self.active = nil }
        detach()
    }

    private func propertyChanged(on object: AudioObjectID) {
        if object == system { adoptOutput(settle: true) } else { changed(object) }
    }

    private func detach() {
        lateAttach?.cancel()
        for selector in selectors {
            var address = property(selector)
            AudioObjectRemovePropertyListener(device, &address, Self.listener, nil)
        }
        selectors = []
        last = nil
        device = 0
    }

    private func adoptOutput(settle: Bool) {
        guard isRunning else { return }
        let id = read(system, output, UInt32.self) ?? 0
        guard id != device else { return }
        detach()
        guard id != 0 else { return }
        device = id
        // Bluetooth devices report their real volume a moment after connecting.
        settleUntil = .now + .seconds(settle ? 2 : 0)
        attach()
        changed(id)
        guard settle else { return }
        // Some only gain a volume control by then.
        lateAttach = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, let self else { return }
            attach()
            changed(id)
        }
    }

    private func attach() {
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute]
        where !selectors.contains(selector) {
            var address = property(selector)
            guard AudioObjectHasProperty(device, &address),
                  AudioObjectAddPropertyListener(device, &address, Self.listener, nil) == noErr else { continue }
            selectors.insert(selector)
        }
    }

    func adjust(_ key: SystemKey.Key, fine: Bool) -> Bool {
        var volume = property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        var mute = property(kAudioDevicePropertyMute)
        var writable = DarwinBoolean(false)
        guard device != 0, read(system, output, UInt32.self) == device,
              AudioObjectIsPropertySettable(device, &volume, &writable) == noErr, writable.boolValue,
              let level = read(device, volume, Float.self), level.isFinite,
              let muted = read(device, mute, UInt32.self) else { return false }
        let next = key.volume(from: level, muted: muted != 0, fine: fine)
        let changesMute = next.muted != (muted != 0)
        if changesMute {
            guard AudioObjectIsPropertySettable(device, &mute, &writable) == noErr, writable.boolValue else { return false }
        }
        if next.level != level && !write(&volume, next.level) { return false }
        if changesMute && !write(&mute, UInt32(next.muted ? 1 : 0)) {
            // macOS will handle this press. Avoid stepping the volume twice.
            if next.level != level { _ = write(&volume, level) }
            return false
        }
        last = Reading(level: next.level, muted: next.muted)
        notices.post(.volume(level: Double(next.level), isMuted: next.muted))
        return true
    }

    private func write<T: BitwiseCopyable>(_ address: inout AudioObjectPropertyAddress, _ value: T) -> Bool {
        var value = value
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    private func changed(_ id: AudioObjectID) {
        guard id == device, read(system, output, UInt32.self) == id,
              let level = read(id, property(kAudioHardwareServiceDeviceProperty_VirtualMainVolume), Float.self),
              level.isFinite else { return }
        let isMuted = read(id, property(kAudioDevicePropertyMute), UInt32.self).map { $0 != 0 } ?? last?.muted ?? false
        let current = Reading(level: min(1, max(0, level)), muted: isMuted)
        defer { last = current }
        guard let last, .now >= settleUntil,
              last.muted != current.muted || abs(last.level - current.level) > 0.00001 else { return }
        notices.post(.volume(level: Double(current.level), isMuted: current.muted))
    }

    private func read<T: Numeric & BitwiseCopyable>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress,
                                                   _ type: T.Type) -> T? {
        var address = address
        var size = UInt32(MemoryLayout<T>.size)
        var value: T = 0
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
}

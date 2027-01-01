import CoreAudio
import Foundation
import NotchCore

/// Posts a notice when Bluetooth headphones connect.
///
/// Watches the Core Audio device list, which needs no Bluetooth permission.
@MainActor final class HeadphoneMonitor {
    private struct Device {
        /// The Bluetooth address when the UID carries one, so the devices of one headset share it.
        let key: String
        let name: String
        let hasAddress: Bool
    }

    /// Waits before each read: one at once, then three retries over about 4 s while the battery is missing.
    private static let delays: [Duration] = [.zero, .milliseconds(800), .milliseconds(1300), .milliseconds(1900)]

    private let notices: NoticeCenter
    private var arrivals = HeadphoneArrivals()
    private var pending: [String: Task<Void, Never>] = [:]
    private var isListening = false
    private var isRunning = false

    init(notices: NoticeCenter) {
        self.notices = notices
    }

    func start() {
        guard !isRunning else { return }
        if !isListening {
            var list = Self.deviceList
            let status = AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &list, .main
            ) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.devicesChanged() }
            }
            guard status == noErr else {
                NSLog("Notch: cannot watch audio devices (%d)", status)
                return
            }
            isListening = true
        }
        isRunning = true
        arrivals = HeadphoneArrivals()
        devicesChanged()
    }

    /// The listener stays registered: a Swift closure is bridged to a new block on every call,
    /// so Core Audio cannot match it for removal.
    func stop() {
        isRunning = false
        pending.values.forEach { $0.cancel() }
        pending = [:]
    }

    private func devicesChanged() {
        guard isRunning else { return }
        let devices = Dictionary(Self.bluetoothOutputs().map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let arrived = arrivals.update(present: Set(devices.keys), at: Date())

        for key in pending.keys where devices[key] == nil {
            pending.removeValue(forKey: key)?.cancel()
        }
        for device in arrived.compactMap({ devices[$0] }) {
            pending[device.key] = Task { [weak self] in await self?.announce(device) }
        }
    }

    private func announce(_ device: Device) async {
        var found: HeadphoneStatus?
        for delay in Self.delays {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            guard let report = await Self.bluetoothReport() else { continue }
            // The device may have gone while the report was being read.
            guard !Task.isCancelled else { return }
            // With an address, never fall back to the name: another headset may share it.
            let status = HeadphoneParser.status(from: report, matching: device.hasAddress ? device.key : device.name)
            found = status ?? found
            if found?.percent != nil { break }
        }
        pending[device.key] = nil
        guard let found else { return }
        arrivals.announced(device.key)
        notices.post(.headphones(found))
    }

    private nonisolated static func bluetoothReport() async -> Data? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let output = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
                process.arguments = ["SPBluetoothDataType", "-json"]
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                } catch {
                    NSLog("Notch: cannot run system_profiler: %@", error.localizedDescription)
                    return continuation.resume(returning: nil)
                }
                let pid = process.processIdentifier
                let timeout = DispatchWorkItem { kill(pid, SIGKILL) }
                DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeout)
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                timeout.cancel()
                continuation.resume(returning: process.terminationStatus == 0 ? data : nil)
            }
        }
    }

    // MARK: Core Audio

    private static var deviceList: AudioObjectPropertyAddress { address(kAudioHardwarePropertyDevices) }

    private static func address(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func bluetoothOutputs() -> [Device] {
        var list = deviceList
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).compactMap { bluetoothOutput($0) }
    }

    private static func bluetoothOutput(_ id: AudioObjectID) -> Device? {
        var transportAddress = address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &transportAddress, 0, nil, &size, &transport) == noErr,
              transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
        else { return nil }

        var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
        var streamsSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamsSize) == noErr, streamsSize > 0,
              let name = string(id, kAudioObjectPropertyName)
        else { return nil }

        // Bluetooth UIDs look like "00-11-22-33-44-55:output".
        let prefix = string(id, kAudioDevicePropertyDeviceUID)?.split(separator: ":").first.map(String.init)
        let isAddress = prefix?.wholeMatch(of: /(?:[0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}/) != nil
        return Device(key: isAddress ? prefix! : name, name: name, hasAddress: isAddress)
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var property = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}

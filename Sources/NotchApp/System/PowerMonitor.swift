import IOKit.ps
import NotchCore
import Observation

@MainActor @Observable final class PowerMonitor {
    private(set) var battery: BatteryStatus?
    private let notices: NoticeCenter
    @ObservationIgnored private var alarm = LowBatteryAlarm()
    @ObservationIgnored private var source: CFRunLoopSource?
    private static weak var active: PowerMonitor?

    init(notices: NoticeCenter) { self.notices = notices }

    func start() {
        guard source == nil else { return }
        Self.active = self
        alarm = LowBatteryAlarm()
        source = IOPSNotificationCreateRunLoopSource({ _ in
            MainActor.assumeIsolated { PowerMonitor.active?.refresh() }
        }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        refresh()
    }

    func stop() {
        if let source { CFRunLoopSourceInvalidate(source) }
        source = nil
        if Self.active === self { Self.active = nil }
    }

    private func refresh() {
        let current = Self.readBattery()
        if battery != current { battery = current }
        if let current, let notice = alarm.update(current) { notices.post(notice) }
    }

    private static func readBattery() -> BatteryStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let capacity = data[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = data[kIOPSMaxCapacityKey] as? Int, maximum > 0,
                  let state = data[kIOPSPowerSourceStateKey] as? String else { continue }
            return BatteryStatus(percent: capacity * 100 / maximum,
                                 isPluggedIn: state == kIOPSACPowerValue,
                                 isCharging: data[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }
}

import Darwin
import Foundation
import Observation

/// Processor, memory and disk of this Mac. Measures only when asked to.
@MainActor @Observable final class MacMonitor {
    struct Level: Equatable {
        var fraction: Double
        var detail: String
    }

    /// `nil` until there are two samples to compare.
    private(set) var processor: Level?
    private(set) var memory: Level?
    private(set) var disk: Level?
    @ObservationIgnored private var ticks: (busy: UInt64, all: UInt64)?

    func forgetProcessor() { ticks = nil }

    func refresh() {
        let now = Self.processorTicks()
        if let now, let ticks, now.all > ticks.all, now.busy >= ticks.busy {
            processor = Level(fraction: Double(now.busy - ticks.busy) / Double(now.all - ticks.all),
                              detail: "\(ProcessInfo.processInfo.activeProcessorCount) cores")
        }
        ticks = now
        if let used = Self.usedMemory() {
            let all = ProcessInfo.processInfo.physicalMemory
            memory = Level(fraction: min(1, Double(used) / Double(all)), detail: Self.size(Int64(used), .memory))
        }
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        if let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys),
           let all = values.volumeTotalCapacity, all > 0, let free = values.volumeAvailableCapacityForImportantUsage {
            disk = Level(fraction: min(1, max(0, 1 - Double(free) / Double(all))), detail: Self.size(free, .file) + " free")
        }
    }

    private static func size(_ bytes: Int64, _ style: ByteCountFormatter.CountStyle) -> String {
        let format = ByteCountFormatter()
        format.countStyle = style
        format.allowedUnits = bytes < 1_000_000_000 ? .useMB : bytes < 1_000_000_000_000 ? .useGB : .useTB
        format.isAdaptive = false
        return format.string(fromByteCount: bytes)
    }

    private static let host = mach_host_self()

    private static func processorTicks() -> (busy: UInt64, all: UInt64)? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard status == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        let busy = UInt64(user) + UInt64(system) + UInt64(nice)
        return (busy, busy + UInt64(idle))
    }

    /// As Activity Monitor counts it: apps, wired and compressed, without what can be freed at once.
    private static func usedMemory() -> UInt64? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard status == KERN_SUCCESS else { return nil }
        let apps = UInt64(info.internal_page_count) - min(UInt64(info.internal_page_count), UInt64(info.purgeable_count))
        return (apps + UInt64(info.wire_count) + UInt64(info.compressor_page_count)) * UInt64(getpagesize())
    }
}

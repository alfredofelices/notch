import Foundation

/// Reads `system_profiler SPBluetoothDataType -json`.
public enum HeadphoneParser {
    private static let appleVendorID = 0x004C

    // From the `public.bluetooth-vendor-product-id` tags in macOS's CoreTypes.bundle (listed there in decimal).
    private static let appleKinds: [Int: HeadphoneStatus.Kind] = [
        0x2002: .airPods, 0x200F: .airPods, 0x2013: .airPods,
        0x2019: .airPods, 0x201B: .airPods, 0x201C: .airPods, 0x201E: .airPods, 0x2020: .airPods,
        0x200E: .airPodsPro, 0x2014: .airPodsPro, 0x2024: .airPodsPro, 0x2027: .airPodsPro,
        0x200A: .airPodsMax, 0x201F: .airPodsMax, 0x202D: .airPodsMax,
    ]

    /// The connected headphones with this Bluetooth address or name.
    /// `nil` when there is no such connected device or it is not something worn on the head.
    public static func status(from json: Data, matching query: String) -> HeadphoneStatus? {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let bluetooth = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
              let connected = bluetooth["device_connected"] as? [[String: Any]]
        else { return nil }

        let wantedAddress = address(query)
        for (name, value) in connected.flatMap({ $0 }) {
            guard let fields = value as? [String: Any] else { continue }
            let matches = wantedAddress == nil
                ? name == query
                : (fields["device_address"] as? String).flatMap(address) == wantedAddress
            if matches { return status(name: name, fields: fields) }
        }
        return nil
    }

    private static func status(name: String, fields: [String: Any]) -> HeadphoneStatus? {
        let appleKind = hex(fields["device_vendorID"]) == appleVendorID
            ? hex(fields["device_productID"]).flatMap { appleKinds[$0] }
            : nil
        switch fields["device_minorType"] as? String {
        case "Headphones", "Headset": break
        // macOS sometimes omits the type, including for AirPods.
        case nil where appleKind != nil: break
        default: return nil
        }

        let buds = ["device_batteryLevelLeft", "device_batteryLevelRight"].compactMap { percent(fields[$0]) }
        return HeadphoneStatus(
            name: name,
            kind: appleKind ?? kind(fromName: name),
            percent: buds.min() ?? percent(fields["device_batteryLevelMain"])
        )
    }

    private static func kind(fromName name: String) -> HeadphoneStatus.Kind {
        let name = name.lowercased()
        guard name.contains("airpods") else { return .other }
        if name.contains("max") { return .airPodsMax }
        return name.contains("pro") ? .airPodsPro : .airPods
    }

    /// Twelve hex digits with the separators removed, or `nil` if the text is not an address.
    private static func address(_ text: String) -> String? {
        let digits = text.uppercased().filter { $0 != ":" && $0 != "-" }
        return digits.count == 12 && digits.allSatisfy(\.isHexDigit) ? digits : nil
    }

    private static func hex(_ value: Any?) -> Int? {
        guard let text = value as? String, text.lowercased().hasPrefix("0x") else { return nil }
        return Int(text.dropFirst(2), radix: 16)
    }

    /// 0% is what macOS reports when it does not know, so it counts as unknown.
    private static func percent(_ value: Any?) -> Int? {
        guard let text = value as? String, text.hasSuffix("%"),
              let number = Int(text.dropLast()), (1...100).contains(number)
        else { return nil }
        return number
    }
}

/// Decides which appearing devices deserve a notice.
public struct HeadphoneArrivals: Sendable {
    private static let quietPeriod: TimeInterval = 10

    private var present: Set<String>?
    /// Present devices the user already knows about: there at launch, announced, or back too soon.
    private var settled: Set<String> = []
    private var departures: [String: Date] = [:]

    public init() {}

    /// Returns the keys to announce. The first call only records what is already there.
    public mutating func update(present now: Set<String>, at date: Date) -> Set<String> {
        guard let before = present else {
            present = now
            settled = now
            return []
        }
        present = now
        for key in before.subtracting(now) where settled.remove(key) != nil {
            departures[key] = date
        }
        departures = departures.filter { date.timeIntervalSince($0.value) < Self.quietPeriod }

        let appeared = now.subtracting(before)
        let returning = appeared.filter { departures[$0] != nil }
        settled.formUnion(returning)
        return appeared.subtracting(returning)
    }

    public mutating func announced(_ key: String) {
        if present?.contains(key) == true { settled.insert(key) }
    }
}

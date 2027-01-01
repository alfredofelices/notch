import Foundation
import Testing
@testable import NotchCore

private func bluetooth(_ devices: [(String, [String: String])]) throws -> Data {
    try JSONSerialization.data(withJSONObject: [
        "SPBluetoothDataType": [["device_connected": devices.map { [$0.0: $0.1] }]]
    ])
}

private let address = "00:11:22:33:44:55"

private func device(_ fields: [String: String], name: String = "Test Buds") throws -> HeadphoneStatus? {
    let all = ["device_address": address].merging(fields) { _, new in new }
    return HeadphoneParser.status(from: try bluetooth([(name, all)]), matching: name)
}

@Test func percentIsTheLowestBudAndNeverTheCase() throws {
    let status = try device([
        "device_minorType": "Headphones",
        "device_batteryLevelLeft": "85%", "device_batteryLevelRight": "70%",
        "device_batteryLevelMain": "90%", "device_batteryLevelCase": "10%",
    ])
    #expect(status == HeadphoneStatus(name: "Test Buds", kind: .other, percent: 70))
}

@Test func percentFallsBackToMainThenNil() throws {
    #expect(try device(["device_minorType": "Headset", "device_batteryLevelMain": "40%"])?.percent == 40)
    #expect(try device(["device_minorType": "Headphones", "device_batteryLevelCase": "50%"])?.percent == nil)
}

@Test(arguments: ["0%", "", "high", "250%", "-5%"])
func unusableBatteryIsUnknown(_ level: String) throws {
    #expect(try device(["device_minorType": "Headphones", "device_batteryLevelMain": level])?.percent == nil)
}

@Test(arguments: [
    ("0x2002", HeadphoneStatus.Kind.airPods), ("0x200F", .airPods), ("0x2013", .airPods), ("0x201B", .airPods),
    ("0x200E", .airPodsPro), ("0x2014", .airPodsPro), ("0x2027", .airPodsPro),
    ("0x200A", .airPodsMax), ("0x201F", .airPodsMax), ("0x200B", .other),
])
func appleProductIDsChooseTheKind(_ id: String, _ kind: HeadphoneStatus.Kind) throws {
    let status = try device(["device_minorType": "Headphones", "device_vendorID": "0x004C", "device_productID": id])
    #expect(status?.kind == kind)
}

@Test(arguments: [
    ("Sam's AirPods Pro", HeadphoneStatus.Kind.airPodsPro), ("AirPods Max", .airPodsMax),
    ("airpods", .airPods), ("Studio Cans", .other),
])
func nameDecidesWhenTheIDDoesNot(_ name: String, _ kind: HeadphoneStatus.Kind) throws {
    #expect(try device(["device_minorType": "Headphones"], name: name)?.kind == kind)
}

@Test func anotherVendorsIDIsNotApples() throws {
    let status = try device(["device_minorType": "Headphones", "device_vendorID": "0x0103", "device_productID": "0x200E"])
    #expect(status?.kind == .other)
}

@Test func airPodsWithoutAMinorTypeStillCount() throws {
    let status = try device(["device_vendorID": "0x004C", "device_productID": "0x200F"])
    #expect(status?.kind == .airPods)
}

@Test(arguments: ["Speaker", "Mouse", nil])
func otherDevicesAreNotHeadphones(_ minorType: String?) throws {
    #expect(try device(minorType.map { ["device_minorType": $0] } ?? [:]) == nil)
}

@Test(arguments: ["00:11:22:33:44:55", "00-11-22-33-44-55"])
func findsByAddressInAnyFormat(_ query: String) throws {
    let data = try bluetooth([("Test Buds", ["device_address": address, "device_minorType": "Headphones"])])
    #expect(HeadphoneParser.status(from: data, matching: query)?.name == "Test Buds")
}

@Test func missingOrBrokenInputGivesNothing() throws {
    let disconnected = Data(#"{"SPBluetoothDataType":[{"device_not_connected":[{"Test Buds":{"device_minorType":"Headphones"}}]}]}"#.utf8)
    #expect(HeadphoneParser.status(from: disconnected, matching: "Test Buds") == nil)
    #expect(HeadphoneParser.status(from: Data("nonsense".utf8), matching: "Test Buds") == nil)
    #expect(HeadphoneParser.status(from: try bluetooth([]), matching: "Test Buds") == nil)
}

private let start = Date(timeIntervalSinceReferenceDate: 0)

@Test func devicesPresentAtLaunchAreNotArrivals() {
    var arrivals = HeadphoneArrivals()
    #expect(arrivals.update(present: ["a"], at: start).isEmpty)
    #expect(arrivals.update(present: ["a", "b"], at: start + 1) == ["b"])
    #expect(arrivals.update(present: ["a", "b"], at: start + 2).isEmpty)
}

@Test func quickReconnectIsQuiet() {
    var arrivals = HeadphoneArrivals()
    _ = arrivals.update(present: [], at: start)
    #expect(arrivals.update(present: ["a"], at: start + 1) == ["a"])
    arrivals.announced("a")
    _ = arrivals.update(present: [], at: start + 60)
    #expect(arrivals.update(present: ["a"], at: start + 69).isEmpty)
    // A drop after a quiet reconnect stays quiet too.
    _ = arrivals.update(present: [], at: start + 70)
    #expect(arrivals.update(present: ["a"], at: start + 71).isEmpty)
    _ = arrivals.update(present: [], at: start + 80)
    #expect(arrivals.update(present: ["a"], at: start + 91) == ["a"])
}

@Test func aDropBeforeTheNoticeDoesNotSwallowIt() {
    var arrivals = HeadphoneArrivals()
    _ = arrivals.update(present: [], at: start)
    #expect(arrivals.update(present: ["a"], at: start + 1) == ["a"])
    _ = arrivals.update(present: [], at: start + 2)
    #expect(arrivals.update(present: ["a"], at: start + 3) == ["a"])
}

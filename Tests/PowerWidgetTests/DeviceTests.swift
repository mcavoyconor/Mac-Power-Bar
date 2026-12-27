import IOKit.ps
import Testing
@testable import PowerWidget

struct DeviceTests {
    private let airPods = "Sam’s AirPods Pro"

    /// An accessory as macOS describes it.
    private func source(_ name: String, category: String, percent: Int, isCharging: Bool = false,
                        group: String? = nil, part: String? = nil) -> [String: Any] {
        var details: [String: Any] = [kIOPSNameKey: name,
                                      kIOPSCurrentCapacityKey: percent,
                                      kIOPSMaxCapacityKey: 100,
                                      kIOPSIsPresentKey: true,
                                      kIOPSIsChargingKey: isCharging,
                                      "Accessory Category": category]
        details["Group Identifier"] = group
        details["Part Identifier"] = part
        return details
    }

    private func earbud(_ side: String, percent: Int, isCharging: Bool = false) -> [String: Any] {
        source(airPods, category: "Headset", percent: percent, isCharging: isCharging, group: "A", part: side)
    }

    private var airPodsCase: [String: Any] {
        source(airPods + " Case", category: "Audio Battery Case", percent: 45, group: "A", part: "Case")
    }

    @Test func joinsEarbudsButNotTheirCase() throws {
        // macOS lists them in any order.
        let devices = DeviceReader.devices(from: [airPodsCase, earbud("Right", percent: 83), earbud("Left", percent: 100)])
        #expect(devices.map(\.kind) == [.airPods, .chargingCase])
        let earbuds = try #require(devices.first)
        #expect(earbuds.percent == 83)
        #expect(earbuds.levels == "Left 100% · Right 83%")
        #expect(devices.last?.percent == 45)
        #expect(devices.last?.earbuds.isEmpty == true)
    }

    @Test func readsEarbudsListedAsOneSource() throws {
        var both = source(airPods, category: "Headset", percent: 60, group: "A")
        both["Combined Parts"] = [earbud("Left", percent: 72), earbud("Right", percent: 60)]
        let devices = DeviceReader.devices(from: [both, airPodsCase])
        #expect(devices.count == 2)
        #expect(devices.first?.percent == 60)
        #expect(devices.first?.levels == "Left 72% · Right 60%")
    }

    @Test func showsWhicheverPartsAreInRange() {
        #expect(DeviceReader.devices(from: [airPodsCase]).map(\.kind) == [.chargingCase])
        #expect(DeviceReader.devices(from: [earbud("Left", percent: 50)]).map(\.levels) == ["Left 50%"])
    }

    @Test func earbudsAreOnlyChargingIfBothAre() {
        let left = earbud("Left", percent: 10, isCharging: true)
        let one = DeviceReader.devices(from: [left, earbud("Right", percent: 10)])
        let both = DeviceReader.devices(from: [left, earbud("Right", percent: 10, isCharging: true)])
        #expect(one.map(\.isCharging) == [false])
        #expect(both.map(\.isCharging) == [true])
        // Low is a warning to charge, so it doesn't apply once they are.
        #expect(one.map(\.isLow) == [true])
        #expect(both.map(\.isLow) == [false])
    }

    @Test func keepsOtherDevicesSeparate() {
        let devices = DeviceReader.devices(from: [source("Mouse", category: "Mouse", percent: 89),
                                                  source("Keyboard", category: "Keyboard", percent: 93),
                                                  source("Gamepad", category: "Game Controller", percent: 40)])
        #expect(devices.map(\.name) == ["Gamepad", "Keyboard", "Mouse"])
        #expect(devices.map(\.kind) == [.other, .keyboard, .mouse])
    }

    @Test func worksOutThePercentage() {
        var mouse = source("Mouse", category: "Mouse", percent: 30)
        mouse[kIOPSMaxCapacityKey] = 60
        #expect(DeviceReader.devices(from: [mouse]).map(\.percent) == [50])
    }

    @Test func skipsAnythingAbsentOrUnreadable() {
        var absent = source("Mouse", category: "Mouse", percent: 50)
        absent[kIOPSIsPresentKey] = false
        var noMaximum = source("Keyboard", category: "Keyboard", percent: 50)
        noMaximum[kIOPSMaxCapacityKey] = 0
        #expect(DeviceReader.devices(from: [absent, noMaximum, [:]]).isEmpty)
    }
}

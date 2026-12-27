import Testing
@testable import PowerWidget

/// Figures are from a real MacBook being plugged in and unplugged.
struct PlugChangeTests {
    private func onBattery(_ watts: Double) -> PowerReading {
        PowerReading(isPluggedIn: false, batteryWatts: watts)
    }

    private func pluggedIn(charger: Double, battery: Double) -> PowerReading {
        PowerReading(isPluggedIn: true, chargerWatts: charger, batteryWatts: battery)
    }

    @Test func holdsTheLastGoodFigureAfterUnplugging() {
        var change = PlugChange()
        var steady = pluggedIn(charger: 64, battery: -56), early = onBattery(-51.8), settled = onBattery(4.5)

        #expect(change.hold(&steady, at: 100) == nil)
        #expect(steady.systemWatts == 8)

        #expect(change.hold(&early, at: 101) == 3)
        #expect(early.systemWatts == 8)
        #expect(early.batteryWatts == 8)

        #expect(change.hold(&settled, at: 104) == nil)
        #expect(settled.systemWatts == 4.5)
    }

    @Test func holdsWhileChargingBuildsUp() {
        var change = PlugChange()
        var steady = onBattery(4.8), early = pluggedIn(charger: 41, battery: -9.6), settled = pluggedIn(charger: 64, battery: -56)

        #expect(change.hold(&steady, at: 0) == nil)
        #expect(change.hold(&early, at: 1) == 8)
        #expect(early.systemWatts == 4.8)
        #expect(early.chargerWatts == 41)
        #expect(change.hold(&settled, at: 9) == nil)
        #expect(settled.systemWatts == 8)
    }

    @Test func startsAgainWhenUnpluggedBeforeSettling() {
        var change = PlugChange()
        var steady = onBattery(4.8), charging = pluggedIn(charger: 41, battery: -9.6), unplugged = onBattery(-13.5)

        _ = change.hold(&steady, at: 0)
        _ = change.hold(&charging, at: 1)
        #expect(change.hold(&unplugged, at: 5) == 3)
        #expect(unplugged.systemWatts == 4.8)
    }

    @Test func firstReadingIsNeverHeld() {
        var change = PlugChange()
        var first = pluggedIn(charger: 30, battery: -20)
        #expect(change.hold(&first, at: 0) == nil)
        #expect(first.systemWatts == 10)
    }
}

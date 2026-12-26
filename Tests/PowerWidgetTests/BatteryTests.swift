import IOKit.ps
import Testing
@testable import PowerWidget

struct BatteryTimeTests {
    /// The battery as macOS describes it.
    private func details(onBattery: Bool, percent: Int = 50, toEmpty: Int = 0, toFull: Int = 0,
                         isCharging: Bool = false) -> [String: Any] {
        [kIOPSPowerSourceStateKey: onBattery ? kIOPSBatteryPowerValue : kIOPSACPowerValue,
         kIOPSCurrentCapacityKey: percent,
         kIOPSTimeToEmptyKey: toEmpty,
         kIOPSTimeToFullChargeKey: toFull,
         kIOPSIsChargingKey: isCharging]
    }

    @Test func usesTheEstimateWhenSourcesAgree() {
        #expect(PowerReading.BatteryTime(details: details(onBattery: true, toEmpty: 120),
                                         isPluggedIn: false, isCharging: false, limit: nil) == .untilEmpty(minutes: 120))
        #expect(PowerReading.BatteryTime(details: details(onBattery: false, toFull: 60, isCharging: true),
                                         isPluggedIn: true, isCharging: true, limit: nil) == .untilFull(minutes: 60))
    }

    @Test func minusOneMeansStillCalculating() {
        #expect(PowerReading.BatteryTime(details: details(onBattery: true, toEmpty: -1),
                                         isPluggedIn: false, isCharging: false, limit: nil) == .untilEmpty(minutes: nil))
    }

    @Test func ignoresAnOldEstimateJustAfterUnplugging() {
        #expect(PowerReading.BatteryTime(details: details(onBattery: false, toFull: 60, isCharging: true),
                                         isPluggedIn: false, isCharging: false, limit: 80) == .untilEmpty(minutes: nil))
    }

    @Test func ignoresAnOldEstimateJustAfterPluggingIn() {
        let old = details(onBattery: true, toEmpty: 120)
        #expect(PowerReading.BatteryTime(details: old, isPluggedIn: true, isCharging: true, limit: nil) == .untilFull(minutes: nil))
        #expect(PowerReading.BatteryTime(details: old, isPluggedIn: true, isCharging: false, limit: nil) == nil)
    }

    @Test func scalesTheEstimateToTheChargeLimit() {
        #expect(PowerReading.BatteryTime(percent: 60, limit: 80, isCharged: false, isCharging: true, minutesToFull: 40)
                == .untilLimit(percent: 80, minutes: 20))
        #expect(PowerReading.BatteryTime(percent: 80, limit: 80, isCharged: false, isCharging: false, minutesToFull: nil)
                == .atLimit(percent: 80))
    }
}

struct ChargeLimitTests {
    @Test func findsTheLowestLimitInForce() {
        let output = """
            Battery level limits:
            (
                    {
                    Terminated = 0;
                    chargeSocLimitReason = manualChargeLimit;
                    chargeSocLimitSoc = 80;
                },
                    {
                    Terminated = 1;
                    chargeSocLimitSoc = 60;
                }
            )
            """
        #expect(ChargeLimit.parse(output) == 80)
    }

    @Test(arguments: ["", "Battery level limits:\n(\n)", "Usage: pmset <options>", "(broken"])
    func anythingElseIsNoLimit(output: String) {
        #expect(ChargeLimit.parse(output) == nil)
    }
}

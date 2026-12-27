import Foundation
import IOKit
import IOKit.ps

/// One snapshot of the Mac's power flow. All powers are in watts.
struct PowerReading {
    var isPluggedIn = false
    /// Power arriving from the charger right now.
    var chargerWatts: Double?
    /// Power leaving the battery. Negative while the battery is charging.
    var batteryWatts: Double?
    var batteryPercent: Int?
    var batteryTime: BatteryTime?
    var adapter: Adapter?
    /// Used instead of the sensors just after plugging in or unplugging.
    var heldSystemWatts: Double?

    /// Power the whole Mac is using: whatever comes from the charger and the
    /// battery combined, including conversion losses. The SMC also has its own
    /// sensor for this (PSTR), but it shows the same thing about half a second
    /// later, so the numbers would not add up.
    var systemWatts: Double? {
        if let heldSystemWatts { return heldSystemWatts }
        guard let batteryWatts else { return nil }
        guard isPluggedIn else { return max(batteryWatts, 0) }
        return chargerWatts.map { max($0 + batteryWatts, 0) }
    }

    /// Whether the battery level is going down, even if a charger is connected
    /// but can't keep up. Allows for tiny flows while plugged in and full.
    var isBatteryDraining: Bool {
        !isPluggedIn || (batteryWatts ?? 0) > 1
    }

    /// Whether power is going into the battery.
    var isBatteryCharging: Bool { (batteryWatts ?? 0) <= -0.1 }

    /// Based on macOS's own estimate. Minutes are nil while it is still working
    /// one out, which takes a little while after plugging in or unplugging.
    enum BatteryTime: Equatable {
        case untilEmpty(minutes: Int?)
        case untilFull(minutes: Int?)
        case full
        /// The same, when a charge limit in macOS's battery settings stops
        /// charging early.
        case untilLimit(percent: Int, minutes: Int?)
        case atLimit(percent: Int)
    }

    /// What the charger negotiated with the Mac: its limit, not its live output.
    struct Adapter {
        var ratedWatts: Int
        var volts: Double?
        var amps: Double?
    }
}

extension PowerReading.BatteryTime {
    /// - Parameters:
    ///   - details: macOS's description of the battery. Just after plugging in or
    ///     unplugging it can disagree with `isPluggedIn`. Its estimates are then for
    ///     the wrong direction, so they count as still being worked out.
    ///   - isCharging: Whether the sensors show the battery charging. With a weak
    ///     charger, macOS can say it isn't while a little power flows in.
    ///   - limit: Only looked up while plugged in.
    init?(details: [String: Any], isPluggedIn: Bool, isCharging: Bool, limit: @autoclosure () -> Int?) {
        let isUpToDate = (details[kIOPSPowerSourceStateKey] as? String != kIOPSBatteryPowerValue) == isPluggedIn

        // macOS reports -1 while it is still calculating.
        func minutes(_ key: String) -> Int? {
            guard isUpToDate, let minutes = details[key] as? Int, minutes >= 0 else { return nil }
            return minutes
        }

        guard isPluggedIn else {
            self = .untilEmpty(minutes: minutes(kIOPSTimeToEmptyKey))
            return
        }
        self.init(percent: details[kIOPSCurrentCapacityKey] as? Int,
                  limit: limit(),
                  isCharged: details[kIOPSIsChargedKey] as? Bool ?? false,
                  isCharging: isCharging || details[kIOPSIsChargingKey] as? Bool == true,
                  minutesToFull: minutes(kIOPSTimeToFullChargeKey))
    }

    /// While plugged in. Nil if the battery is neither charging nor charged.
    init?(percent: Int?, limit: Int?, isCharged: Bool, isCharging: Bool, minutesToFull: Int?) {
        if let percent, let limit {
            if percent == limit || (isCharged && percent < 100) {
                self = .atLimit(percent: limit)
                return
            }
            if isCharging && percent < limit {
                // macOS's estimate is always for reaching 100%, so take the share
                // of it that is needed to reach the limit.
                self = .untilLimit(percent: limit, minutes: minutesToFull.map {
                    Int((Double($0 * (limit - percent)) / Double(100 - percent)).rounded(.up))
                })
                return
            }
            // Above the limit, macOS is either charging to full just this once or
            // has yet to drain down to it.
        }
        if isCharged {
            self = .full
        } else if isCharging {
            self = .untilFull(minutes: minutesToFull)
        } else {
            return nil
        }
    }
}

/// Reads live watts from the SMC (updates every second) and slower-moving
/// details, such as the charger's rating, from the battery driver.
final class PowerReader {
    private let smc = SMC()
    private let chargeLimit = ChargeLimit()

    func read() -> PowerReading {
        var reading = PowerReading()
        let battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        defer { if battery != 0 { IOObjectRelease(battery) } }

        func property<T>(_ key: String) -> T? {
            guard battery != 0 else { return nil }
            return IORegistryEntryCreateCFProperty(battery, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? T
        }

        // Both change when plugging in, but the raw one notices unplugging about a
        // second sooner, before the sensors start to change.
        reading.isPluggedIn = property("ExternalConnected") ?? false && property("AppleRawExternalConnected") ?? true
        reading.batteryPercent = property("CurrentCapacity")
        reading.batteryWatts = readBatteryWatts()
        reading.batteryTime = readBatteryTime(isPluggedIn: reading.isPluggedIn, isCharging: reading.isBatteryCharging)

        if reading.isPluggedIn {
            reading.chargerWatts = smc?.read("PDTR")
            reading.adapter = readAdapter()
        }
        return reading
    }

    /// Positive while the battery is draining, negative while it is charging.
    private func readBatteryWatts() -> Double? {
        // SBAV and SBAC hold the same measurement, but about a second later. That is
        // long enough to be out of step with the charger sensor when the load changes.
        guard let millivolts = smc?.read("B0AV"), let milliamps = smc?.read("B0AC") else { return nil }
        // The current is positive while charging.
        return -millivolts * milliamps / 1_000_000
    }

    private func readBatteryTime(isPluggedIn: Bool, isCharging: Bool) -> PowerReading.BatteryTime? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }

            return .init(details: details, isPluggedIn: isPluggedIn, isCharging: isCharging, limit: chargeLimit.read())
        }
        return nil
    }

    private func readAdapter() -> PowerReading.Adapter? {
        guard let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any],
              let watts = details[kIOPSPowerAdapterWattsKey] as? Int, watts > 0
        else { return nil }

        let millivolts = details["AdapterVoltage"] as? Double
        let milliamps = details[kIOPSPowerAdapterCurrentKey] as? Double
        return .init(ratedWatts: watts, volts: millivolts.map { $0 / 1000 }, amps: milliamps.map { $0 / 1000 })
    }
}

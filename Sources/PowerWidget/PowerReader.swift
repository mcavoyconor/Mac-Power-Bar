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

    /// Power the whole Mac is using: whatever comes from the charger and the
    /// battery combined, including conversion losses. The SMC also has its own
    /// sensor for this (PSTR), but it lags the battery sensor by about a second
    /// and reads about 1 W lower, so the numbers would not add up.
    var systemWatts: Double? {
        guard let batteryWatts else { return nil }
        guard isPluggedIn else { return max(batteryWatts, 0) }
        return chargerWatts.map { max($0 + batteryWatts, 0) }
    }

    /// Whether the battery level is going down, even if a charger is connected
    /// but can't keep up. Allows for tiny flows while plugged in and full.
    var isBatteryDraining: Bool {
        !isPluggedIn || (batteryWatts ?? 0) > 1
    }

    /// macOS's own estimate. Minutes are nil while it is still working one out,
    /// which takes a little while after plugging in or unplugging.
    enum BatteryTime {
        case untilEmpty(minutes: Int?)
        case untilFull(minutes: Int?)
        case full
    }

    /// What the charger negotiated with the Mac: its limit, not its live output.
    struct Adapter {
        var ratedWatts: Int
        var volts: Double?
        var amps: Double?
    }
}

/// Reads live watts from the SMC (updates every second) and slower-moving
/// details, such as the charger's rating, from the battery driver.
final class PowerReader {
    private let smc = SMC()

    func read() -> PowerReading {
        var reading = PowerReading()
        let battery = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        defer { if battery != 0 { IOObjectRelease(battery) } }

        func property<T>(_ key: String) -> T? {
            guard battery != 0 else { return nil }
            return IORegistryEntryCreateCFProperty(battery, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? T
        }

        reading.isPluggedIn = property("ExternalConnected") ?? false
        reading.batteryPercent = property("CurrentCapacity")
        reading.batteryWatts = readBatteryWatts(isPluggedIn: reading.isPluggedIn)
        reading.batteryTime = readBatteryTime()

        if reading.isPluggedIn {
            reading.chargerWatts = smc?.readFloat("PDTR")
            reading.adapter = readAdapter()
        }
        return reading
    }

    /// Positive while the battery is draining, negative while it is charging.
    private func readBatteryWatts(isPluggedIn: Bool) -> Double? {
        // PPBR only covers the battery's output, so it is wrong while charging.
        guard isPluggedIn else { return smc?.readFloat("PPBR") }
        guard let volts = smc?.readFloat("SBAV"), let amps = smc?.readFloat("SBAC") else { return nil }
        return volts * amps
    }

    private func readBatteryTime() -> PowerReading.BatteryTime? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }

            // macOS reports -1 while it is still calculating.
            func minutes(_ key: String) -> Int? {
                (details[key] as? Int).flatMap { $0 >= 0 ? $0 : nil }
            }

            if details[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue {
                return .untilEmpty(minutes: minutes(kIOPSTimeToEmptyKey))
            }
            if details[kIOPSIsChargedKey] as? Bool == true { return .full }
            if details[kIOPSIsChargingKey] as? Bool == true {
                return .untilFull(minutes: minutes(kIOPSTimeToFullChargeKey))
            }
            return nil // Plugged in but not charging, such as at a charge limit.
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

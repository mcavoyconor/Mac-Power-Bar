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
        reading.batteryWatts = smc?.readFloat("PPBR")

        if reading.isPluggedIn {
            reading.chargerWatts = smc?.readFloat("PDTR")
            reading.adapter = readAdapter()
        }
        return reading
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

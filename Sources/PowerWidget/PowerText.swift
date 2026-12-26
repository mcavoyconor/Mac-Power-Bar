import Foundation

/// Wording shared by the widget and the menu bar panel.
extension PowerReading {
    static func format(_ watts: Double?) -> String {
        watts.map { String(format: "%.1f W", $0) } ?? "–"
    }

    /// Charger watts, showing zero rather than "–" when nothing is plugged in.
    var chargerText: String {
        isPluggedIn ? Self.format(chargerWatts) : Self.format(0)
    }

    var isBatteryDischarging: Bool { (batteryWatts ?? 0) >= 0.1 }

    var batteryLabel: String {
        let percent = batteryPercent.map { " (\($0)%)" } ?? ""
        guard let batteryWatts, abs(batteryWatts) >= 0.1 else { return "Battery idle" + percent }
        return (isBatteryDischarging ? "From battery" : "Into battery") + percent
    }

    var batteryText: String { Self.format(batteryWatts.map(abs)) }

    var batteryTitle: String { batteryPercent.map { "Battery \($0)%" } ?? "Battery" }

    /// Such as "Charging · 1 h 18 min to full", or just the time left on battery.
    var batteryStatus: String {
        guard isPluggedIn else { return batteryTime?.summary ?? "On battery" }
        if case .full = batteryTime { return "Fully charged" }
        // macOS's estimate doesn't allow for a charger that can't keep up.
        if isBatteryDraining { return "Draining" }
        var isCharging = (batteryWatts ?? 0) <= -0.1
        if case .untilFull = batteryTime { isCharging = true }
        let state = isCharging ? "Charging" : "Not charging"
        return [state, batteryTime?.summary].compactMap { $0 }.joined(separator: " · ")
    }

    /// When plugged in, signed to show direction: "+" into the battery, "−" out
    /// of it, and empty when nothing is flowing.
    var batteryFlowText: String {
        guard isPluggedIn else { return batteryText }
        guard let batteryWatts else { return Self.format(nil) }
        guard abs(batteryWatts) >= 0.1 else { return "" }
        return (isBatteryDischarging ? "−" : "+") + batteryText
    }
}

extension PowerReading.BatteryTime {
    var summary: String {
        switch self {
        case .untilEmpty(let minutes?): Self.format(minutes) + " left"
        case .untilFull(let minutes?): Self.format(minutes) + " to full"
        case .untilEmpty(nil): "Calculating time left…"
        case .untilFull(nil): "Calculating time to full…"
        case .full: "Fully charged"
        }
    }

    private static func format(_ minutes: Int) -> String {
        switch (minutes / 60, minutes % 60) {
        case (0, let minutes): "\(minutes) min"
        case (let hours, 0): "\(hours) h"
        case (let hours, let minutes): "\(hours) h \(minutes) min"
        }
    }
}

extension PowerReading.Adapter {
    var summary: String {
        var text = "of \(ratedWatts) W max"
        if let volts, let amps {
            text += String(format: " · %.0f V × %.2f A", volts, amps)
        }
        return text
    }
}

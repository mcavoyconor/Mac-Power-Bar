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

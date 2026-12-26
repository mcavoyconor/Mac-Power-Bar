import SwiftUI

struct WidgetView: View {
    @State private var reading = PowerReading()
    @State private var reader = PowerReader()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let adapter = reading.adapter, let watts = reading.chargerWatts {
                ProgressView(value: min(max(watts, 0), Double(adapter.ratedWatts)), total: Double(adapter.ratedWatts))
                    .tint(.green)
            }
            Divider()
            row("Mac is using", format(reading.systemWatts))
            row(batteryLabel, format(reading.batteryWatts.map(abs)))
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .frame(width: 230)
        .background(.regularMaterial)
        .background(ShowOnAllSpaces())
        .task {
            while !Task.isCancelled {
                reading = reader.read()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(reading.isPluggedIn ? "From charger" : "Not plugged in",
                  systemImage: reading.isPluggedIn ? "bolt.fill" : "powerplug")
                .font(.caption)
                .foregroundStyle(reading.isPluggedIn ? .green : .secondary)
            Text(reading.isPluggedIn ? format(reading.chargerWatts) : "0.0 W")
                .font(.system(size: 38, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(reading.isPluggedIn ? .primary : .secondary)
            if let adapter = reading.adapter {
                Text(describe(adapter))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var batteryLabel: String {
        let percent = reading.batteryPercent.map { " (\($0)%)" } ?? ""
        guard let watts = reading.batteryWatts, abs(watts) >= 0.1 else { return "Battery idle" + percent }
        return (watts < 0 ? "Into battery" : "From battery") + percent
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.callout)
    }

    private func format(_ watts: Double?) -> String {
        watts.map { String(format: "%.1f W", $0) } ?? "–"
    }

    private func describe(_ adapter: PowerReading.Adapter) -> String {
        var text = "of \(adapter.ratedWatts) W max"
        if let volts = adapter.volts, let amps = adapter.amps {
            text += String(format: " · %.0f V × %.2f A", volts, amps)
        }
        return text
    }
}

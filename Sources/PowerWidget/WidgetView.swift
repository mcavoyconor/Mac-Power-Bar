import SwiftUI

struct WidgetView: View {
    @ObservedObject var monitor: PowerMonitor

    private var reading: PowerReading { monitor.reading }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let adapter = reading.adapter, let watts = reading.chargerWatts {
                ProgressView(value: min(max(watts, 0), Double(adapter.ratedWatts)), total: Double(adapter.ratedWatts))
                    .tint(.green)
            }
            Divider()
            row("Mac is using", PowerReading.format(reading.systemWatts))
            row(reading.batteryLabel, reading.batteryText)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
        .frame(width: 230)
        .background(.regularMaterial)
        .background(SpaceBehavior.everywhere)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(reading.isPluggedIn ? "From charger" : "Not plugged in",
                  systemImage: reading.isPluggedIn ? "bolt.fill" : "powerplug")
                .font(.caption)
                .foregroundStyle(reading.isPluggedIn ? .green : .secondary)
            Text(reading.chargerText)
                .font(.system(size: 38, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(reading.isPluggedIn ? .primary : .secondary)
            if let adapter = reading.adapter {
                Text(adapter.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.callout)
    }
}

import SwiftUI

/// The live figure in the menu bar: charger watts with a bolt when plugged in,
/// otherwise what the Mac is using from its battery.
struct MenuBarLabel: View {
    @ObservedObject var monitor: PowerMonitor

    var body: some View {
        let reading = monitor.reading
        let watts = reading.isPluggedIn ? reading.chargerWatts : reading.systemWatts
        if reading.isPluggedIn { Image(systemName: "bolt.fill") }
        // Whole watts, so the item's width stays fairly steady.
        Text(watts.map { String(format: "%.0f W", $0) } ?? "– W")
    }
}

/// The panel that drops down when the figure is clicked, laid out like the
/// system's Wi-Fi panel. A blue icon marks where power is coming from.
struct MenuBarPanel: View {
    @ObservedObject var monitor: PowerMonitor
    let isWidgetVisible: Bool
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let reading = monitor.reading
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Floating Widget").fontWeight(.semibold)
                Spacer()
                Toggle("Floating Widget", isOn: widgetBinding)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            Divider()
            sectionTitle("Charger")
            PowerRow(icon: reading.isPluggedIn ? "bolt.fill" : "powerplug.fill",
                     isSource: reading.isPluggedIn,
                     title: reading.isPluggedIn ? "From charger" : "Not plugged in",
                     detail: reading.adapter?.summary,
                     value: reading.chargerText)
            Divider()
            sectionTitle("Battery")
            PowerRow(icon: "battery.100percent",
                     isSource: reading.isBatteryDischarging,
                     title: reading.batteryLabel,
                     detail: reading.batteryTime?.summary,
                     value: reading.batteryText)
            Divider()
            sectionTitle("Mac")
            PowerRow(icon: "laptopcomputer",
                     isSource: false,
                     title: "Mac is using",
                     value: PowerReading.format(reading.systemWatts))
            HistoryGraphs(history: monitor.history)
            Divider()
            VStack(spacing: 0) {
                PanelButton(title: "Settings…") {
                    // Bring the app forward, or the window can open behind others.
                    NSApplication.shared.activate()
                    openSettings()
                }
                PanelButton(title: "Quit Power Widget") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(width: 308)
        // With a long update time the last reading could be stale.
        .onAppear { monitor.refresh() }
    }

    private var widgetBinding: Binding<Bool> {
        Binding {
            isWidgetVisible
        } set: { show in
            if show {
                openWindow(id: PowerWidgetApp.widgetID)
            } else {
                dismissWindow(id: PowerWidgetApp.widgetID)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

private struct PowerRow: View {
    let icon: String
    let isSource: Bool
    let title: String
    var detail: String?
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(isSource ? .white : .secondary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(isSource ? AnyShapeStyle(.blue) : AnyShapeStyle(.quaternary)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(value).monospacedDigit()
        }
    }
}

/// A full-width text button that highlights under the pointer, like a menu item.
private struct PanelButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background {
            RoundedRectangle(cornerRadius: 6)
                .fill(.quaternary)
                .padding(.horizontal, -8)
                .opacity(isHovering ? 1 : 0)
        }
        .onHover { isHovering = $0 }
    }
}

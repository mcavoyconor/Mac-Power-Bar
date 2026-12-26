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
    /// Not observed: that would redraw the graphs even while the panel is closed.
    let monitor: PowerMonitor
    let isWidgetVisible: Bool
    @AppStorage(GraphVisibility.powerKey) private var showsPowerGraph = true
    @AppStorage(GraphVisibility.batteryKey) private var showsBatteryGraph = true
    @State private var isOpen = false
    @State private var reading = PowerReading()
    @State private var history = PowerHistory()
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Floating Widget").fontWeight(.semibold)
                Spacer()
                Toggle("Floating Widget", isOn: widgetBinding)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            Divider()
            // On battery, the Mac uses exactly what the battery supplies, so the
            // battery row covers both.
            if reading.isPluggedIn {
                PowerRow(icon: "laptopcomputer",
                         isSource: false,
                         title: "Mac",
                         detail: "Using now",
                         value: PowerReading.format(reading.systemWatts))
                PowerRow(icon: "bolt.fill",
                         isSource: true,
                         title: "Charger",
                         detail: reading.adapter.map { "of \($0.ratedWatts) W max" },
                         value: reading.chargerText)
                    .help(reading.adapter?.summary ?? "")
            }
            PowerRow(icon: "battery.100percent",
                     isSource: reading.isBatteryDischarging,
                     title: reading.batteryTitle,
                     detail: reading.batteryStatus,
                     value: reading.batteryFlowText)
            Divider()
            if showsPowerGraph || showsBatteryGraph {
                HistoryGraphs(history: history)
                Divider()
            }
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
        .onAppear { show(monitor.reading) }
        .onReceive(monitor.$reading) { if isOpen { show($0) } }
        .background(WindowVisibility { isVisible in
            isOpen = isVisible
            // With a long update time the last reading could be stale.
            if isVisible { monitor.refresh() }
        })
    }

    private func show(_ newReading: PowerReading) {
        reading = newReading
        history = monitor.history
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

import SwiftUI

struct SettingsView: View {
    @ObservedObject var monitor: PowerMonitor
    @AppStorage(AppSettings.graphRange) private var graphRange
    @AppStorage(AppSettings.showsPowerGraph) private var showsPowerGraph
    @AppStorage(AppSettings.showsBatteryGraph) private var showsBatteryGraph
    @AppStorage(AppSettings.showsDevices) private var showsDevices

    var body: some View {
        Form {
            Picker("Update every", selection: $monitor.interval) {
                ForEach(PowerMonitor.intervalChoices, id: \.self) { seconds in
                    Text(seconds == 1 ? "1 second" : "\(Int(seconds)) seconds").tag(seconds)
                }
            }
            Toggle("Mac use graph", isOn: $showsPowerGraph)
            Toggle("Battery graph", isOn: $showsBatteryGraph)
            Picker("Graphs show last", selection: $graphRange) {
                ForEach(GraphRange.allCases, id: \.self) { range in
                    Text(range.name).tag(range)
                }
            }
            .disabled(!showsPowerGraph && !showsBatteryGraph)
            Toggle("Devices", isOn: $showsDevices)
        }
        .pickerStyle(.menu)
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 300)
        .fixedSize()
        .navigationTitle("Settings")
        // Blends the title bar into the window.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .background(SpaceBehavior())
        .background(CenteredWindow())
    }
}

/// Opens the window in the middle of the screen. Left to itself, macOS puts it
/// back where it was last, which can be underneath the menu bar panel.
private struct CenteredWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { CenteringView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class CenteringView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Wait until macOS has restored the old position, then replace it.
            DispatchQueue.main.async { [weak self] in self?.window?.center() }
        }
    }
}

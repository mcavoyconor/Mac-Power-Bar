import SwiftUI

struct SettingsView: View {
    @ObservedObject var monitor: PowerMonitor

    var body: some View {
        Form {
            Picker("Update every", selection: $monitor.interval) {
                ForEach(PowerMonitor.intervalChoices, id: \.self) { seconds in
                    Text(seconds == 1 ? "1 second" : "\(Int(seconds)) seconds").tag(seconds)
                }
            }
            .pickerStyle(.menu)
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 300)
        .fixedSize()
        .navigationTitle("Settings")
        // Blends the title bar into the window.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .background(SpaceBehavior.currentSpace)
    }
}

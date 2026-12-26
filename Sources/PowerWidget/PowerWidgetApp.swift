import SwiftUI

@main
struct PowerWidgetApp: App {
    static let widgetID = "widget"

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var monitor = PowerMonitor()
    @State private var isWidgetVisible = false

    var body: some Scene {
        Window("Power Widget", id: Self.widgetID) {
            WidgetView(monitor: monitor)
                .onAppear { isWidgetVisible = true }
                .onDisappear { isWidgetVisible = false }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .windowLevel(.floating)
        .windowBackgroundDragBehavior(.enabled)
        .defaultPosition(.topTrailing)
        .defaultLaunchBehavior(.presented)

        MenuBarExtra {
            MenuBarPanel(monitor: monitor, isWidgetVisible: isWidgetVisible)
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(monitor: monitor)
        }
        .windowLevel(.floating) // Otherwise the floating widget can cover it.
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Closing the widget only hides it; the menu bar figure stays.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

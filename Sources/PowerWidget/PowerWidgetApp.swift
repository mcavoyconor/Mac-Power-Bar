import SwiftUI

@main
struct PowerWidgetApp: App {
    var body: some Scene {
        // A single `Window` scene makes the app quit when the window is closed.
        Window("Power Widget", id: "widget") {
            WidgetView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .windowLevel(.floating)
        .windowBackgroundDragBehavior(.enabled)
        .defaultPosition(.topTrailing)
    }
}

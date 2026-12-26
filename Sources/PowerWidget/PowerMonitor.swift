import Foundation

/// Takes a reading every second and shares it with the widget and the menu bar.
@MainActor
final class PowerMonitor: ObservableObject {
    @Published private(set) var reading = PowerReading()

    private let reader = PowerReader()
    private let activity: any NSObjectProtocol
    private var timer: Timer?

    init() {
        // Without this, macOS slows the timer down (App Nap) once the widget is
        // hidden, and the menu bar would go stale. The Mac can still sleep.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Showing live power readings")

        reading = reader.read()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.reading = self.reader.read()
            }
        }
        // `.common` keeps readings coming while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

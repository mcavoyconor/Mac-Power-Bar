import Foundation

/// Takes readings at the chosen interval and shares them with the menu bar item
/// and its panel.
@MainActor
final class PowerMonitor: ObservableObject {
    static let intervalChoices: [Double] = [1, 2, 5, 10, 30]

    @Published private(set) var reading = PowerReading()
    /// Not published itself: it only ever changes along with `reading`.
    private(set) var history: PowerHistory

    /// Seconds between readings. Remembered between launches.
    @Published var interval: Double {
        didSet {
            UserDefaults.standard.set(interval, forKey: AppSettings.updateInterval.key)
            startTimer()
        }
    }

    private let reader = PowerReader()
    private let deviceReader = DeviceReader()
    private let historyFile = HistoryFile()
    private let activity: any NSObjectProtocol
    private var timer: Timer?

    init() {
        // Without this, macOS slows the timer down (App Nap), because the app has
        // no open windows, and the menu bar would go stale. The Mac can still sleep.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Showing live power readings")

        history = PowerHistory(minutes: historyFile.load())

        let saved = UserDefaults.standard.double(forKey: AppSettings.updateInterval.key)
        interval = Self.intervalChoices.contains(saved) ? saved : AppSettings.updateInterval.defaultValue
        startTimer()
    }

    func refresh() {
        let newReading = reader.read()
        if let watts = newReading.systemWatts {
            let sample = PowerSample(date: Date(), watts: watts,
                                     batteryPercent: newReading.batteryPercent.map(Double.init),
                                     isDraining: newReading.isBatteryDraining)
            if let minute = history.add(sample) {
                historyFile.add(minute, history: history.minutes)
            }
        }
        reading = newReading
    }

    /// Accessories in range. Read only when asked, because nothing needs them while
    /// the panel is closed.
    func readDevices() -> [DeviceBattery] {
        deviceReader.read()
    }

    private func startTimer() {
        timer?.invalidate()
        refresh()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // A little leeway lets macOS group wake-ups, which saves power.
        timer.tolerance = interval / 10
        // `.common` keeps readings coming while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

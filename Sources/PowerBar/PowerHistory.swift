import Foundation

/// What the Mac was using, and its battery level, at one moment or averaged over
/// a short time.
struct PowerSample {
    let date: Date
    let watts: Double
    /// The highest reading, when this is an average.
    let peakWatts: Double
    let batteryPercent: Double?
    let isDraining: Bool
}

extension PowerSample {
    init(date: Date, watts: Double, batteryPercent: Double?, isDraining: Bool) {
        self.init(date: date, watts: watts, peakWatts: watts, batteryPercent: batteryPercent, isDraining: isDraining)
    }

    /// Averages samples that are close together. Nil if there are none.
    init?(averaging samples: [PowerSample]) {
        guard let first = samples.first, let last = samples.last else { return nil }
        let count = Double(samples.count)
        self.init(date: first.date.addingTimeInterval(samples.map { $0.date.timeIntervalSince(first.date) }.reduce(0, +) / count),
                  watts: samples.map(\.watts).reduce(0, +) / count,
                  peakWatts: samples.map(\.peakWatts).max() ?? 0,
                  batteryPercent: last.batteryPercent,
                  isDraining: last.isDraining)
    }

    /// Which stretch of `seconds` this falls in, counting from a fixed date.
    fileprivate func bucket(of seconds: TimeInterval) -> Int {
        Int((date.timeIntervalSince1970 / seconds).rounded(.down))
    }
}

/// Every reading from the last hour, and one average a minute for a day. All
/// oldest first.
struct PowerHistory {
    static let detailedRange: TimeInterval = 60 * 60
    static let longestRange: TimeInterval = 24 * 60 * 60
    /// A longer gap than this means the Mac was asleep or the app was closed, so
    /// the graph should show a break. Averages are a minute apart, and quitting
    /// loses the minute in progress, so allow for both.
    static let longestGap: TimeInterval = 120

    private(set) var minutes: [PowerSample]
    private var recent: [PowerSample] = []
    /// Readings from the minute still in progress.
    private var currentMinute: [PowerSample] = []

    /// - Parameter minutes: Averages saved earlier.
    init(minutes: [PowerSample] = []) {
        self.minutes = minutes
    }

    var latest: PowerSample? { recent.last ?? minutes.last }

    /// Returns the average for the previous minute when `sample` starts a new one.
    mutating func add(_ sample: PowerSample) -> PowerSample? {
        // If the clock has been put back, drop what now seems to be in the future,
        // so samples stay in order.
        if let latest, latest.date > sample.date {
            recent.removeAll { $0.date > sample.date }
            currentMinute.removeAll { $0.date > sample.date }
            minutes.removeAll { $0.date > sample.date }
        }

        recent.append(sample)
        Self.trim(&recent, to: Self.detailedRange, before: sample.date)

        var finished: PowerSample?
        if let last = currentMinute.last, last.bucket(of: 60) != sample.bucket(of: 60) {
            finished = PowerSample(averaging: currentMinute)
            currentMinute = []
        }
        currentMinute.append(sample)

        if let finished {
            minutes.append(finished)
            Self.trim(&minutes, to: Self.longestRange, before: sample.date)
        }
        return finished
    }

    /// Samples from the last `range` seconds, split at each gap.
    func segments(range: TimeInterval, endingAt end: Date) -> [[PowerSample]] {
        let start = end.addingTimeInterval(-range)
        var segments: [[PowerSample]] = []
        for sample in samples(for: range) where sample.date >= start && sample.date <= end {
            if let previous = segments.last?.last,
               sample.date.timeIntervalSince(previous.date) <= Self.longestGap {
                segments[segments.count - 1].append(sample)
            } else {
                segments.append([sample])
            }
        }
        return segments
    }

    /// Every reading for the short ranges, with averages from before the app was
    /// opened. Only averages for longer ranges.
    private func samples(for range: TimeInterval) -> [PowerSample] {
        guard range <= Self.detailedRange else { return minutes + [PowerSample(averaging: currentMinute)].compactMap { $0 } }
        guard let first = recent.first else { return minutes }
        return minutes.filter { $0.date < first.date } + recent
    }

    private static func trim(_ samples: inout [PowerSample], to range: TimeInterval, before end: Date) {
        let cutoff = end.addingTimeInterval(-range)
        if let firstKept = samples.firstIndex(where: { $0.date >= cutoff }), firstKept > 0 {
            samples.removeFirst(firstKept)
        }
    }
}

extension [PowerSample] {
    /// Averages every `seconds`, so there is no more detail than can be drawn.
    func averaged(every seconds: TimeInterval) -> [PowerSample] {
        var groups: [[PowerSample]] = []
        for sample in self {
            if let last = groups.last?.last, last.bucket(of: seconds) == sample.bucket(of: seconds) {
                groups[groups.count - 1].append(sample)
            } else {
                groups.append([sample])
            }
        }
        return groups.compactMap(PowerSample.init(averaging:))
    }
}

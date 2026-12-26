import Foundation

/// What the Mac was using, and its battery level, at one moment.
struct PowerSample {
    let date: Date
    let watts: Double
    let batteryPercent: Double?
    let isDraining: Bool
}

/// The last hour of samples, oldest first. Kept in memory only.
struct PowerHistory {
    static let longestRange: TimeInterval = 60 * 60
    /// A longer gap than this means the Mac was asleep, so the graph should
    /// show a break. It must exceed the slowest update time (30 seconds).
    static let sleepGap: TimeInterval = 90

    private(set) var samples: [PowerSample] = []

    mutating func add(_ sample: PowerSample) {
        samples.append(sample)
        let cutoff = sample.date.addingTimeInterval(-Self.longestRange)
        if let firstKept = samples.firstIndex(where: { $0.date >= cutoff }), firstKept > 0 {
            samples.removeFirst(firstKept)
        }
    }

    /// Samples from the last `range` seconds, split wherever the Mac slept.
    func segments(range: TimeInterval, endingAt end: Date) -> [[PowerSample]] {
        let start = end.addingTimeInterval(-range)
        var segments: [[PowerSample]] = []
        for sample in samples where sample.date >= start && sample.date <= end {
            if let previous = segments.last?.last,
               sample.date.timeIntervalSince(previous.date) <= Self.sleepGap {
                segments[segments.count - 1].append(sample)
            } else {
                segments.append([sample])
            }
        }
        return segments
    }
}

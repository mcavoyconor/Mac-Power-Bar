import Foundation
import Testing
@testable import PowerWidget

/// A fixed, whole minute, so results don't depend on when the tests run.
private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func sample(at seconds: TimeInterval, watts: Double = 10) -> PowerSample {
    PowerSample(date: start.addingTimeInterval(seconds), watts: watts, batteryPercent: 50, isDraining: true)
}

struct PowerHistoryTests {
    @Test func averagesEachMinuteWhenTheNextOneStarts() throws {
        var history = PowerHistory()
        // `#expect` can't call a mutating function itself.
        let finished = [sample(at: 0, watts: 10), sample(at: 30, watts: 30), sample(at: 60)].map { history.add($0) }
        #expect(finished[0] == nil)
        #expect(finished[1] == nil)
        let minute = try #require(finished[2])
        #expect(minute.watts == 20)
        #expect(minute.peakWatts == 30)
        #expect(minute.date == start.addingTimeInterval(15))
        #expect(history.minutes.count == 1)
    }

    @Test func splitsAtGaps() {
        var history = PowerHistory()
        for seconds in [0, 1, 2, 300, 301] { _ = history.add(sample(at: TimeInterval(seconds))) }
        let segments = history.segments(range: 600, endingAt: start.addingTimeInterval(301))
        #expect(segments.map(\.count) == [3, 2])
    }

    @Test(arguments: [600.0, 3600, 86400])
    func staysInOrderWhenTheClockIsPutBack(range: TimeInterval) throws {
        var history = PowerHistory()
        for seconds in 0..<600 { _ = history.add(sample(at: TimeInterval(seconds))) }
        // Back by five minutes, then carries on past where it had got to.
        for seconds in 300..<900 { _ = history.add(sample(at: TimeInterval(seconds))) }

        let end = try #require(history.latest).date
        #expect(end == start.addingTimeInterval(899))
        let dates = history.segments(range: range, endingAt: end).joined().map(\.date)
        #expect(!dates.isEmpty)
        #expect(zip(dates, dates.dropFirst()).allSatisfy { $0 <= $1 })
    }
}

struct GraphRangeTests {
    @Test func averagesAnHourWithoutLosingItsPeak() throws {
        let step = try #require(GraphRange.oneHour.averagingStep)
        let samples = (0..<3600).map { sample(at: TimeInterval($0), watts: $0 == 1800 ? 90 : 10) }
        let drawn = samples.averaged(every: step)
        #expect(drawn.count == 240)
        #expect(drawn.map(\.peakWatts).max() == 90)
    }

    @Test func drawsEveryReadingOverTenMinutes() {
        #expect(GraphRange.tenMinutes.averagingStep == nil)
    }
}

/// Each test gets its own temporary folder.
final class HistoryFileTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "PowerWidgetTests-\(UUID().uuidString)")
    private var url: URL { folder.appending(path: "history.csv") }
    private let now = start.addingTimeInterval(600)

    deinit { try? FileManager.default.removeItem(at: folder) }

    /// Saves ten samples, a minute apart.
    private func save() {
        let file = HistoryFile(url: url)
        var history: [PowerSample] = []
        for minute in 0..<10 {
            let sample = sample(at: TimeInterval(minute * 60))
            history.append(sample)
            file.add(sample, history: history)
        }
    }

    @Test func loadsWhatWasSaved() throws {
        save()
        let samples = HistoryFile(url: url).load(now: now)
        #expect(samples.count == 10)
        let first = try #require(samples.first)
        #expect(first.date == start)
        #expect(first.watts == 10)
        #expect(first.batteryPercent == 50)
        #expect(first.isDraining)
    }

    @Test func dropsSamplesOlderThanADay() {
        save()
        let later = start.addingTimeInterval(PowerHistory.longestRange + 5 * 60)
        #expect(HistoryFile(url: url).load(now: later).count == 5)
    }

    @Test func damagedByteOnlyLosesItsLine() throws {
        save()
        var data = try Data(contentsOf: url)
        data[data.count - 10] = 0xFF // In the last line.
        try data.write(to: url)

        #expect(HistoryFile(url: url).load(now: now).count == 9)
        // It was tidied too, so the file is readable again.
        #expect(try String(contentsOf: url, encoding: .utf8).split(separator: "\n").count == 10)
    }
}

struct TimeMarkTests {
    @Test(arguments: [
        // An ordinary day, then the last and first half hours around each change.
        ("2026-12-01T23:30:00-05:00", 4),
        ("2026-11-01T23:30:00-05:00", 3),
        ("2026-03-09T00:30:00-04:00", 5),
    ])
    func marksEverySixHours(end: String, count: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let end = try Date(end, strategy: .iso8601)
        let marks = calendar.sixHourMarks(from: end.addingTimeInterval(-24 * 60 * 60), to: end)
        #expect(marks.count == count)
        #expect(zip(marks, marks.dropFirst()).allSatisfy { $0 < $1 })
        #expect(marks.allSatisfy { calendar.component(.hour, from: $0) % 6 == 0 })
    }
}

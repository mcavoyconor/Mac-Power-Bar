import Foundation

/// Keeps the minute averages on disk, so the graphs survive a restart. It is a
/// plain CSV file with one line a minute, under 100 KB.
final class HistoryFile {
    static let standardURL = URL.applicationSupportDirectory.appending(path: "Power Widget/history.csv")
    private static let header = "time,average_watts,peak_watts,battery_percent,draining"

    private let url: URL
    /// Lines in the file, including ones that are now too old.
    private var lineCount = 0

    init(url: URL = HistoryFile.standardURL) {
        self.url = url
    }

    /// Reads the last day, and tidies the file if anything in it is old or damaged.
    func load(now: Date = Date()) -> [PowerSample] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        // Unlike `String(contentsOf:)`, this copes with damaged bytes, so they only
        // cost the lines they are in.
        let text = String(decoding: data, as: UTF8.self)
        let lines = text.split(separator: "\n").dropFirst()
        let oldest = now.addingTimeInterval(-PowerHistory.longestRange)
        var samples = lines.compactMap(Self.sample).filter { $0.date >= oldest && $0.date <= now }
        samples.sort { $0.date < $1.date }
        lineCount = lines.count
        if samples.count != lines.count || !text.hasSuffix("\n") {
            rewrite(samples)
        }
        return samples
    }

    /// Adds one line. About once a day it rewrites the file instead, to drop
    /// lines older than that.
    /// - Parameter history: Everything worth keeping, including `sample`.
    func add(_ sample: PowerSample, history: [PowerSample]) {
        guard lineCount < history.count + 24 * 60, let file = try? FileHandle(forWritingTo: url) else {
            rewrite(history)
            return
        }
        defer { try? file.close() }
        do {
            try file.seekToEnd()
            try file.write(contentsOf: Data(Self.line(sample).utf8))
            lineCount += 1
        } catch {
            // The graphs still work from memory, so just miss this minute.
        }
    }

    private func rewrite(_ samples: [PowerSample]) {
        let text = Self.header + "\n" + samples.map(Self.line).joined()
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url, options: .atomic)
            lineCount = samples.count
        } catch {
            // As above. The next minute tries again.
        }
    }

    private static func line(_ sample: PowerSample) -> String {
        let battery = sample.batteryPercent.map { String(Int($0)) } ?? ""
        return String(format: "%d,%.2f,%.2f,%@,%d\n", Int(sample.date.timeIntervalSince1970),
                      sample.watts, sample.peakWatts, battery, sample.isDraining ? 1 : 0)
    }

    private static func sample(_ line: Substring) -> PowerSample? {
        let fields = line.split(separator: ",", omittingEmptySubsequences: false)
        guard fields.count == 5, let time = Int(fields[0]),
              let watts = Double(fields[1]), watts.isFinite,
              let peak = Double(fields[2]), peak.isFinite,
              fields[4] == "0" || fields[4] == "1"
        else { return nil }
        return PowerSample(date: Date(timeIntervalSince1970: TimeInterval(time)), watts: watts, peakWatts: peak,
                           batteryPercent: Int(fields[3]).map(Double.init), isDraining: fields[4] == "1")
    }
}

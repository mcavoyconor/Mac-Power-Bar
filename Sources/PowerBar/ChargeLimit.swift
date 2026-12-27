import Foundation

/// Reads the charge limit chosen in macOS's battery settings. macOS only gives
/// this to its own tools, so it comes from `pmset -g battlimit`. Apple does not
/// document that, so anything unexpected counts as having no limit.
final class ChargeLimit {
    /// Seconds before asking again. It rarely changes, and starting `pmset` costs
    /// more than taking a reading.
    private static let lifetime: TimeInterval = 30

    private var saved: (percent: Int?, date: Date)?

    /// The level charging stops at, or nil if it goes to 100%.
    func read() -> Int? {
        if let saved, abs(saved.date.timeIntervalSinceNow) < Self.lifetime { return saved.percent }
        let percent = Self.runPmset().flatMap(Self.parse)
        saved = (percent, Date())
        return percent
    }

    private static func runPmset() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "battlimit"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // Not closed by itself, and an app can only have so many files open.
        defer { try? output.fileHandleForReading.close() }
        guard (try? process.run()) != nil,
              let data = try? output.fileHandleForReading.readToEnd() else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Finds the lowest limit in force. The output is a heading, then a list of
    /// limits as an old-style property list, where every value is a string.
    static func parse(_ output: String) -> Int? {
        guard let start = output.firstIndex(of: "("),
              let list = try? PropertyListSerialization.propertyList(from: Data(output[start...].utf8), format: nil),
              let limits = list as? [[String: Any]]
        else { return nil }
        return limits
            .filter { $0["Terminated"] as? String != "1" }
            .compactMap { ($0["chargeSocLimitSoc"] as? String).flatMap { Int($0) } }
            .filter { (1..<100).contains($0) }
            .min()
    }
}

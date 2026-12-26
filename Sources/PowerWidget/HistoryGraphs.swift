import SwiftUI

/// How far back the graphs go, in minutes. Chosen in Settings.
enum GraphRange: Int, CaseIterable {
    case tenMinutes = 10
    case oneHour = 60
    case oneDay = 1440

    static let storageKey = "graphMinutes"

    var seconds: TimeInterval { TimeInterval(rawValue * 60) }

    var name: String {
        switch self {
        case .tenMinutes: "10 minutes"
        case .oneHour: "1 hour"
        case .oneDay: "24 hours"
        }
    }
}

/// Whether each graph is shown. Chosen in Settings.
enum GraphVisibility {
    static let powerKey = "showPowerGraph"
    static let batteryKey = "showBatteryGraph"
}

/// Colours for the battery graph.
private enum BatteryState {
    case charging, draining, low

    init(_ sample: PowerSample) {
        self = !sample.isDraining ? .charging : (sample.batteryPercent ?? 100) <= 20 ? .low : .draining
    }

    var color: Color {
        switch self {
        case .charging: .green
        case .draining: .orange
        case .low: .red
        }
    }
}

/// What the Mac has been using, above the battery level over the same time.
/// Pointing at either graph reads out both. Either can be turned off.
struct HistoryGraphs: View {
    let history: PowerHistory
    @AppStorage(GraphRange.storageKey) private var range = GraphRange.tenMinutes
    @AppStorage(GraphVisibility.powerKey) private var showsPower = true
    @AppStorage(GraphVisibility.batteryKey) private var showsBattery = true
    /// Pointer position across the plots, from 0 (left) to 1 (right).
    @State private var hoverPosition: Double?

    var body: some View {
        let end = history.latest?.date ?? Date()
        let segments = history.segments(range: range.seconds, endingAt: end)
        let samples = segments.flatMap { $0 }
        // A day is drawn from averages: 240 points across is about as fine as the
        // plots can show.
        let drawn = range == .oneDay ? segments.map { $0.averaged(every: range.seconds / 240) } : segments
        let points = drawn.flatMap { $0 }
        let hovered = hoverPosition.flatMap { nearest(to: $0, in: points, end: end) }
        let marks = marks(end: end)

        VStack(alignment: .leading, spacing: 4) {
            if showsPower {
                graph("Mac use", color: { _ in .blue }, value: \.watts, peak: \.peakWatts, scale: powerScale(points), unit: " W",
                      summary: hovered.map(powerSummary) ?? powerSummary(segments),
                      segments: drawn, hovered: hovered, marks: marks, end: end)
            }
            if showsBattery {
                graph("Battery", color: { BatteryState($0).color }, value: \.batteryPercent, scale: batteryScale(points), unit: "%",
                      summary: hovered.map { percent($0.batteryPercent) } ?? batterySummary(samples),
                      segments: drawn, hovered: hovered, marks: marks, end: end)
                    .padding(.top, showsPower ? 4 : 0)
            }
            timeline(marks: marks, hovered: hovered, end: end)
                .padding(.trailing, HistoryPlot.labelWidth)
            HStack(spacing: 12) {
                if showsPower { key("Mac use", .blue) }
                if showsBattery {
                    key("Charging", BatteryState.charging.color)
                    key("Draining", BatteryState.draining.color)
                    if samples.contains(where: { BatteryState($0) == .low }) {
                        key("Low", BatteryState.low.color)
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    private func graph(
        _ title: String, color: @escaping (PowerSample) -> Color, value: (PowerSample) -> Double?,
        peak: ((PowerSample) -> Double)? = nil, scale: ClosedRange<Double>, unit: String,
        summary: String, segments: [[PowerSample]], hovered: PowerSample?, marks: [TimeMark], end: Date
    ) -> some View {
        func point(_ sample: PowerSample, _ value: (PowerSample) -> Double?) -> CGPoint? {
            value(sample).map {
                CGPoint(x: position(of: sample.date, end: end),
                        y: HistoryPlot.topLevel * ($0 - scale.lowerBound) / (scale.upperBound - scale.lowerBound))
            }
        }

        /// Starts a new run at each colour change, joined on to the last one.
        func runs(_ segment: [PowerSample]) -> [HistoryPlot.Run] {
            var runs: [HistoryPlot.Run] = []
            for sample in segment {
                guard let point = point(sample, value) else { continue }
                let color = color(sample)
                if let last = runs.last, last.color == color {
                    runs[runs.count - 1].points.append(point)
                } else {
                    let join = runs.last?.points.last
                    runs.append(.init(color: color, points: [join, point].compactMap { $0 }))
                }
            }
            return runs
        }

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(summary)
            }
            HistoryPlot(runs: segments.flatMap(runs),
                        peaks: range == .oneDay ? peak.map { peak in segments.map { $0.compactMap { point($0, peak) } } } ?? [] : [],
                        hovered: hovered.flatMap { sample in point(sample, value).map { .init(color: color(sample), points: [$0]) } },
                        marks: marks.map(\.position),
                        topLabel: "\(Int(scale.upperBound.rounded()))\(unit)",
                        bottomLabel: "\(Int(scale.lowerBound))\(unit)",
                        hoverPosition: $hoverPosition)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) over the last \(range.name)")
        .accessibilityValue(summary)
    }

    private func key(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(name)
        }
    }

    /// The row under the graphs: how far back they go, or the times over a
    /// day. While pointing, the moment under the pointer.
    private func timeline(marks: [TimeMark], hovered: PowerSample?, end: Date) -> some View {
        HStack {
            Text("\(range.name) ago")
            Spacer()
            if let hovered {
                Text(time(of: hovered, end: end)).foregroundStyle(.primary)
                Spacer()
            }
            Text("Now")
        }
        .opacity(range == .oneDay && hovered == nil ? 0 : 1)
        .overlay {
            if range == .oneDay && hovered == nil {
                GeometryReader { geometry in
                    ForEach(marks.filter(\.isLabelled)) { mark in
                        Text(mark.date.formatted(.dateTime.hour()))
                            .fixedSize()
                            .position(x: geometry.size.width * mark.position, y: geometry.size.height / 2)
                    }
                }
            }
        }
    }

    /// Every six hours over a day. The short ranges have none.
    private func marks(end: Date) -> [TimeMark] {
        guard range == .oneDay else { return [] }
        return Calendar.current.sixHourMarks(from: end.addingTimeInterval(-range.seconds), to: end)
            .map { TimeMark(date: $0, position: position(of: $0, end: end)) }
    }

    /// Where a moment sits across the plots, from 0 (oldest) to 1 (now).
    private func position(of date: Date, end: Date) -> Double {
        1 - end.timeIntervalSince(date) / range.seconds
    }

    private func nearest(to target: Double, in samples: [PowerSample], end: Date) -> PowerSample? {
        func distance(_ sample: PowerSample) -> Double { abs(position(of: sample.date, end: end) - target) }
        return samples.min { distance($0) < distance($1) }
    }

    // Scales end at the highest point drawn, so both graphs reach the same height.

    private func powerScale(_ samples: [PowerSample]) -> ClosedRange<Double> {
        // Only a day's graph draws the peaks.
        0...max(samples.map(range == .oneDay ? \.peakWatts : \.watts).max() ?? 10, 1)
    }

    /// Zoomed in to the levels seen, because the battery changes slowly. Starts on
    /// a whole ten, at least 10% down, so small changes don't look like big ones.
    private func batteryScale(_ samples: [PowerSample]) -> ClosedRange<Double> {
        let levels = samples.compactMap(\.batteryPercent)
        guard let low = levels.min(), let high = levels.max() else { return 0...100 }
        return max((min(low, high - 10) / 10).rounded(.down) * 10, 0)...max(high, 1)
    }

    private func powerSummary(_ segments: [[PowerSample]]) -> String {
        // Weighted by time, because samples can be seconds or a minute apart.
        var time = 0.0, total = 0.0
        for segment in segments {
            for (sample, next) in zip(segment, segment.dropFirst()) {
                let seconds = next.date.timeIntervalSince(sample.date)
                time += seconds
                total += seconds * (sample.watts + next.watts) / 2
            }
        }
        guard time > 0, let peak = segments.joined().map(\.peakWatts).max() else { return "Collecting readings…" }
        return "Average \(PowerReading.format(total / time)) · Peak \(PowerReading.format(peak))"
    }

    private func powerSummary(_ sample: PowerSample) -> String {
        range == .oneDay
            ? "Average \(PowerReading.format(sample.watts)) · Peak \(PowerReading.format(sample.peakWatts))"
            : PowerReading.format(sample.watts)
    }

    private func batterySummary(_ samples: [PowerSample]) -> String {
        let levels = samples.compactMap(\.batteryPercent)
        guard let first = levels.first, let last = levels.last else { return percent(nil) }
        // The battery may have gone up and down many times in a day.
        if range == .oneDay { return "Lowest \(percent(levels.min())) · Highest \(percent(levels.max()))" }
        return first == last ? percent(last) : "\(percent(first)) to \(percent(last))"
    }

    private func percent(_ level: Double?) -> String {
        level.map { "\(Int($0))%" } ?? "–"
    }

    private func time(of sample: PowerSample, end: Date) -> String {
        if range == .oneDay { return sample.date.formatted(.dateTime.hour().minute()) }
        let seconds = Int(end.timeIntervalSince(sample.date).rounded())
        return switch seconds {
        case 0: "Latest"
        case 1..<60: "\(seconds) s ago"
        default: "\(seconds / 60) min ago"
        }
    }
}

extension Calendar {
    /// Each midnight, 6:00, 12:00 and 18:00 between two moments. Goes day by day,
    /// because days are 23 or 25 hours long when the clocks change.
    func sixHourMarks(from start: Date, to end: Date) -> [Date] {
        var marks: [Date] = []
        var day = startOfDay(for: start)
        while day < end {
            marks += [0, 6, 12, 18].compactMap { date(bySettingHour: $0, minute: 0, second: 0, of: day) }
            guard let next = date(byAdding: .day, value: 1, to: day) else { break }
            day = startOfDay(for: next)
        }
        return marks.filter { $0 > start && $0 < end }
    }
}

/// A time marked across the graphs, from 0 (left) to 1 (right).
private struct TimeMark: Identifiable {
    let date: Date
    let position: Double

    var id: Date { date }
    /// Whether there is room for its text, which is centred under its line.
    var isLabelled: Bool { (0.07...0.93).contains(position) }
}

/// A filled line. Points run from 0 to 1 in both directions, bottom left first.
private struct HistoryPlot: View {
    /// A stretch of line in one colour.
    struct Run {
        let color: Color
        var points: [CGPoint]
    }

    static let labelWidth: CGFloat = 38
    /// How far up the highest point goes, which leaves a gap above the line. Level
    /// with the middle of the top label.
    static let topLevel = 0.88

    let runs: [Run]
    /// Tops of the paler area showing how far readings went above their average.
    let peaks: [[CGPoint]]
    /// The point under the pointer, as a run of one.
    let hovered: Run?
    /// Where to draw upright lines, from 0 to 1.
    let marks: [Double]
    let topLabel: String
    let bottomLabel: String
    @Binding var hoverPosition: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            plot
            VStack(alignment: .leading) {
                Text(topLabel)
                Spacer(minLength: 0)
                Text(bottomLabel)
            }
            .padding(.leading, 6)
            .frame(width: Self.labelWidth, alignment: .leading)
        }
        .frame(height: 48)
    }

    private var plot: some View {
        Canvas { [runs, peaks, hovered, marks] context, size in
            func place(_ point: CGPoint) -> CGPoint {
                // Inset by a point, so lines along the edges aren't cut in half.
                CGPoint(x: size.width * point.x, y: 1 + (size.height - 2) * (1 - point.y))
            }

            for y in [0.5, size.height - 0.5] {
                let line = Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }
                context.stroke(line, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
            }

            for mark in marks {
                let x = size.width * mark
                let line = Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }
                context.stroke(line, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
            }

            /// The line, and the area below it. A single point becomes a sliver,
            /// so a short spell awake still shows.
            func shape(_ points: [CGPoint]) -> (line: Path, area: Path)? {
                guard let first = points.first, var last = points.last else { return nil }
                var line = Path { $0.addLines(points) }
                if points.count == 1 {
                    last.x += 1
                    line.addLine(to: last)
                }
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
                return (line, area)
            }

            for peak in peaks {
                guard let (_, area) = shape(peak.map(place)) else { continue }
                context.fill(area, with: .color(.blue.opacity(0.18)))
            }

            for run in runs {
                guard let (line, area) = shape(run.points.map(place)) else { continue }
                context.fill(area, with: .color(run.color.opacity(0.25)))
                context.stroke(line, with: .color(run.color), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }

            if let hovered, let point = hovered.points.first {
                let center = place(point)
                let line = Path { $0.move(to: CGPoint(x: center.x, y: 0)); $0.addLine(to: CGPoint(x: center.x, y: size.height)) }
                context.stroke(line, with: .color(.secondary), lineWidth: 0.75)
                context.fill(Path(ellipseIn: CGRect(x: center.x - 3.5, y: center.y - 3.5, width: 7, height: 7)),
                             with: .color(hovered.color))
            }
        }
        .overlay {
            GeometryReader { geometry in
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location): hoverPosition = location.x / geometry.size.width
                        case .ended: hoverPosition = nil
                        }
                    }
            }
        }
    }
}

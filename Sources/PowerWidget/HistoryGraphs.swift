import SwiftUI

/// How far back the graphs go, in minutes. Chosen in Settings.
enum GraphRange: Int, CaseIterable {
    case tenMinutes = 10
    case oneHour = 60
    case oneDay = 1440

    static let storageKey = "graphMinutes"

    var seconds: TimeInterval { TimeInterval(rawValue * 60) }

    /// How many seconds each point drawn is averaged over, or nil to draw every
    /// reading. 240 points across is about as fine as the plots can show.
    var averagingStep: TimeInterval? { self == .tenMinutes ? nil : seconds / 240 }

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

    // Preparing the graphs is the slow part, so the pointer is followed in
    // `HoverableGraphs` instead. Otherwise each movement would do all this again.
    var body: some View {
        let span = GraphSpan(range: range, end: history.latest?.date ?? Date())
        let segments = history.segments(range: range.seconds, endingAt: span.end)
        let samples = segments.flatMap { $0 }
        let drawn = range.averagingStep.map { step in segments.map { $0.averaged(every: step) } } ?? segments
        let points = drawn.flatMap { $0 }
        let marks = marks(span)

        VStack(alignment: .leading, spacing: 4) {
            HoverableGraphs(
                graphs: [
                    showsPower ? graph("Mac use", color: { _ in .blue }, value: \.watts, peak: \.peakWatts,
                                       scale: powerScale(points), unit: " W", summary: powerSummary(segments),
                                       reading: powerSummary, segments: drawn, marks: marks, span: span) : nil,
                    showsBattery ? graph("Battery", color: { BatteryState($0).color }, value: \.batteryPercent,
                                         scale: batteryScale(points), unit: "%", summary: batterySummary(samples),
                                         reading: { percent($0.batteryPercent) }, segments: drawn, marks: marks, span: span) : nil
                ].compactMap { $0 },
                samples: points, marks: marks, span: span)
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
        _ title: String, color: @escaping (PowerSample) -> Color, value: @escaping (PowerSample) -> Double?,
        peak: ((PowerSample) -> Double)? = nil, scale: ClosedRange<Double>, unit: String, summary: String,
        reading: @escaping (PowerSample) -> String, segments: [[PowerSample]], marks: [TimeMark], span: GraphSpan
    ) -> Graph {
        func point(_ sample: PowerSample, _ value: (PowerSample) -> Double?) -> CGPoint? {
            value(sample).map {
                CGPoint(x: span.position(of: sample.date),
                        y: HistoryPlot.topLevel * ($0 - scale.lowerBound) / (scale.upperBound - scale.lowerBound))
            }
        }

        /// Starts a new run at each colour change, joined on to the last one.
        func runs(_ segment: [PowerSample]) -> [HistoryLines.Run] {
            var runs: [HistoryLines.Run] = []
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

        let peaks = range.averagingStep == nil ? nil : peak.map { peak in segments.map { $0.compactMap { point($0, peak) } } }
        return Graph(title: title,
                     summary: summary,
                     lines: .init(runs: segments.flatMap(runs), peaks: peaks ?? [], marks: marks.map(\.position)),
                     topLabel: "\(Int(scale.upperBound.rounded()))\(unit)",
                     bottomLabel: "\(Int(scale.lowerBound))\(unit)",
                     reading: reading,
                     marker: { sample in point(sample, value).map { .init(point: $0, color: color(sample)) } })
    }

    private func key(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(name)
        }
    }

    /// Every six hours over a day. The short ranges have none.
    private func marks(_ span: GraphSpan) -> [TimeMark] {
        guard range == .oneDay else { return [] }
        return Calendar.current.sixHourMarks(from: span.end.addingTimeInterval(-range.seconds), to: span.end)
            .map { TimeMark(date: $0, position: span.position(of: $0)) }
    }

    // Scales end at the highest point drawn, so both graphs reach the same height.

    private func powerScale(_ samples: [PowerSample]) -> ClosedRange<Double> {
        // Peaks are only drawn along with averages.
        0...max(samples.map(range.averagingStep == nil ? \.watts : \.peakWatts).max() ?? 10, 1)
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
        range.averagingStep == nil
            ? PowerReading.format(sample.watts)
            : "Average \(PowerReading.format(sample.watts)) · Peak \(PowerReading.format(sample.peakWatts))"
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
}

/// The time the graphs cover.
private struct GraphSpan {
    let range: GraphRange
    let end: Date

    /// Where a moment sits across the plots, from 0 (oldest) to 1 (now).
    func position(of date: Date) -> Double {
        1 - end.timeIntervalSince(date) / range.seconds
    }
}

/// One graph, ready to draw.
private struct Graph: Identifiable {
    let title: String
    /// Shown beside the title, except while pointing.
    let summary: String
    let lines: HistoryLines
    let topLabel: String
    let bottomLabel: String
    /// Shown instead of the summary while pointing at a sample.
    let reading: (PowerSample) -> String
    let marker: (PowerSample) -> HistoryPlot.Marker?

    var id: String { title }
}

/// The graphs and the times under them, with a marker that follows the pointer.
private struct HoverableGraphs: View {
    let graphs: [Graph]
    /// Every point drawn, oldest first.
    let samples: [PowerSample]
    let marks: [TimeMark]
    let span: GraphSpan
    /// Pointer position across the plots, from 0 (left) to 1 (right).
    @State private var hoverPosition: Double?

    var body: some View {
        let hovered = hoverPosition.flatMap(nearest)

        ForEach(graphs) { graph in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(graph.title)
                    Spacer()
                    Text(hovered.map(graph.reading) ?? graph.summary)
                }
                HistoryPlot(lines: graph.lines,
                            marker: hovered.flatMap(graph.marker),
                            topLabel: graph.topLabel,
                            bottomLabel: graph.bottomLabel,
                            hoverPosition: $hoverPosition)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(graph.title) over the last \(span.range.name)")
            .accessibilityValue(hovered.map(graph.reading) ?? graph.summary)
            .padding(.top, graph.id == graphs.first?.id ? 0 : 4)
        }
        timeline(hovered: hovered)
            .padding(.trailing, HistoryPlot.labelWidth)
    }

    /// The row under the graphs: how far back they go, or the times over a
    /// day. While pointing, the moment under the pointer.
    private func timeline(hovered: PowerSample?) -> some View {
        HStack {
            Text("\(span.range.name) ago")
            Spacer()
            if let hovered {
                Text(time(of: hovered)).foregroundStyle(.primary)
                Spacer()
            }
            Text("Now")
        }
        .opacity(span.range == .oneDay && hovered == nil ? 0 : 1)
        .overlay {
            if span.range == .oneDay && hovered == nil {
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

    private func nearest(to target: Double) -> PowerSample? {
        func distance(_ sample: PowerSample) -> Double { abs(span.position(of: sample.date) - target) }
        return samples.min { distance($0) < distance($1) }
    }

    private func time(of sample: PowerSample) -> String {
        if span.range == .oneDay { return sample.date.formatted(.dateTime.hour().minute()) }
        let seconds = Int(span.end.timeIntervalSince(sample.date).rounded())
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

/// A graph's lines, labels and marker.
private struct HistoryPlot: View {
    /// The point under the pointer.
    struct Marker {
        let point: CGPoint
        let color: Color
    }

    static let labelWidth: CGFloat = 38
    /// How far up the highest point goes, which leaves a gap above the line. Level
    /// with the middle of the top label.
    static let topLevel = 0.88

    let lines: HistoryLines
    let marker: Marker?
    let topLabel: String
    let bottomLabel: String
    @Binding var hoverPosition: Double?

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Separate views, so moving the marker doesn't redraw the lines.
            lines
                .equatable()
                .overlay { GeometryReader { pointerArea(size: $0.size) } }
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

    private func pointerArea(size: CGSize) -> some View {
        ZStack {
            if let marker {
                let center = HistoryLines.place(marker.point, in: size)
                Rectangle()
                    .fill(Color.secondary)
                    .frame(width: 0.75, height: size.height)
                    .position(x: center.x, y: size.height / 2)
                Circle()
                    .fill(marker.color)
                    .frame(width: 7, height: 7)
                    .position(center)
            }
            Color.clear
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    // Whole points only, so tiny movements change nothing.
                    case .active(let location): hoverPosition = location.x.rounded() / size.width
                    case .ended: hoverPosition = nil
                    }
                }
        }
    }
}

/// Filled lines. Points run from 0 to 1 in both directions, bottom left first.
private struct HistoryLines: View, Equatable {
    /// A stretch of line in one colour.
    struct Run: Equatable {
        let color: Color
        var points: [CGPoint]
    }

    let runs: [Run]
    /// Tops of the paler area showing how far readings went above their average.
    let peaks: [[CGPoint]]
    /// Where to draw upright lines, from 0 to 1.
    let marks: [Double]

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.runs == b.runs && a.peaks == b.peaks && a.marks == b.marks
    }

    nonisolated static func place(_ point: CGPoint, in size: CGSize) -> CGPoint {
        // Inset by a point, so lines along the edges aren't cut in half.
        CGPoint(x: size.width * point.x, y: 1 + (size.height - 2) * (1 - point.y))
    }

    var body: some View {
        Canvas { [runs, peaks, marks] context, size in
            func place(_ point: CGPoint) -> CGPoint { Self.place(point, in: size) }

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
        }
    }
}

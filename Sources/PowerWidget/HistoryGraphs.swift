import SwiftUI

/// How far back the graphs go. Chosen in Settings.
enum GraphRange: Int, CaseIterable {
    case tenMinutes = 10
    case oneHour = 60

    static let storageKey = "graphMinutes"

    var seconds: TimeInterval { TimeInterval(rawValue * 60) }
    var name: String { self == .oneHour ? "1 hour" : "\(rawValue) minutes" }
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
/// Pointing at either graph reads out both.
struct HistoryGraphs: View {
    let history: PowerHistory
    @AppStorage(GraphRange.storageKey) private var range = GraphRange.tenMinutes
    /// Pointer position across the plots, from 0 (left) to 1 (right).
    @State private var hoverPosition: Double?

    var body: some View {
        let end = history.samples.last?.date ?? Date()
        let segments = history.segments(range: range.seconds, endingAt: end)
        let samples = segments.flatMap { $0 }
        let hovered = hoverPosition.flatMap { nearest(to: $0, in: samples, end: end) }

        VStack(alignment: .leading, spacing: 4) {
            graph("Mac use", color: { _ in .blue }, value: \.watts, scale: powerScale(samples), unit: " W",
                  summary: hovered.map { PowerReading.format($0.watts) } ?? powerSummary(samples),
                  segments: segments, hovered: hovered, end: end)
            graph("Battery", color: { BatteryState($0).color }, value: \.batteryPercent, scale: batteryScale(samples), unit: "%",
                  summary: hovered.map { percent($0.batteryPercent) } ?? batterySummary(samples),
                  segments: segments, hovered: hovered, end: end)
                .padding(.top, 4)
            HStack {
                Text("\(range.name) ago")
                Spacer()
                if let hovered {
                    Text(age(of: hovered, end: end)).foregroundStyle(.primary)
                    Spacer()
                }
                Text("Now")
            }
            .padding(.trailing, HistoryPlot.labelWidth)
            HStack(spacing: 12) {
                key("Mac use", .blue)
                key("Charging", BatteryState.charging.color)
                key("Draining", BatteryState.draining.color)
                if samples.contains(where: { BatteryState($0) == .low }) {
                    key("Low", BatteryState.low.color)
                }
            }
            .accessibilityHidden(true)
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    private func graph(
        _ title: String, color: @escaping (PowerSample) -> Color, value: (PowerSample) -> Double?, scale: ClosedRange<Double>, unit: String,
        summary: String, segments: [[PowerSample]], hovered: PowerSample?, end: Date
    ) -> some View {
        func point(_ sample: PowerSample) -> CGPoint? {
            value(sample).map {
                CGPoint(x: position(of: sample, end: end),
                        y: ($0 - scale.lowerBound) / (scale.upperBound - scale.lowerBound))
            }
        }

        /// Starts a new run at each colour change, joined on to the last one.
        func runs(_ segment: [PowerSample]) -> [HistoryPlot.Run] {
            var runs: [HistoryPlot.Run] = []
            for sample in segment {
                guard let point = point(sample) else { continue }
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
                        hovered: hovered.flatMap { sample in point(sample).map { .init(color: color(sample), points: [$0]) } },
                        topLabel: "\(Int(scale.upperBound))\(unit)",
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

    /// Where a sample sits across the plots, from 0 (oldest) to 1 (now).
    private func position(of sample: PowerSample, end: Date) -> Double {
        1 - end.timeIntervalSince(sample.date) / range.seconds
    }

    private func nearest(to target: Double, in samples: [PowerSample], end: Date) -> PowerSample? {
        func distance(_ sample: PowerSample) -> Double { abs(position(of: sample, end: end) - target) }
        return samples.min { distance($0) < distance($1) }
    }

    // Scales end on whole tens, so they don't keep shifting.

    private func powerScale(_ samples: [PowerSample]) -> ClosedRange<Double> {
        let peak = samples.map(\.watts).max() ?? 0
        return 0...max((peak / 10).rounded(.up) * 10, 10)
    }

    /// Zoomed in to the levels seen, because the battery changes slowly.
    private func batteryScale(_ samples: [PowerSample]) -> ClosedRange<Double> {
        let levels = samples.compactMap(\.batteryPercent)
        guard let low = levels.min(), let high = levels.max() else { return 0...100 }
        let top = max((high / 10).rounded(.up) * 10, 10)
        return min((low / 10).rounded(.down) * 10, top - 10)...top
    }

    private func powerSummary(_ samples: [PowerSample]) -> String {
        guard samples.count > 1, let peak = samples.map(\.watts).max() else { return "Collecting readings…" }
        let average = samples.map(\.watts).reduce(0, +) / Double(samples.count)
        return "Average \(PowerReading.format(average)) · Peak \(PowerReading.format(peak))"
    }

    private func batterySummary(_ samples: [PowerSample]) -> String {
        let levels = samples.compactMap(\.batteryPercent)
        guard let first = levels.first, let last = levels.last else { return percent(nil) }
        return first == last ? percent(last) : "\(percent(first)) to \(percent(last))"
    }

    private func percent(_ level: Double?) -> String {
        level.map { "\(Int($0))%" } ?? "–"
    }

    private func age(of sample: PowerSample, end: Date) -> String {
        let seconds = Int(end.timeIntervalSince(sample.date).rounded())
        return switch seconds {
        case 0: "Latest"
        case 1..<60: "\(seconds) s ago"
        default: "\(seconds / 60) min ago"
        }
    }
}

/// A filled line. Points run from 0 to 1 in both directions, bottom left first.
private struct HistoryPlot: View {
    /// A stretch of line in one colour.
    struct Run {
        let color: Color
        var points: [CGPoint]
    }

    static let labelWidth: CGFloat = 38

    let runs: [Run]
    /// The point under the pointer, as a run of one.
    let hovered: Run?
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
        Canvas { [runs, hovered] context, size in
            func place(_ point: CGPoint) -> CGPoint {
                // Inset by a point, so lines along the edges aren't cut in half.
                CGPoint(x: size.width * point.x, y: 1 + (size.height - 2) * (1 - point.y))
            }

            for y in [0.5, size.height - 0.5] {
                let line = Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }
                context.stroke(line, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
            }

            for run in runs {
                let points = run.points.map(place)
                guard let first = points.first, let last = points.last else { continue }
                let line = Path { $0.addLines(points) }
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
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

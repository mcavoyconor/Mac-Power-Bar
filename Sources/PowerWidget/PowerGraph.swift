import SwiftUI

/// How far back the graph goes. Chosen in Settings.
enum GraphRange: Int, CaseIterable {
    case tenMinutes = 10
    case oneHour = 60

    static let storageKey = "graphMinutes"

    var seconds: TimeInterval { TimeInterval(rawValue * 60) }
    var name: String { self == .oneHour ? "1 hour" : "\(rawValue) minutes" }
}

/// A small filled graph of what the Mac has been using.
struct PowerGraph: View {
    let history: PowerHistory
    @AppStorage(GraphRange.storageKey) private var range = GraphRange.tenMinutes
    /// Pointer position across the plot, from 0 (left) to 1 (right).
    @State private var hoverPosition: Double?

    private static let plotHeight: CGFloat = 56

    var body: some View {
        let end = history.samples.last?.date ?? Date()
        let segments = history.segments(range: range.seconds, endingAt: end)
        let samples = segments.flatMap { $0 }
        let top = axisTop(for: samples)
        let hovered = hoverPosition.flatMap { nearest(to: $0, in: samples, end: end) }

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                plot(segments, end: end, top: top, hovered: hovered)
                VStack(alignment: .leading) {
                    Text("\(Int(top)) W")
                    Spacer(minLength: 0)
                    Text("0")
                }
                .frame(width: 32, height: Self.plotHeight, alignment: .leading)
            }
            HStack {
                Text("\(range.name) ago")
                Spacer()
                Text("Now")
            }
            .padding(.trailing, 38)
            Text(summary(of: samples, hovered: hovered, end: end))
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Power use over the last \(range.name)")
        .accessibilityValue(summary(of: samples, hovered: nil, end: end))
    }

    private func plot(_ segments: [[PowerSample]], end: Date, top: Double, hovered: PowerSample?) -> some View {
        let range = range.seconds
        return Canvas { context, size in
            func point(_ sample: PowerSample) -> CGPoint {
                CGPoint(x: size.width * Self.position(of: sample, end: end, range: range),
                        y: size.height * (1 - sample.watts / top))
            }

            for y in [0.5, size.height - 0.5] {
                let line = Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }
                context.stroke(line, with: .color(.secondary.opacity(0.35)), lineWidth: 0.5)
            }

            for segment in segments {
                let points = segment.map(point)
                guard let first = points.first, let last = points.last else { continue }
                let line = Path { $0.addLines(points) }
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
                context.fill(area, with: .color(.blue.opacity(0.25)))
                context.stroke(line, with: .color(.blue), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }

            if let hovered {
                let center = point(hovered)
                let line = Path { $0.move(to: CGPoint(x: center.x, y: 0)); $0.addLine(to: CGPoint(x: center.x, y: size.height)) }
                context.stroke(line, with: .color(.secondary), lineWidth: 0.75)
                context.fill(Path(ellipseIn: CGRect(x: center.x - 3.5, y: center.y - 3.5, width: 7, height: 7)),
                             with: .color(.blue))
            }
        }
        .frame(height: Self.plotHeight)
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

    /// Where a sample sits across the plot, from 0 (oldest) to 1 (now).
    private nonisolated static func position(of sample: PowerSample, end: Date, range: TimeInterval) -> Double {
        1 - end.timeIntervalSince(sample.date) / range
    }

    private func nearest(to target: Double, in samples: [PowerSample], end: Date) -> PowerSample? {
        func distance(_ sample: PowerSample) -> Double {
            abs(Self.position(of: sample, end: end, range: range.seconds) - target)
        }
        return samples.min { distance($0) < distance($1) }
    }

    /// Rounds up to the next 10 W, so the scale doesn't keep shifting.
    private func axisTop(for samples: [PowerSample]) -> Double {
        let peak = samples.map(\.watts).max() ?? 0
        return max((peak / 10).rounded(.up) * 10, 10)
    }

    private func summary(of samples: [PowerSample], hovered: PowerSample?, end: Date) -> String {
        if let hovered {
            let seconds = Int(end.timeIntervalSince(hovered.date).rounded())
            let when = switch seconds {
            case 0: "now"
            case 1..<60: "\(seconds) s ago"
            default: "\(seconds / 60) min ago"
            }
            return PowerReading.format(hovered.watts) + ", " + when
        }
        guard samples.count > 1, let peak = samples.map(\.watts).max() else { return "Collecting readings…" }
        let average = samples.map(\.watts).reduce(0, +) / Double(samples.count)
        return "Average \(PowerReading.format(average)) · Peak \(PowerReading.format(peak))"
    }
}

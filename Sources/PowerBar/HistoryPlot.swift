import SwiftUI

/// A graph's lines, labels and marker.
struct HistoryPlot: View {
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
struct HistoryLines: View, Equatable {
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

import SwiftUI

/// A ring for each accessory's battery, up to four across.
struct DeviceRings: View {
    /// Whether they are shown. Chosen in Settings.
    static let visibilityKey = "showDevices"

    let devices: [DeviceBattery]

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: min(devices.count, 4))
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(devices, content: DeviceRing.init)
        }
    }
}

private struct DeviceRing: View {
    let device: DeviceBattery

    var body: some View {
        VStack(spacing: 4) {
            ring
            Text("\(device.percent)%").font(.callout).monospacedDigit()
            Text(device.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .help(device.summary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(device.name)
        .accessibilityValue(device.levels)
    }

    private var ring: some View {
        // While charging, the ring stops short at the top to leave room for the bolt.
        let gap = device.isCharging ? 0.075 : 0
        let level = gap + (1 - 2 * gap) * Double(device.percent) / 100
        return ZStack {
            arc(from: gap, to: 1 - gap).foregroundStyle(.quaternary)
            arc(from: gap, to: level).foregroundStyle(device.isLow ? .red : .green)
            Image(systemName: device.icon).font(.system(size: 15))
            if device.isCharging {
                Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(.green).offset(y: -20)
            }
        }
        .frame(width: 40, height: 40)
        // The line is centred on the circle's edge, so half of it falls outside.
        .padding(2)
    }

    /// Part of a circle, clockwise from the top. 1 is all the way round.
    private func arc(from start: Double, to end: Double) -> some View {
        Circle()
            .trim(from: start, to: end)
            .stroke(style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }
}

extension DeviceBattery {
    /// The same level as the battery graph.
    var isLow: Bool { percent <= 20 && !isCharging }

    /// Short enough to fit under a ring.
    var label: String {
        switch kind {
        case .airPods: "AirPods"
        case .headphones: "Headphones"
        case .chargingCase: "Case"
        case .mouse: "Mouse"
        case .keyboard: "Keyboard"
        case .trackpad: "Trackpad"
        case .other: name
        }
    }

    /// An SF Symbol.
    var icon: String {
        switch kind {
        case .airPods: "airpods"
        case .headphones: "headphones"
        case .chargingCase: "airpods.chargingcase.fill"
        case .mouse: "magicmouse.fill"
        case .keyboard: "keyboard.fill"
        case .trackpad: "rectangle.and.hand.point.up.left.fill"
        case .other: "battery.100percent"
        }
    }

    /// Such as "Left 72% · Right 75%, charging".
    var levels: String {
        let text = earbuds.isEmpty ? "\(percent)%" : earbuds.map { "\($0.side) \($0.percent)%" }.joined(separator: " · ")
        return isCharging ? text + ", charging" : text
    }

    /// Such as "Sam’s AirPods Pro: Left 72% · Right 75%".
    var summary: String { "\(name): \(levels)" }
}

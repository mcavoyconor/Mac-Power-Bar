import Foundation
import IOKit.ps

/// The battery of a wireless accessory, such as AirPods, their case or a Magic Mouse.
struct DeviceBattery: Identifiable {
    let id: String
    /// Such as "Sam’s AirPods Pro".
    let name: String
    let kind: Kind
    /// For earbuds, the lower of the two.
    let percent: Int
    let isCharging: Bool
    /// The left and right levels, for earbuds.
    let earbuds: [Earbud]

    enum Kind {
        case airPods, headphones, chargingCase, mouse, keyboard, trackpad, other
    }

    struct Earbud {
        let side: String
        let percent: Int
    }
}

/// Reads macOS's own list of accessory batteries, the one `pmset -g accps` prints.
/// macOS adds and removes devices itself as they come and go.
final class DeviceReader {
    private typealias CopySources = @convention(c) (Int32) -> Unmanaged<CFTypeRef>?
    private static let accessories: Int32 = 4

    /// Apple does not document this function, so it is looked up while running.
    /// If a macOS update removes it, no devices are shown.
    private let copySources: CopySources? = {
        let anyLibrary = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        return dlsym(anyLibrary, "IOPSCopyPowerSourcesByType").map { unsafeBitCast($0, to: CopySources.self) }
    }()

    func read() -> [DeviceBattery] {
        guard let info = copySources?(Self.accessories)?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return [] }
        return Self.devices(from: sources.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        })
    }

    static func devices(from descriptions: [[String: Any]]) -> [DeviceBattery] {
        // Earbuds come as one source with two parts, or as a source each. Their
        // case shares their group, but has a battery of its own.
        Dictionary(grouping: descriptions.compactMap(Source.init)) { $0.group + ($0.isCase ? " case" : "") }
            .compactMap { id, sources in device(id: id, sources: sources) }
            // A case is named after its AirPods, so this puts it straight after them.
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    private static func device(id: String, sources: [Source]) -> DeviceBattery? {
        guard let first = sources.first, let percent = sources.map(\.percent).min() else { return nil }
        let pieces: [Source] = sources.flatMap { $0.combined.isEmpty ? [$0] : $0.combined }
        let earbuds = ["Left", "Right"].compactMap { side in
            pieces.first { $0.part == side }.map { DeviceBattery.Earbud(side: side, percent: $0.percent) }
        }
        return DeviceBattery(id: id, name: first.name, kind: first.kind, percent: percent,
                             isCharging: sources.allSatisfy(\.isCharging), earbuds: earbuds)
    }

    /// One entry in macOS's list.
    private struct Source {
        let name: String
        let group: String
        let category: String
        let part: String
        let percent: Int
        let isCharging: Bool
        let combined: [Source]

        init?(_ details: [String: Any]) {
            guard let name = details[kIOPSNameKey] as? String,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  details[kIOPSIsPresentKey] as? Bool != false
            else { return nil }

            let maximum = details[kIOPSMaxCapacityKey] as? Int ?? 100
            guard maximum > 0 else { return nil }

            self.name = name
            group = details["Group Identifier"] as? String ?? details["Accessory Identifier"] as? String ?? name
            category = details["Accessory Category"] as? String ?? ""
            part = details["Part Identifier"] as? String ?? ""
            percent = min(max(current * 100 / maximum, 0), 100)
            isCharging = details[kIOPSIsChargingKey] as? Bool ?? false
            combined = (details["Combined Parts"] as? [[String: Any]] ?? []).compactMap(Source.init)
        }

        var isCase: Bool { category == "Audio Battery Case" }

        var kind: DeviceBattery.Kind {
            switch category {
            case "Audio Battery Case": .chargingCase
            case "Headset", "Headphone": name.contains("AirPods") ? .airPods : .headphones
            case "Mouse": .mouse
            case "Keyboard": .keyboard
            case "Trackpad": .trackpad
            default: .other
            }
        }
    }
}

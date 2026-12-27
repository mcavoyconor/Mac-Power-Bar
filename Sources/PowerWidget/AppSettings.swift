import SwiftUI

/// Everything that can be changed in Settings. Changing a key loses what people
/// have chosen.
enum AppSettings {
    /// Seconds between readings.
    static let updateInterval = Setting(key: "updateInterval", defaultValue: 1.0)
    static let graphRange = Setting(key: "graphMinutes", defaultValue: GraphRange.tenMinutes)
    static let showsPowerGraph = Setting(key: "showPowerGraph", defaultValue: true)
    static let showsBatteryGraph = Setting(key: "showBatteryGraph", defaultValue: true)
    static let showsDevices = Setting(key: "showDevices", defaultValue: true)
}

/// The name a setting is saved under, and its value until it is changed.
struct Setting<Value: Sendable>: Sendable {
    let key: String
    let defaultValue: Value
}

extension AppStorage {
    init(_ setting: Setting<Value>) where Value == Bool {
        self.init(wrappedValue: setting.defaultValue, setting.key)
    }

    init(_ setting: Setting<Value>) where Value: RawRepresentable, Value.RawValue == Int {
        self.init(wrappedValue: setting.defaultValue, setting.key)
    }
}

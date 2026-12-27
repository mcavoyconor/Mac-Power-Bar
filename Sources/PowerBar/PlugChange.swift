import Foundation

/// Keeps showing the last good "Mac is using" figure for a few seconds after
/// plugging in or unplugging. The charger and battery sensors update half a second
/// apart, so while power is moving from one to the other they don't add up.
struct PlugChange {
    /// Seconds until the sensors agree again. Charging takes a while to build up.
    static func settlingTime(isPluggedIn: Bool) -> TimeInterval { isPluggedIn ? 8 : 3 }

    private var wasPluggedIn: Bool?
    private var steadyWatts: Double?
    private var settlesAt: TimeInterval?

    /// Returns the seconds until readings can be trusted again, or nil if this one can.
    /// - Parameter time: Seconds on a clock that is never put back.
    mutating func hold(_ reading: inout PowerReading, at time: TimeInterval) -> TimeInterval? {
        if let wasPluggedIn, wasPluggedIn != reading.isPluggedIn {
            settlesAt = time + Self.settlingTime(isPluggedIn: reading.isPluggedIn)
        }
        wasPluggedIn = reading.isPluggedIn

        if let settlesAt, time < settlesAt {
            reading.heldSystemWatts = steadyWatts
            // On battery the two are the same.
            if !reading.isPluggedIn { reading.batteryWatts = steadyWatts }
            return settlesAt - time
        }
        settlesAt = nil
        steadyWatts = reading.systemWatts
        return nil
    }
}

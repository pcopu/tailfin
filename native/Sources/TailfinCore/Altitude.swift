// Swift port of Felix Yang's MIT-licensed src/simulation/flight-atmosphere.ts.
import Foundation

public enum AltitudeMode: String, Sendable { case climb = "CLB", descent = "DES", hold = "ALT" }

public enum Altitude {
    public static func target(selected: Double, terrainPeak: Double) -> (selected: Double, floor: Double, effective: Double) {
        let selection = selected.isFinite ? min(12000, max(4000, (selected / 1000).rounded(.toNearestOrAwayFromZero) * 1000)) : 12000
        let peak = terrainPeak.isFinite ? max(0, terrainPeak) : 0
        let floor = min(12000, max(4000, ceil((peak + 1000) / 1000) * 1000))
        return (selection, floor, max(selection, floor))
    }

    public static func mode(current: Double, target: Double, verticalSpeed: Double) -> AltitudeMode {
        let error = target - current
        if error > 35 || (error > 12 && verticalSpeed > 2.5) { return .climb }
        if error < -35 || (error < -12 && verticalSpeed < -2.5) { return .descent }
        return .hold
    }

    public static func targetVerticalSpeed(current: Double, target: Double, heave: Double = 0) -> Double {
        let error = target + heave - current
        if abs(error) <= 500 {
            return min(240, max(-220, error * ((error >= 0 ? 240.0 : 220.0) / 500)))
        }
        return error > 0 ? 240 : -220
    }

    public static func isa(altitude: Double) -> (sigma: Double, oatC: Double) {
        let h = min(20000, max(0, altitude))
        if h <= 11000 {
            let ratio = max(0.5, 1 - (0.0065 * h) / 288.15)
            return (pow(ratio, 4.25588), 15 - (h * (1 / 0.3048) * 1.98) / 1000)
        }
        let sigma = pow(216.65 / 288.15, 4.25588) * exp((-9.80665 * (h - 11000)) / (287.05 * 216.65))
        return (sigma, -56)
    }
}

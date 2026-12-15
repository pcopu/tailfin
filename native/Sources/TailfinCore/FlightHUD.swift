import Foundation

/// Original Tailfin HUD quantities, independent of the cockpit's KIAS display.
public struct FlightHUD: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case terrain, autopilot, manual }
    public let tas, altitude, vertical: Int
    public let heading: String
    public let mode: Mode

    public init(tasKnots: Double, headingDegrees: Double, altitudeMeters: Double,
                verticalFeetPerMinute: Double, terrainFloor: Double, selectedAltitude: Double,
                autopilot: Bool) {
        func rounded(_ n: Double) -> Int {
            guard n.isFinite, abs(n) < 1e12 else { return 0 }
            return Int(n.rounded(.down) + (n - n.rounded(.down) >= 0.5 ? 1 : 0))
        }
        tas = rounded(tasKnots)
        altitude = rounded(altitudeMeters)
        vertical = rounded(verticalFeetPerMinute / 10) * 10
        let bearing = ((rounded(headingDegrees) % 360) + 360) % 360
        heading = String(repeating: "0", count: max(0, 3-String(bearing).count)) + String(bearing)
        mode = terrainFloor > selectedAltitude ? .terrain : autopilot ? .autopilot : .manual
    }
}

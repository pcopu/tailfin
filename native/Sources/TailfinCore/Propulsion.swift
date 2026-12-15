// Swift port of Felix Yang's MIT-licensed src/simulation/propulsion.ts.
import Foundation

public struct SpeedEnvelope: Sendable {
    public let min, cruise, max: Double
    public init(min: Double, cruise: Double, max: Double) {
        precondition(min < max && (min...max).contains(cruise))
        (self.min, self.cruise, self.max) = (min, cruise, max)
    }
}

public struct RPMSettings: Sendable {
    public let initial, minimum, maximum, base, throttleGain, climbGain, speedGain: Double
    public init(initial: Double, minimum: Double, maximum: Double, base: Double,
                throttleGain: Double, climbGain: Double, speedGain: Double) {
        precondition(minimum <= maximum)
        (self.initial, self.minimum, self.maximum, self.base) = (initial, minimum, maximum, base)
        (self.throttleGain, self.climbGain, self.speedGain) = (throttleGain, climbGain, speedGain)
    }
}
public struct PropulsionProfile: Sendable {
    public let clean, fullFlaps: SpeedEnvelope
    public let rpm: RPMSettings
    public let idle, throttleRange, speedResponse: Double
    public let trim: Double?
    public let flapLimited: Bool
    public init(clean: SpeedEnvelope, fullFlaps: SpeedEnvelope, rpm: RPMSettings,
                idle: Double, throttleRange: Double, speedResponse: Double,
                trim: Double? = nil, flapLimited: Bool = false) {
        (self.clean, self.fullFlaps, self.rpm) = (clean, fullFlaps, rpm)
        (self.idle, self.throttleRange, self.speedResponse) = (idle, throttleRange, speedResponse)
        (self.trim, self.flapLimited) = (trim, flapLimited)
    }
}
public struct Propulsion: Sendable {
    public private(set) var throttle, targetSpeedKt, speedMps, rpm: Double
    public static let metersPerSecondToKnots = 1.94384449
    public static let knotsToMetersPerSecond = 1 / metersPerSecondToKnots

    private static func clamp(_ value: Double, _ a: Double, _ b: Double) -> Double {
        min(b, max(a, value))
    }
    private static func damp(_ value: Double, _ target: Double, _ rate: Double, _ dt: Double) -> Double {
        value + (target - value) * (1 - exp(-rate * dt))
    }
    private static func curve(_ p: PropulsionProfile, _ speed: Double, _ low: Double, _ high: Double) -> Double {
        p.idle + p.throttleRange * (speed - low) / (high - low)
    }
    public init(cruise p: PropulsionProfile) {
        targetSpeedKt = p.clean.cruise
        speedMps = p.clean.cruise * Self.knotsToMetersPerSecond
        throttle = p.trim ?? Self.clamp(Self.curve(p, p.clean.cruise, p.clean.min, p.clean.max), 0.24, 1)
        rpm = p.rpm.initial
    }
    mutating func carryRPM(_ value:Double) {rpm=value}
    public static func bankLoadFactor(_ bank: Double) -> Double { 1 / max(0.55, cos(bank)) }

    @discardableResult
    public mutating func step(_ p: PropulsionProfile, dt: Double, autopilot: Bool,
                              throttleAxis: Double, flapsActual: Double, bankRight: Double,
                              verticalSpeed: Double) -> Double {
        let minimum = p.clean.min + flapsActual * (p.fullFlaps.min - p.clean.min)
        let maximum = p.clean.max + flapsActual * (p.fullFlaps.max - p.clean.max)
        let climb = Atmosphere.climbThrottleOffset(verticalSpeed)
        if throttleAxis != 0 {
            throttle = Self.clamp(throttle + throttleAxis * 0.42 * dt, 0.24, 1)
            targetSpeedKt = Self.clamp(minimum + ((throttle - 0.24) / 0.76) * (maximum - minimum),
                                      minimum, maximum)
        } else {
            if autopilot {
                let cruise = p.clean.cruise + flapsActual * (p.fullFlaps.cruise - p.clean.cruise)
                targetSpeedKt = Self.damp(targetSpeedKt, Self.clamp(cruise, minimum, maximum), 1.2, dt)
            } else {
                targetSpeedKt = Self.clamp(targetSpeedKt, minimum, maximum)
            }
            let baseline = p.flapLimited ? Self.curve(p, targetSpeedKt, minimum, maximum)
                : Self.clamp(Self.curve(p, targetSpeedKt, p.clean.min, p.clean.max), 0.24, 1)
            throttle = Self.damp(throttle, Self.clamp(baseline + climb, 0.24, 1), autopilot ? 2 : 1.8, dt)
        }
        let load = Self.bankLoadFactor(bankRight)
        let penalty = (load - 1) * 10 + flapsActual * 12
        let speed = Self.clamp(targetSpeedKt - penalty * 0.25, minimum, p.flapLimited ? maximum : p.clean.max)
        speedMps = Self.damp(speedMps, speed * Self.knotsToMetersPerSecond, p.speedResponse, dt)
        let targetRpm = p.rpm.base + throttle * p.rpm.throttleGain + climb * p.rpm.climbGain
            + (speedMps * Self.metersPerSecondToKnots - p.clean.min) * p.rpm.speedGain
        rpm = Self.damp(rpm, Self.clamp(targetRpm, p.rpm.minimum, p.rpm.maximum), 3.8, dt)
        return load
    }
}

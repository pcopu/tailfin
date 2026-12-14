// Swift port of Felix Yang's MIT-licensed src/simulation/lateral-control.ts.
import Foundation

public struct LateralTuning: Sendable {
    public var rate, acceleration, bank, pedal, autopilot, ramp, gain, lag: Double
    public init(rate: Double, acceleration: Double, bank: Double, pedal: Double,
                autopilot: Double, ramp: Double, gain: Double, lag: Double) {
        self.rate = rate
        self.acceleration = acceleration
        self.bank = bank
        self.pedal = pedal
        self.autopilot = autopilot
        self.ramp = ramp
        self.gain = gain
        self.lag = lag
    }
}

public struct LateralControl: Sendable {
    public private(set) var trackYaw = 0.0, bankRight = 0.0, rollRate = 0.0
    public private(set) var aileron = 0.0, rudder = 0.0
    private var pedal = 0.0, noseRight = 0.0, heldSeconds = 0.0, lastAxis = 0.0
    private var hold: Double?
    public var yaw: Double { Self.wrap(trackYaw - noseRight) }

    public init() {}
    public mutating func reset(trackYaw: Double, bankRight: Double = 0) {
        self = Self()
        self.trackYaw = trackYaw
        self.bankRight = bankRight
    }

    private static func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double {
        min(b, max(a, v))
    }
    private static func damp(_ v: Double, _ target: Double, _ lambda: Double, _ dt: Double) -> Double {
        v + (target - v) * (1 - exp(-lambda * dt))
    }
    private static func wrap(_ angle: Double) -> Double {
        guard angle.isFinite else { return 0 }
        let r = angle.truncatingRemainder(dividingBy: 2 * .pi)
        return r > .pi ? r - 2 * .pi : (r < -.pi ? r + 2 * .pi : r)
    }

    public mutating func step(dt: Double, speedMps: Double, rollAxis: Double, rudderAxis: Double,
                              gust: Double, autopilotBank: Double?, tuning: LateralTuning,
                              responseScale: Double, autoLevel: Bool, level: Bool) -> Double {
        guard dt.isFinite && dt > 0 && dt <= 0.2 else { return trackYaw }
        let rad = Double.pi / 180
        let manual = autopilotBank == nil
        let axis = manual && !level ? rollAxis : 0
        let rate = tuning.rate * responseScale * rad
        let acceleration = tuning.acceleration * responseScale * rad
        let limit = tuning.bank * rad
        if axis != lastAxis { heldSeconds = 0 }
        lastAxis = axis
        if !manual || axis != 0 || autoLevel { hold = nil }
        else if level { hold = 0 }
        else if hold == nil {
            hold = Self.clamp(bankRight + rollRate * abs(rollRate) / (2 * acceleration), -limit, limit)
        }
        let count = Int(ceil(dt * 120))
        let h = dt / Double(count)
        var turn = 0.0
        for _ in 0..<count {
            pedal = Self.damp(pedal, rudderAxis, 8, h)
            noseRight = Self.damp(noseRight, pedal * tuning.pedal * rad, 5, h)
            let bank = bankRight
            var target = autopilotBank ?? ((hold ?? 0) + noseRight * 1.8)
            var maxRate = manual ? rate * 0.78 : tuning.autopilot * rad
            if axis != 0 {
                target = axis * limit
                let t = min(1, (heldSeconds + 0.5 * h) / tuning.ramp)
                let authority = 0.38 + 0.62 * t * t * (3 - 2 * t)
                let recovery = Self.clamp((-axis * bank) / (8 * rad), 0, 1)
                maxRate = rate * max(authority, recovery)
                heldSeconds += h
            }
            let error = Self.clamp(target, -limit, limit) + gust - bank
            let desired = Self.clamp(error * tuning.gain, -maxRate, maxRate)
            let prior = rollRate
            let delta = Self.clamp(Self.damp(prior, desired, 1 / tuning.lag, h) - prior,
                                   -acceleration * h, acceleration * h)
            rollRate += delta
            bankRight += (prior + rollRate) * 0.5 * h
            let demand = (0.42 * delta) / (acceleration * h) + (0.58 * rollRate) / rate
            aileron = Self.damp(aileron, Self.clamp(demand, -1, 1), 16, h)
            rudder = 0.18 * aileron + 0.65 * pedal
            turn += 9.80665 * tan((bank + bankRight) * 0.5) * h / max(45, speedMps)
        }
        trackYaw = Self.wrap(trackYaw - turn)
        return trackYaw + turn * 0.5
    }
}

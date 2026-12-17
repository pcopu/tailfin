// Core step ordering follows Felix Yang's MIT-licensed src/simulation/fixed-wing.ts.
// This checkpoint uses heading hold; world navigation and tile providers are separate.
import Foundation

public enum PitchResponse: Sendable {
    case path(trim: Double)
    case curve(climbDegrees: Double, descentDegrees: Double, exponent: Double)

    func pitch(vertical: Double, speed: Double) -> Double {
        switch self {
        case .path(let trim): return atan2(vertical, speed) + trim
        case .curve(let climb, let descent, let exponent):
            if vertical >= 0 { return climb * pow(min(1, vertical / 240), exponent) * (.pi / 180) }
            return -descent * pow(min(1, -vertical / 220), exponent) * (.pi / 180)
        }
    }
}

public struct FixedWingTuning: Sendable {
    public let propulsion: PropulsionProfile
    public let lateral: LateralTuning
    public let pitch: PitchResponse
    public let turbulence: Double
    public init(propulsion: PropulsionProfile, lateral: LateralTuning, pitch: PitchResponse, turbulence: Double) {
        (self.propulsion, self.lateral, self.pitch, self.turbulence) = (propulsion, lateral, pitch, turbulence)
    }
}

public struct FlightStep: Sendable {
    public var dt, elapsed: Double
    public var weather: Weather
    public var inCloud, roll, rudder, throttle, responseScale: Double
    public var level, autoLevel: Bool
    public init(dt: Double, elapsed: Double, weather: Weather, inCloud: Double = 0,
                roll: Double = 0, rudder: Double = 0, throttle: Double = 0,
                responseScale: Double = 1, level: Bool = false, autoLevel: Bool = true) {
        (self.dt, self.elapsed, self.weather, self.inCloud) = (dt, elapsed, weather, inCloud)
        (self.roll, self.rudder, self.throttle, self.responseScale) = (roll, rudder, throttle, responseScale)
        (self.level, self.autoLevel) = (level, autoLevel)
    }
}

public struct FixedWing: Sendable {
    public private(set) var position: SIMD3<Double>, velocity = SIMD3<Double>.zero
    public private(set) var pitch = 0.0, elevator = 0.0, load = 1.0
    private var groundHeight = 0.0, loadFactor = 1.0
    public private(set) var flapsTarget = 0.0, flapsActual = 0.0, selectedAltitude: Double
    public private(set) var effectiveAltitude: Double, autopilot: Bool
    public private(set) var msaFloor=0.0
    public private(set) var lateral = LateralControl(), engine: Propulsion
    public var instruments: FlightInstruments {
        FlightInstruments(positionY:position.y,groundY:groundHeight,speedMPS:engine.speedMps,
            climbMPS:velocity.y,yaw:yaw,pitch:pitch,roll:bank,throttle:engine.throttle,
            rpm:engine.rpm,baseLoad:loadFactor,load:load,flaps:flapsActual)
    }
    public var yaw: Double { lateral.yaw }
    public var bank: Double { lateral.bankRight }
    private var heading: Double
    public private(set) var route: ScenicRoute?
    public private(set) var tuning: FixedWingTuning

    public init(tuning: FixedWingTuning, position: SIMD3<Double>, yaw: Double, altitude: Double, autopilot: Bool = true) {
        self.position = position
        self.tuning = tuning
        self.autopilot = autopilot
        heading = yaw
        lateral.reset(trackYaw: yaw)
        engine = Propulsion(cruise: tuning.propulsion)
        selectedAltitude = Altitude.target(selected: altitude, terrainPeak: 0).selected
        effectiveAltitude = selectedAltitude
        syncVelocity()
    }

    /// The upstream replacement solver copies the active pose and controls,
    /// then rebuilds its cruise propulsion and resets transient lateral controls.
    public func reattached(_ next:FixedWingTuning,ground:Double?=nil,preserveRPM:Bool=true)->Self {
        var candidate=self
        candidate.tuning=next
        let track=velocity.x != 0 || velocity.z != 0 ? atan2(-velocity.x,-velocity.z):yaw
        candidate.lateral.reset(trackYaw:track,bankRight:bank)
        candidate.engine=Propulsion(cruise:next.propulsion)
        if preserveRPM {candidate.engine.carryRPM(engine.rpm)}
        if let ground,ground.isFinite {candidate.groundHeight=max(0,ground)}
        candidate.loadFactor=Propulsion.bankLoadFactor(bank)
        candidate.syncVelocity()
        return candidate
    }

    /// The upstream active actor translates without changing kinematics and
    /// leaves a scenic tour for heading hold in the new local world.
    public mutating func shiftOrigin(_ shift:TerrainOriginRebase) {shiftOrigin(by:shift.origin)}

    public mutating func shiftOrigin(by offset:SIMD2<Double>) {
        if route != nil {heading=lateral.trackYaw;route=nil}
        position-=SIMD3(offset.x,0,offset.y)
    }

    /// A fresh scenic departure starts at the regional minimum safe altitude, not below it.
    public static func departure(tuning:FixedWingTuning, point:SIMD2<Double>, yaw:Double,
                                 altitude:Double, waypoints:[ScenicRoute.Waypoint],
                                 elevation:(SIMD2<Double>)->Double,
                                 regionalMax:@escaping (SIMD2<Double>,Double)->Double?) -> FixedWing {
        var flight=FixedWing(tuning:tuning,position:SIMD3(point.x,0,point.y),yaw:yaw,altitude:altitude)
        flight.groundHeight=max(0,elevation(point))
        flight.refreshAltitude { x,z,heading in
            TerrainLookahead.peak(at:SIMD2(x,z),yaw:heading,elevation:elevation,regionalMax:regionalMax)
        }
        flight.position.y=flight.effectiveAltitude
        if !waypoints.isEmpty { flight.setRoute(waypoints,startIndex:0) }
        return flight
    }

    public mutating func setAutopilot(_ enabled: Bool) {
        if enabled && !autopilot {
            if route != nil { route?.selectNearest(position:SIMD2(position.x,position.z),yaw:lateral.trackYaw) }
            else { heading = lateral.trackYaw }
        }
        autopilot = enabled
    }
    public mutating func setRoute(_ waypoints: [ScenicRoute.Waypoint], startIndex: Int? = nil) {
        route = ScenicRoute(waypoints:waypoints,at:SIMD2(position.x,position.z),yaw:lateral.trackYaw,startIndex:startIndex)
        if route == nil { heading = lateral.trackYaw }
    }
    public mutating func setFlaps(_ amount: Double) {
        let value = Self.clamp(amount, 0, 1)
        if abs(flapsTarget - value) >= 0.001 { flapsTarget = value }
    }
    public mutating func selectAltitude(_ altitude: Double) {
        selectedAltitude = Altitude.target(selected: altitude, terrainPeak: 0).selected
    }

    /// Ground and surrounding peak are world-provider hooks in metres.
    public mutating func step(_ input: FlightStep, ground: (Double, Double) -> Double,
                              surroundingPeak: (Double, Double, Double) -> Double) {
        let dt = Atmosphere.flightTimeStep(input.dt), time = input.elapsed, rad = Double.pi / 180
        if dt <= 0 {
            groundHeight = max(0,ground(position.x,position.z))
            loadFactor = Propulsion.bankLoadFactor(lateral.bankRight)
            refreshAltitude(surroundingPeak); syncVelocity(); return
        }
        if input.roll != 0 || input.rudder != 0 || input.level { setAutopilot(false) }
        flapsActual = Self.damp(flapsActual, flapsTarget, 2.8, dt)
        let baseLoad = engine.step(tuning.propulsion, dt: dt, autopilot: autopilot,
            throttleAxis: input.throttle, flapsActual: flapsActual,
            bankRight: lateral.bankRight, verticalSpeed: velocity.y)
        let turbulence = (input.weather.turbulenceScale + input.inCloud * 0.58) * tuning.turbulence
        let bankLimit = 24 * rad
        let nextBank: Double?
        if autopilot {
            let target = route?.desiredYaw(position:SIMD2(position.x,position.z),speed:engine.speedMps) ?? heading
            nextBank = Self.clamp(-Self.wrap(target - lateral.trackYaw) * 0.85, -bankLimit, bankLimit)
        } else { nextBank = nil }
        let track = lateral.step(dt: dt, speedMps: engine.speedMps, rollAxis: input.roll,
            rudderAxis: input.rudder, gust: Atmosphere.turbulence(seconds: time * 0.85, phase: 0.7) * 1.05 * rad * turbulence,
            autopilotBank: nextBank, tuning: tuning.lateral, responseScale: input.responseScale,
            autoLevel: input.autoLevel, level: input.level)
        position.x -= sin(track) * engine.speedMps * dt
        position.z -= cos(track) * engine.speedMps * dt

        groundHeight = max(0, ground(position.x, position.z))
        loadFactor = baseLoad
        let floor = groundHeight + 65
        refreshAltitude(surroundingPeak)
        let heave = Atmosphere.turbulence(seconds: time * 0.55, phase: 2.9) * (0.35 + turbulence * 0.65)
        let desired = Altitude.targetVerticalSpeed(current: position.y, target: effectiveAltitude, heave: heave)
        velocity.y = Self.damp(velocity.y, desired, 1.65, dt)
        position.y += velocity.y * dt
        if position.y < floor { position.y = floor; velocity.y = max(0, velocity.y) }
        let desiredPitch = tuning.pitch.pitch(vertical: velocity.y, speed: engine.speedMps)
        let gust = Atmosphere.turbulence(seconds: time * 0.92, phase: 3.1) * 0.85 * rad * turbulence
        pitch = Self.damp(pitch, Self.clamp(desiredPitch + gust, -8.5 * rad, 10.5 * rad), 3.6, dt)
        elevator = Self.damp(elevator, Self.clamp(desiredPitch * 2.6 + gust * 3.8 + (baseLoad - 1) * 0.45, -1, 1), 7.5, dt)
        let gustLoad = Atmosphere.turbulence(seconds: time * 2.3, phase: 5.4) * 0.065 * turbulence
        load = Self.damp(load, baseLoad + gustLoad, 6, dt)
        syncVelocity()
    }

    private mutating func refreshAltitude(_ peak: (Double, Double, Double) -> Double) {
        let h = peak(position.x, position.z, lateral.trackYaw)
        let target=Altitude.target(selected:selectedAltitude,terrainPeak:h)
        msaFloor=target.floor
        effectiveAltitude = max(target.effective,
                                h.isFinite ? h + 220 : 0)
    }
    private mutating func syncVelocity() {
        velocity.x = -sin(lateral.trackYaw) * engine.speedMps
        velocity.z = -cos(lateral.trackYaw) * engine.speedMps
    }
    private static func damp(_ a: Double, _ b: Double, _ lambda: Double, _ dt: Double) -> Double {
        a + (b - a) * (1 - exp(-lambda * dt))
    }
    private static func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, v)) }
    private static func wrap(_ angle: Double) -> Double {
        let r = angle.truncatingRemainder(dividingBy: 2 * .pi)
        return r > .pi ? r - 2 * .pi : (r < -.pi ? r + 2 * .pi : r)
    }
}

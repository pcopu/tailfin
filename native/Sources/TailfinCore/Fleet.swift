// Native representation of Felix Yang's MIT-licensed src/config/flight-profiles.ts.
public enum Fleet {
    public static let lightCruise = FixedWingTuning(
        propulsion: .init(clean: .init(min:165,cruise:213,max:240),
            fullFlaps: .init(min:143,cruise:181,max:202),
            rpm: .init(initial:2500,minimum:1820,maximum:2700,base:1980,
                       throttleGain:540,climbGain:1050,speedGain:0.35),
            idle:0.32,throttleRange:0.64,speedResponse:0.95),
        lateral: .init(rate:22,acceleration:88,bank:30,pedal:2.5,autopilot:7,
                       ramp:0.52,gain:3.2,lag:0.068),
        pitch: .curve(climbDegrees:8.5,descentDegrees:6.2,exponent:0.55),
        turbulence:1
    )

    public static let heavyCruise = FixedWingTuning(
        propulsion: .init(clean: .init(min:295,cruise:488,max:522),
            fullFlaps: .init(min:235,cruise:295,max:310),
            rpm: .init(initial:2500,minimum:708,maximum:2518,base:708,
                       throttleGain:1810,climbGain:0,speedGain:0),
            idle:0.24,throttleRange:0.76,speedResponse:0.083,trim:0.886,flapLimited:true),
        lateral: .init(rate:10.5,acceleration:32,bank:25,pedal:1.2,autopilot:4.5,
                       ramp:0.7,gain:2.25,lag:0.094),
        pitch: .path(trim:0.024),
        turbulence:0.48
    )
}

public enum FlightAirframe: String, CaseIterable, Codable, Sendable {
    case light, heavy

    public var tuning: FixedWingTuning {
        switch self { case .light: Fleet.lightCruise; case .heavy: Fleet.heavyCruise }
    }
    public var cockpitPitchDegrees: Double { self == .light ? -4.5 : -13 }
    public var cockpitFOV: Float { self == .light ? 60 : 66 }
}

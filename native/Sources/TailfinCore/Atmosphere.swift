// Swift port of Felix Yang's MIT-licensed src/simulation/flight-atmosphere.ts.
import Foundation

public enum Weather: String, CaseIterable, Sendable {
    case skyClear = "sky-clear"
    case clearAlpine = "clear-alpine"
    case goldenCumulus = "golden-cumulus"
    case overcastRain = "overcast-rain"
    case thunderstorm
    case imcStorm = "imc-storm"

    public var turbulenceScale: Double {
        switch self {
        case .skyClear: 0.08
        case .clearAlpine: 0.16
        case .goldenCumulus: 0.32
        case .overcastRain: 0.68
        case .thunderstorm: 1.18
        case .imcStorm: 1.52
        }
    }
}

public enum Atmosphere {
    public static func flightTimeStep(_ seconds: Double) -> Double {
        seconds.isFinite ? min(0.2, max(0, seconds)) : 0
    }

    public static func turbulence(seconds t: Double, phase: Double) -> Double {
        sin(t * 1.13 + phase) * 0.46
        + sin(t * 2.47 + phase * 1.71) * 0.31
        + sin(t * 4.91 + phase * 2.39) * 0.16
        + sin(t * 9.17 + phase * 0.63) * 0.07
    }

    public static func climbThrottleOffset(_ speed: Double) -> Double {
        if speed >= 0 { return 0.12 * min(1, max(0, speed / 240)) }
        return -0.15 * min(1, max(0, -speed / 220))
    }
}

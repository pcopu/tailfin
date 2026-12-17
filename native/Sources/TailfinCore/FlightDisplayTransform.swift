// Exposure policy from Felix Yang's MIT Tailfin atmosphere-rig.ts.
import Foundation

public enum FlightDisplayTransform: String, Codable, Sendable {
    case nativeLinear = "native-linear"
    case originalBrowser = "original-browser"

    /// Ordinary original-color rendering must have the source cloud field and
    /// a chart-bound geo phase, not a body density, literal zero, or fallback.
    public static func admitsLive(output:Bool,bloom:Bool,hdr:Bool,originalClouds:Bool,
                                  localPair:Bool,geographicWeather:Bool,mapzenPhase:Bool=false,
                                  polarPhase:Bool=false,alpinePhase:Bool=false)->Bool {
        (!bloom || output) && (!output || (hdr && originalClouds &&
            (localPair || mapzenPhase || polarPhase || alpinePhase) && geographicWeather))
    }

    /// localCloud is the settled, camera-local density, not aircraft density or render alpha.
    public func exposure(sunElevation: Double, cameraInCloud: Double, skyCover: Double, cockpit: Bool) -> Double? {
        guard self == .originalBrowser, sunElevation.isFinite, (0...1).contains(cameraInCloud),
              (0...1).contains(skyCover) else {return nil}
        func ramp(_ a: Double, _ b: Double) -> Double {
            let t = min(1, max(0, (sunElevation-a)/(b-a)))
            return t*t*(3-2*t)
        }
        return (cockpit ? 1.15 : 1) * (1+0.68*(1-ramp(-11,4)))
            * (1+0.2*cameraInCloud+0.27*skyCover*ramp(-5,11))
    }
}

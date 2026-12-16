// A350 exterior light targets from Felix Yang's MIT Tailfin atmosphere-rig.ts.
import Foundation

/// Scene-level inputs for the original A350 exterior material. The caller
/// supplies the same-frame cloud probe; a missing volume is open sky, not a fake cube.
public struct AirbusExteriorLighting: Sendable {
    public let keyDirection,key,sky,ground: SIMD3<Double>
    public let environment: Double

    public init(_ palette: SkyLighting, elevation: Double, sun: SIMD3<Double>,
                sunVisibility: Double, transmission: Double, localCloud: Double) {
        let cloud = min(1,max(0,localCloud)), t = min(1,max(0,transmission))
        let direct = min(t,1-cloud*0.88)
        let u = min(1,max(0,(elevation+11)/7)), moon = 1-u*u*(3-2*u)
        keyDirection = AircraftEnvironment.lightDirection(elevation:elevation,sun:sun)
        key = moon > 0 ? SIMD3(0.52,0.68,1)*(0.41*moon*sunVisibility*direct)
                       : palette.sun*(palette.sunIntensity*direct)
        let hemi = palette.hemiIntensity+(2.65-palette.hemiIntensity)*cloud
        sky = (palette.mid+(palette.cloudTop-palette.mid)*cloud)*hemi
        ground = (palette.ground+(palette.cloudTop-palette.ground)*(cloud*0.56))*hemi
        environment = AircraftEnvironment.intensity(transmission:t,localInCloud:cloud)
    }
}

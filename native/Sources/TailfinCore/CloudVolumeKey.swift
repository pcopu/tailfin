// Separate the source-directed cloud volume light from the geometric solar sky.
import Foundation

public struct CloudVolumeKey: Equatable, Sendable {
    public let direction,color:SIMD3<Double>
    public let moonlight:Double

    /// Felix Yang's MIT atmosphere-rig.ts and celestial.ts. Daytime
    /// deliberately returns nil so original daytime input bytes still use
    /// their old solar fields. Nonfinite or astronomically invalid input
    /// is admitted nowhere.
    public static func originalNight(elevation:Double)->Self? {
        guard elevation.isFinite,(-90..<(-4)).contains(elevation) else {return nil}
        let t=min(1,max(0,(elevation+11)/7))
        let moonlight=1-t*t*(3-2*t)
        guard moonlight>0 else {return nil}
        let direction=AircraftEnvironment.lightDirection(elevation:elevation,sun:.zero)
        return .init(direction:direction,color:SIMD3(0.006,0.0115,0.021)*moonlight,moonlight:moonlight)
    }

    public static func admits(hdr:Bool,originalClouds:Bool,frozen:Bool,sharedPreviewCache:Bool)->Bool {
        hdr && originalClouds && !frozen && !sharedPreviewCache
    }
}

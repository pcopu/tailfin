import Foundation
import TailfinCore

/// Select the already-portable source lunar key only for an admitted
/// strict flight cloud volume with no other consumers of its light cache.
enum StrictRenderLunarKey {
    static func select(renderer:OfflineFlightLibrary.Renderer,hdr:Bool,originalClouds:Bool,cloudy:Bool,
                       preview:Bool,sharedCache:Bool,chart:GeoAnchor?,origin:SIMD2<Double>,
                       phase:StrictRenderCloudPhase.CameraPhase?,wind:SIMD2<Double>,hero:SIMD2<Double>,
                       solar:SIMD2<Double>)->CloudVolumeKey? {
        guard renderer == .strictHDR,cloudy,!preview,
              CloudVolumeKey.admits(hdr:hdr,originalClouds:originalClouds,frozen:preview,
                                   sharedPreviewCache:sharedCache),
              let chart,let phase,phase.chart==chart,phase.origin==origin,
              phase.sample.wind==wind,phase.sample.hero==hero,solar.y.isFinite
        else {return nil}
        return CloudVolumeKey.originalNight(elevation:solar.x)
    }
}

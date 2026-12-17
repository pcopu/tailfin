import Foundation
import TailfinCore

/// Select the already-portable source lunar key only for an admitted
/// strict flight cloud volume with no other consumers of its light cache.
enum StrictRenderLunarKey {
    /// Exact words the existing raw shader uses to decline the shaft pass.
    /// A possible shaft must stay on the old solar key, including rain at night.
    struct ShaftWords {
        let sunY,rainColumn,imc:Float
        var excludesShafts:Bool {
            guard (-1...1).contains(sunY),(0...1).contains(rainColumn),(0...1).contains(imc) else {return false}
            return imc>=0.05 || (sunY<=(-0.07) && rainColumn<=0)
        }
    }
    static func select(renderer:OfflineFlightLibrary.Renderer,hdr:Bool,originalClouds:Bool,cloudy:Bool,
                       preview:Bool,sharedCache:Bool,chart:GeoAnchor?,origin:SIMD2<Double>,
                       phase:StrictRenderCloudPhase.CameraPhase?,wind:SIMD2<Double>,hero:SIMD2<Double>,
                       solar:SIMD2<Double>,shaftWords:()->ShaftWords)->CloudVolumeKey? {
        guard renderer == .strictHDR,cloudy,!preview,
              CloudVolumeKey.admits(hdr:hdr,originalClouds:originalClouds,frozen:preview,
                                   sharedPreviewCache:sharedCache),
              let chart,let phase,phase.chart==chart,phase.origin==origin,
              phase.sample.wind==wind,phase.sample.hero==hero,solar.y.isFinite,
              let original=CloudVolumeKey.originalNight(elevation:solar.x)
        else {return nil}
        let words=shaftWords()
        guard words.sunY==Float(Daylight.direction(for:solar).y),words.excludesShafts else {return nil}
        return original
    }
}

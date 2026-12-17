// Native reference weather translation for a successful local reframe. Original:
// src/atmosphere/atmosphere-system.ts and src/app/scene-director.ts (MIT).
import Foundation

public struct LiveCloudCoordinates: Sendable {
    public enum Arrival: String, Encodable, Sendable {
        case geographicOnly
        case restoredWeather
    }
    public let seed:CloudLaunchPhase
    public let arrival:Arrival
    public let localAtReset,renderOriginAtReset:SIMD2<Double>
    private var normalizedWind:SIMD2<Double>

    public init?(location:SIMD2<Double>,local:SIMD2<Double>,renderOrigin:SIMD2<Double>,weatherWind:SIMD2<Double>,
                 arrival:Arrival,preserveSourceChart:Bool=false) {
        guard local.x.isFinite,local.y.isFinite,renderOrigin.x.isFinite,renderOrigin.y.isFinite,
              let seed=CloudLaunchPhase.originalFlyby(latitude:location.x,longitude:location.y,
                                                      aircraft:preserveSourceChart ? local:.zero,
                                                      windMetresPerSecond:weatherWind)
        else {return nil}
        self.seed=seed
        self.arrival=arrival
        // A factory launch preserves the original nonzero aircraft point
        // in its native chart. Only relocated Flyby views recenter clouds.
        localAtReset=preserveSourceChart ? .zero:local
        renderOriginAtReset=renderOrigin
        let initial=arrival == .restoredWeather ? seed.wind:seed.geographic
        normalizedWind=initial/seed.weatherTextureSpan
    }

    /// Mapzen supplies elevation only. Its admitted chart is enough for
    /// cloud placement; it never implies the presence of color or vectors.
    public static func mapzenOrigin(anchor:GeoAnchor,local:SIMD2<Double>,boundary:TerrainStream.PolarBoundary)->SIMD2<Double>? {
        boundary == .originalBrowserContinuation ? anchor.originalPolarContinuation(at:local):anchor.coordinates(at:local)
    }

    public static func admitsMapzen(hdr:Bool,sourceClouds:Bool,measuredStream:Bool,otherScene:Bool)->Bool {
        hdr && sourceClouds && measuredStream && !otherScene
    }

    public var hero:SIMD2<Double> {seed.hero}

    public mutating func advance(seconds:Double,wind:SIMD2<Double>) {
        guard seconds.isFinite,wind.x.isFinite,wind.y.isFinite else {return}
        let dt=min(max(seconds,0),0.1)
        let next=normalizedWind+(wind*dt)*(1/seed.weatherTextureSpan)
        guard next.x.isFinite,next.y.isFinite else {return}
        normalizedWind=next
    }

    /// Source setWeather settles contributions at the new wind without
    /// advancing the aircraft or the preview playback clock.
    @discardableResult public mutating func settle(wind:SIMD2<Double>,
                                                    observingRenderOrigin:SIMD2<Double>?=nil)->[SIMD2<Double>] {
        var samples=[SIMD2<Double>]()
        for _ in 0..<seed.settleSteps {
            advance(seconds:seed.requestedStep,wind:wind)
            if let origin=observingRenderOrigin,let sample=offset(renderOrigin:origin) {samples.append(sample)}
        }
        return samples
    }

    /// Read the same six phases without advancing the already-settled field.
    public func arrivalSamples(wind:SIMD2<Double>,renderOrigin:SIMD2<Double>)->[SIMD2<Double>] {
        guard arrival == .restoredWeather else {return []}
        var initial=self
        initial.normalizedWind=seed.geographic/seed.weatherTextureSpan
        return initial.settle(wind:wind,observingRenderOrigin:renderOrigin)
    }

    // The original destination resets the plane to chart local zero. Here
    // a held coverage window may preserve its nonzero native local point,
    // so subtract that point in cloud-space only. Terrain/ocean coordinates
    // are untouched. Future frame shifts preserve the translated weather.
    public func offset(renderOrigin:SIMD2<Double>)->SIMD2<Double>? {
        guard renderOrigin.x.isFinite,renderOrigin.y.isFinite else {return nil}
        let offset=normalizedWind*seed.weatherTextureSpan-localAtReset+(renderOrigin-renderOriginAtReset)
        return offset.x.isFinite && offset.y.isFinite ? offset:nil
    }
}

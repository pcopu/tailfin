#if os(macOS)
import simd
import TailfinCore

extension CloudRenderGraph {
    struct Conditions {
        var weather:Weather
        var daylight:Daylight
        var solarOverride:SIMD2<Double>? = nil
        var coverage:Double
        var visible:Bool
        var cockpit:Bool
        var weatherEffects:Bool
        var inCloud:Double
        var wind:SIMD2<Double>
        var flashPosition,flashAxis,portPosition,starboardPosition:SIMD3<Double>
        var lightning,strobe,wingLights:Double
        var styleOverride:WeatherStyle?=nil
        var cockpitWispsForward:SIMD3<Float>?=nil
        var sourceVolumeKey=false
        var style:WeatherStyle {styleOverride ?? weather.style}
    }

    // The existing fourth axis word is reserved and zero in prior producers.
    // Refuse the isolated strict cue if the concrete Swift/Metal ABI differs.
    static let strictCloudScatterLayout =
        MemoryLayout<SIMD4<Float>>.stride==16 && MemoryLayout<SIMD4<Float>>.alignment==16 &&
        MemoryLayout<Raw>.stride==496 && MemoryLayout<Raw>.alignment==16 &&
        MemoryLayout<Raw>.offset(of:\Raw.history)==176 && MemoryLayout<Raw>.offset(of:\Raw.flashAxis)==320 &&
        MemoryLayout<Raw>.offset(of:\Raw.inverseProjection)==336 &&
        MemoryLayout<Resolve>.stride==272 && MemoryLayout<Resolve>.alignment==16 &&
        MemoryLayout<Resolve>.offset(of:\Resolve.windAndEffects)==48

    static func uniforms(camera:NativeCloudCamera,conditions:Conditions,
                         caches:CloudNativeCaches.View,volumeKey:CloudVolumeKey?,
                         strictCloudScatter:Double?=nil)->(Raw,Resolve,FlightAtmosphere) {
        func vec(_ x:SIMD3<Double>,_ w:Double=0)->SIMD4<Float> {SIMD4(Float(x.x),Float(x.y),Float(x.z),Float(w))}
        func transform(_ t:CloudHistory.Transform)->simd_float4x4 {
            simd_float4x4(columns:(SIMD4<Float>(t.c0),SIMD4<Float>(t.c1),SIMD4<Float>(t.c2),SIMD4<Float>(t.c3)))
        }
        let c=conditions,s=c.style
        let scatter=strictCloudScatter.flatMap { (0...1).contains($0) && Float($0)>0 ? $0:nil }
        let solar=c.solarOverride ?? c.daylight.anglesDegrees
        let env=FlightAtmosphere(weather:c.weather,cloudsVisible:c.visible,weatherEffects:c.weatherEffects,
                                 cockpit:c.cockpit,rawCoverage:c.coverage,altitude:camera.eye.y,sunElevation:solar.x,styleOverride:c.styleOverride)
        let p=env.palette,sun=Daylight.direction(for:solar),inv=transform(camera.inverseProjection),world=transform(camera.world)
        let raw=Raw(camera:vec(camera.eye),rawSetup:.zero,
            weather:SIMD4(Float(s.cloudBase),Float(s.cloudTop),Float(c.wind.x),Float(c.wind.y)),
            optical:SIMD4(Float(env.density),Float(env.sigma),Float(s.overcastMix),Float(s.stormDarkening)),
            sun:vec(sun,env.skyCover),solarColor:vec(p.sun,s.aerialExtinction),baseAmbient:vec(p.cloudBase),
            topAmbient:vec(p.cloudTop),groundBounce:vec(p.ground),cacheNear:caches.nearPlacement,cacheFar:caches.farPlacement,
            history:SIMD4(0,Float(env.rain),Float(c.lightning),Float(env.imc)),midSky:vec(p.mid),
            horizon:vec(p.horizon,env.horizonDip),warmSky:vec(p.warm),zenithSky:vec(p.zenith),
            nearSpecial:SIMD4(Float(c.inCloud),Float(env.nearStart),Float(env.sunVisibility),Float(c.strobe)),
            portWing:vec(c.portPosition,c.wingLights),starboardWing:vec(c.starboardPosition),
            flash:vec(c.flashPosition),flashAxis:vec(c.flashAxis,scatter ?? 0),inverseProjection:inv,cameraWorld:world,
            volumeLightDirection:volumeKey.map {vec($0.direction,1)} ?? .zero,
            volumeLightColor:volumeKey.map {vec($0.color)} ?? .zero)
        let resolve=Resolve(rawAndResolvedSize:.zero,subpixelHistory:.zero,position:vec(camera.eye),
            windAndEffects:SIMD4(0,0,Float(scatter ?? c.lightning),Float(c.strobe)),atmosphere:SIMD4(Float(c.inCloud),0,0,0),
            inverseProjection:inv,cameraWorld:world,previousViewProjection:transform(camera.viewProjection))
        return (raw,resolve,env)
    }
}
#endif

import Foundation
import TailfinCore

@main struct StrictLunarFixture {
    struct Row:Encodable {
        let elevation:Double
        let direction,color:[Double]?
        let amplitude:Double?
    }
    struct Report:Encodable {
        let rows:[Row]
        let wiringCombinations,admitted,refusals,lightOnlyRefreshes,cacheFailures,busyControls:Int
        let shaftWordRows,weatherEffectRows,assemblyRefusals:Int
        let rendered=false
    }
    static func main()throws {
        let anchor=GeoAnchor(latitude:28.31,longitude:78.24)!
        let wrong=GeoAnchor(latitude:28.31,longitude:78.24,center:.init(1e-15,0))!
        let origin=SIMD2<Double>(4,-36),local=SIMD2<Double>(91,163)
        let preset=SIMD2<Double>(20,-14)
        var strict=StrictRenderCloudPhase()
        precondition(strict.install(anchor:anchor,installed:anchor,local:local,origin:origin,wind:preset,arrival:.restoredWeather))
        let installed=strict.cameraPhase(chart:anchor,origin:origin)!
        let goodWind=installed.sample.wind,goodHero=installed.sample.hero
        func words(_ solar:SIMD2<Double>,weather:Weather,visible:Bool,effects:Bool)->StrictRenderLunarKey.ShaftWords {
            let env=FlightAtmosphere(weather:weather,cloudsVisible:visible,weatherEffects:effects,cockpit:false,
                rawCoverage:0.51,altitude:5100,sunElevation:solar.x)
            return .init(sunY:Float(Daylight.direction(for:solar).y),rainColumn:Float(env.rain),imc:Float(env.imc))
        }
        func key(_ elevation:Double,renderer:OfflineFlightLibrary.Renderer = .strictHDR,hdr:Bool=true,
                 original:Bool=true,visible:Bool=true,preview:Bool=false,shared:Bool=false,
                 chart:GeoAnchor?=nil,reportedOrigin:SIMD2<Double>?=nil,phase:StrictRenderCloudPhase.CameraPhase?=nil,
                 includePhase:Bool=true,wind:SIMD2<Double>?=nil,hero:SIMD2<Double>?=nil,
                 azimuth:Double=335,weather:Weather = .goldenCumulus,effects:Bool=true,
                 forgedSolarY:Float?=nil)->CloudVolumeKey? {
            let solar=SIMD2(elevation,azimuth)
            return StrictRenderLunarKey.select(renderer:renderer,hdr:hdr,originalClouds:original,cloudy:visible,
                preview:preview,sharedCache:shared,chart:chart ?? anchor,origin:reportedOrigin ?? origin,
                phase:includePhase ? (phase ?? installed):nil,wind:wind ?? goodWind,hero:hero ?? goodHero,
                solar:solar) {
                let actual=words(solar,weather:weather,visible:visible,effects:effects)
                return forgedSolarY.map {.init(sunY:$0,rainColumn:actual.rainColumn,imc:actual.imc)} ?? actual
            }
        }
        var admitted=0,refusals=0
        for bits in 0..<256 {
            let value=key(-12,renderer:bits&1 != 0 ? .strictHDR:.legacy,hdr:bits&2 != 0,
                         original:bits&4 != 0,visible:bits&8 != 0,preview:bits&16 != 0,
                         shared:bits&32 != 0,chart:bits&64 != 0 ? anchor:wrong,includePhase:bits&128 != 0)
            precondition((value != nil)==(bits==207))
            if value != nil {admitted+=1}
        }
        func refused(_ x:CloudVolumeKey?) {
            precondition(x==nil);refusals+=1
        }
        refused(StrictRenderLunarKey.select(renderer:.strictHDR,hdr:true,originalClouds:true,cloudy:true,
            preview:false,sharedCache:false,chart:nil,origin:origin,phase:installed,wind:goodWind,hero:goodHero,solar:.init(-12,335)) {
                words(.init(-12,335),weather:.goldenCumulus,visible:true,effects:true)
            })
        refused(key(-12,reportedOrigin:.zero))
        refused(key(-12,wind:goodWind+SIMD2(1e-5,0)))
        refused(key(-12,hero:goodHero+SIMD2(0,1e-5)))
        refused(key(-12,azimuth:.infinity))
        refused(key(-91));refused(key(Double.nan));refused(key(91));refused(key(-4));refused(key(14))
        // A proposed origin change holds without modifying the key source.
        precondition(strict.advance(chart:wrong,origin:origin,seconds:0.1,wind:preset) == .hold)
        refused(key(-12,includePhase:false))
        precondition(strict.cameraPhase(chart:anchor,origin:origin)==installed)
        precondition(key(-12) != nil)
        let sunGate:Float = -0.07,imcGate:Float = 0.05
        let suns:[Float]=[sunGate.nextDown,sunGate,sunGate.nextUp,-1,1,.nan,.infinity,-1.001]
        let rains:[Float]=[0,-0,.leastNonzeroMagnitude,0.74,1,-0.001,1.001,.nan]
        let imcs:[Float]=[0,imcGate.nextDown,imcGate,imcGate.nextUp,1,-0.001,1.001,.infinity]
        var shaftRows=0,weatherRows=0
        for sun in suns {for rain in rains {for imc in imcs {
            let hasUnprovedWords = !(-1...1).contains(sun) || !(0...1).contains(rain) || !(0...1).contains(imc)
            let couldEncode = imc<imcGate && (sun>sunGate || rain>0)
            precondition(StrictRenderLunarKey.ShaftWords(sunY:sun,rainColumn:rain,imc:imc).excludesShafts == !(hasUnprovedWords || couldEncode))
            shaftRows+=1
        }}}
        for wx in Weather.allCases {for visible in [false,true] {for effects in [false,true] {
            for elevation in [-12.0,-8,-4.02,-4.01,-4] {
                let actual=words(.init(elevation,335),weather:wx,visible:visible,effects:effects)
                let active=visible && wx != .skyClear
                precondition(actual.rainColumn == (active && effects ? Float(wx.style.rainIntensity):0))
                precondition(actual.imc == (active ? Float(wx.style.imcCoreStrength):0))
                let possible=actual.imc<imcGate && (actual.sunY>sunGate || actual.rainColumn>0)
                precondition((key(elevation,visible:active,weather:wx,effects:effects) != nil) == (active && elevation < -4 && !possible))
                weatherRows+=1
            }
        }}}
        precondition(key(-8,weather:.overcastRain)==nil)
        precondition(key(-8,weather:.thunderstorm)==nil)
        precondition(key(-8,weather:.overcastRain,effects:false) != nil)
        precondition(key(-8,weather:.imcStorm) != nil)
        precondition(key(-4.01)==nil && key(-4.02) != nil)
        let forged=[key(-4.01,forgedSolarY:Float(-0.08)),key(-8,forgedSolarY:-0.98),key(-8,forgedSolarY:.nan)]
        precondition(forged.allSatisfy {$0==nil})
        let elevations=[-90.0,-38,-14,-12,-11,-10,-8,-5,-4.001,-4.0000001,-4,-3.999,0,9,14,65,90]
        func array(_ v:SIMD3<Double>)->[Double] {[v.x,v.y,v.z]}
        let rows=elevations.map {el in
            let k=key(el)
            return Row(elevation:el,direction:k.map {array($0.direction)},color:k.map {array($0.color)},amplitude:k?.moonlight)
        }
        var cache=CloudCacheSchedule(),light=0,broken=0,busy=0
        let shape=CloudCacheSchedule.Shape(base:2800,top:8400,coverage:0.71,overcast:0.02,storm:0,clearance:0.28,imc:0,hero:goodHero)
        let focus=SIMD2<Double>(15,55),sigma=0.0235
        func at(_ el:Double)->SIMD3<Double>{
            key(el)?.direction ?? Daylight.direction(for:SIMD2(el,335))
        }
        let first=cache.begin(focus:focus,shape:shape,light:at(-4),sigma:sigma)!
        precondition(first.near.field && first.far.field && first.near.light && first.far.light)
        precondition(cache.begin(focus:focus,shape:shape,light:at(-8),sigma:sigma)==nil);busy+=1
        precondition(cache.finish(serial:first.serial,succeeded:true))
        precondition(cache.begin(focus:focus,shape:shape,light:at(-4.001),sigma:sigma)==nil)
        let enter=cache.begin(focus:focus,shape:shape,light:at(-4.02),sigma:sigma)!
        precondition(!enter.near.field && !enter.far.field && enter.near.light && enter.far.light);light+=1
        precondition(cache.finish(serial:enter.serial,succeeded:true))
        // Same direction, different radiance; neither light cache needs rebake.
        precondition(key(-12)?.color != key(-8)?.color && at(-8)==at(-12))
        precondition(cache.begin(focus:focus,shape:shape,light:at(-12),sigma:sigma)==nil);busy+=1
        let exit=cache.begin(focus:focus,shape:shape,light:at(-4),sigma:sigma)!
        precondition(!exit.near.field && !exit.far.field && exit.near.light && exit.far.light);light+=1
        precondition(!cache.finish(serial:exit.serial,succeeded:false));broken+=1
        let retry=cache.begin(focus:focus,shape:shape,light:at(-4),sigma:sigma)!
        precondition(retry.near.field && retry.far.field && retry.near.light && retry.far.light)
        precondition(cache.finish(serial:retry.serial,succeeded:true))
        let secondEntry=cache.begin(focus:focus,shape:shape,light:at(-8),sigma:sigma)!
        precondition(!secondEntry.near.field && !secondEntry.far.field && secondEntry.near.light && secondEntry.far.light);light+=1
        precondition(cache.finish(serial:secondEntry.serial,succeeded:true))
        let wetSolar=Daylight.direction(for:.init(-8,335))
        let wet=cache.begin(focus:focus,shape:shape,light:key(-8,weather:.overcastRain)?.direction ?? wetSolar,sigma:sigma)!
        precondition(!wet.near.field && !wet.far.field && wet.near.light && wet.far.light);light+=1
        precondition(cache.finish(serial:wet.serial,succeeded:true))
        let out=Report(rows:rows,wiringCombinations:256,admitted:admitted,refusals:refusals,
                       lightOnlyRefreshes:light,cacheFailures:broken,busyControls:busy,
                       shaftWordRows:shaftRows,weatherEffectRows:weatherRows,assemblyRefusals:forged.count)
        FileHandle.standardOutput.write(try JSONEncoder().encode(out))
    }
}

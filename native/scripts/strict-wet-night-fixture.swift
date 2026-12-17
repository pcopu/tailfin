import Foundation
import TailfinCore

@main enum StrictWetNightFixture {
    final class Owner {}
    static func main() {
        typealias Key=StrictWetNightCloudKey
        let owners=(0..<8).map {_ in Owner()},ids=owners.map(ObjectIdentifier.init)
        let chart=GeoAnchor(latitude:12.5,longitude:30.5)!,other=GeoAnchor(latitude:12.6,longitude:30.5)!
        let origin=SIMD2(2.0,5.0),cue=StrictRenderCloudColumn.Cue(weather:.overcastRain,coverage:0.51)
        var state=StrictRenderCloudPhase()
        precondition(state.install(anchor:chart,installed:chart,local:.zero,origin:origin,
                                   wind:SIMD2(30,-20),arrival:.restoredWeather,column:cue))
        let phase=state.cameraPhase(chart:chart,origin:origin)!,wind=phase.sample.wind,hero=phase.sample.hero
        let goodSolar=SIMD2(-8.0,238),badSolar=SIMD2(-4.01,238)
        func view(x:Double=500,alt:Double=6500,lens:SIMD2<Double> = SIMD2(1,1.6),near:Double=0.08)->NativeCloudCamera {
            .init(eye:SIMD3(x,alt,800),right:SIMD3(1,0,0),up:SIMD3(0,1,0),forward:SIMD3(0,0,-1),
                  lens:lens,near:near)
        }
        func request(_ camera:NativeCloudCamera,solar:SIMD2<Double>?=nil,anchor:GeoAnchor?=nil,held:Bool=false,
                     cloudWind:SIMD2<Double>?=nil,cloudHero:SIMD2<Double>?=nil,seconds:Double=27)->Key.Request? {
            .init(command:ids[0],drawable:ids[1],camera:camera,solar:solar ?? goodSolar,phase:held ? nil:phase,
                chart:anchor ?? chart,origin:origin,wind:cloudWind ?? wind,hero:cloudHero ?? hero,elapsed:seconds)
        }
        func atmosphere(_ elevation:Double,_ alt:Double,weather:Weather = .overcastRain,visible:Bool=true,fx:Bool=true)->FlightAtmosphere {
            .init(weather:weather,cloudsVisible:visible,weatherEffects:fx,cockpit:false,rawCoverage:0.51,
                  altitude:alt,sunElevation:elevation)
        }
        let camera=view(),good=request(camera)!,amb=atmosphere(-8,6500)
        func admits(_ item:Key.Request,camera movedCamera:NativeCloudCamera?=nil,solar:SIMD2<Double>?=nil,
                    command:ObjectIdentifier?=nil,drawable:ObjectIdentifier?=nil,cloudWind:SIMD2<Double>?=nil,
                    cloudHero:SIMD2<Double>?=nil,seconds:Double=27,weather:Weather = .overcastRain,
                    style:Bool=false,fx:Bool=true,actual:FlightAtmosphere?=nil)->Bool {
            item.admits(command:command ?? ids[0],drawable:drawable ?? ids[1],camera:movedCamera ?? item.camera.value,
                solar:solar ?? item.solar,wind:cloudWind ?? wind,hero:cloudHero ?? hero,elapsed:seconds,
                weather:weather,overrideStyle:style,effects:fx,env:actual ?? amb)
        }
        precondition(admits(good) && good.key==CloudVolumeKey.originalNight(elevation:-8))
        precondition(request(view(x:16_777_216,lens:SIMD2(1.0/65_536,65_536),near:55)) != nil)
        let brightCamera=view(alt:14000),bright=request(brightCamera,solar:badSolar)!
        precondition(!admits(bright,actual:atmosphere(-4.01,14000)))
        precondition(Key.blackAmber(SIMD3<Float>(amb.palette.sun)))
        var refusals=0
        let rejected=[
            request(view(x:Double(Float(16_777_216).nextUp))),request(view(x:.infinity)),request(view(alt:.nan)),
            request(view(lens:SIMD2(Double.leastNonzeroMagnitude,1))),request(view(lens:SIMD2(1,65_537))),
            request(view(near:0.12)),request(camera,solar:SIMD2(-12.001,238)),request(camera,solar:SIMD2(-4,238)),
            request(camera,solar:SIMD2(-8,.infinity)),request(camera,anchor:other),request(camera,held:true),
            request(camera,cloudWind:wind+SIMD2(1,0)),request(camera,cloudHero:hero+SIMD2(0,1)),
            request(camera,seconds:-1),request(camera,seconds:.nan)
        ]
        precondition(rejected.allSatisfy {$0==nil});refusals+=rejected.count
        let misses=[
            admits(good,command:ids[6]),admits(good,drawable:ids[6]),admits(good,camera:view(x:501)),
            admits(good,solar:SIMD2(-9,238)),admits(good,cloudWind:wind+SIMD2(1,0)),
            admits(good,cloudHero:hero+SIMD2(0,1)),admits(good,seconds:27.01),admits(good,weather:.goldenCumulus),
            admits(good,weather:.thunderstorm),admits(good,style:true),admits(good,fx:false),
            admits(good,actual:atmosphere(-8,6500,visible:false)),admits(good,actual:atmosphere(-8,6500,fx:false)),
            admits(good,actual:atmosphere(-8,6500,weather:.imcStorm)),
        ]
        precondition(misses.allSatisfy {!$0});refusals+=misses.count
        let rejectedWords:[SIMD3<Float>]=[.init(-0.0,0,0),.init(.leastNonzeroMagnitude,0,0),
            .init(0,-Float.leastNonzeroMagnitude,0),.init(.nan,0,0),.init(0,.infinity,0),.init(0,0,-.infinity)]
        precondition(rejectedWords.allSatisfy {!Key.blackAmber($0)})
        precondition(Key.blackAmber(.zero))
        let textures=Array(ids[2...5])
        precondition(Key.ownsCacheTextures(ids:textures,compatible:[true,true,true,true]))
        let unowned=[Key.ownsCacheTextures(ids:[ids[2],ids[2],ids[4],ids[5]],compatible:[true,true,true,true]),
                     Key.ownsCacheTextures(ids:textures,compatible:[true,false,true,true]),
                     Key.ownsCacheTextures(ids:textures,compatible:[true,true,true]),
                     Key.ownsCacheTextures(ids:Array(textures.dropLast()),compatible:[true,true,true,true])]
        precondition(unowned.allSatisfy {!$0})
        var bandRows=0
        for i in 0..<32 {
            let n=i&1 != 0,f=i&2 != 0,k=i&4 != 0, np=i&8 != 0, fp=i&16 != 0
            let missingNear = !n && !(k && np),missingFar = !f && !(k && fp)
            precondition(Key.freshBands(nearWrite:n,farWrite:f,completedKey:k,nearPlacement:np,farPlacement:fp)
                         == (!missingNear && !missingFar))
            bandRows+=1
        }
        // The real prior consumer does not confuse a light-only refresh with
        // reusing a direction, or a failed command with completing that refresh.
        var scheduler=CloudCacheSchedule()
        let style=Weather.overcastRain.style
        let shape=CloudCacheSchedule.Shape(base:style.cloudBase,top:style.cloudTop,coverage:amb.coverage,
            overcast:style.overcastMix,storm:style.stormDarkening,clearance:amb.heroClearance,imc:amb.imc,hero:hero)
        let focus=SIMD2(camera.eye.x,camera.eye.z)+wind,sigma=amb.density*amb.sigma
        let solar=Daylight.direction(for:goodSolar)
        let old=scheduler.begin(focus:focus,shape:shape,light:solar,sigma:sigma)!
        precondition(scheduler.finish(serial:old.serial,succeeded:true))
        let switchLight=scheduler.begin(focus:focus,shape:shape,light:good.key.direction,sigma:sigma)!
        precondition(!switchLight.near.field && !switchLight.far.field && switchLight.near.light && switchLight.far.light)
        precondition(scheduler.begin(focus:focus,shape:shape,light:good.key.direction,sigma:sigma)==nil)
        precondition(!scheduler.finish(serial:switchLight.serial,succeeded:false))
        let retry=scheduler.begin(focus:focus,shape:shape,light:good.key.direction,sigma:sigma)!
        precondition(retry.near.field && retry.far.field && retry.near.light && retry.far.light)
        precondition(scheduler.finish(serial:retry.serial,succeeded:true))
        precondition(scheduler.begin(focus:focus,shape:shape,light:good.key.direction,sigma:sigma)==nil)
        withExtendedLifetime(owners) {}
        print("{\"refusals\":\(refusals),\"invalidWords\":\(rejectedWords.count),\"cacheRefusals\":\(unowned.count),\"bandRows\":\(bandRows),\"rendered\":false}")
    }
}

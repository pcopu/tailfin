import Foundation
import TailfinCore

@main struct StrictCloudStormFixture {
    typealias Cue=StrictCloudStormGlow
    final class Identity {}
    struct Row:Encodable {
        let elapsed:Double
        let position,velocity,center,axis:[Double]
        let intensity:Double
    }
    struct Run:Encodable {
        let weather:String
        let reduced:Bool
        let start:Double
        let rows:[Row]
        let refusals:Int
    }

    static func main()throws {
        let out=[run(.thunderstorm,false),run(.imcStorm,true),run(.thunderstorm,true)]
        FileHandle.standardOutput.write(try JSONEncoder().encode(out))
    }

    private static func run(_ weather:Weather,_ reduced:Bool)->Run {
        let world=GeoAnchor(latitude:0,longitude:0)!,different=GeoAnchor(latitude:0,longitude:0,center:.init(1,0))!
        let origin=SIMD2<Double>(7,-13),local=SIMD2<Double>(23,31)
        let ids=(0..<8).map {_ in Identity()}
        let command=ObjectIdentifier(ids[0]),drawable=ObjectIdentifier(ids[1])
        let otherCommand=ObjectIdentifier(ids[2]),otherDrawable=ObjectIdentifier(ids[3])
        let view=Cue.Camera(.init(eye:SIMD3(29,5200,41),right:SIMD3(1,0,0),up:SIMD3(0,1,0),forward:SIMD3(0,0,-1),lens:SIMD2(1.2,1.5)))!
        let clear=Cue.Scene(weather:.skyClear,coverage:0.51,clouds:true,effects:true,reduced:reduced)
        let storm=Cue.Scene(weather:weather,coverage:0.51,clouds:true,effects:true,reduced:reduced)
        let noFX=Cue.Scene(weather:weather,coverage:0.51,clouds:true,effects:false,reduced:reduced)
        let hidden=Cue.Scene(weather:weather,coverage:0.51,clouds:false,effects:true,reduced:reduced)
        let otherPreference=Cue.Scene(weather:weather,coverage:0.51,clouds:true,effects:true,reduced:!reduced)
        let start=17.0,dt=1.0/60
        var elapsed=start,state=StrictRenderCloudPhase(),cue=Cue(),rows=[Row](),refused=0
        let zero=Cue.Body(position:.init(9,5100,12),velocity:.init(72,4,-63))
        func require(_ value:Bool,_ label:String) {precondition(value,label)}
        func style(_ input:Cue.Scene)->(StrictRenderCloudColumn.Cue,SIMD2<Double>) {
            let s=input.weather.style
            return (.init(weather:input.weather,coverage:input.coverage),.init(s.windX,s.windZ))
        }
        func body(_ time:Double)->Cue.Body {
            let t=time-start
            return .init(position:zero.position+zero.velocity*t,
                         velocity:.init(72+sin(t*0.2)*8,4,-63+cos(t*0.3)*5))
        }
        let (clearCue,clearWind)=style(clear),(stormCue,stormWind)=style(storm)
        require(state.install(anchor:world,installed:world,local:local,origin:origin,wind:clearWind,
                              arrival:.geographicOnly,column:clearCue),"source chart")
        let before=state.cameraPhase(chart:world,origin:origin)!
        let boot=cue.stage(command:command,drawable:drawable,camera:view,before:before,after:before,
                           elapsed:elapsed,seconds:0,scene:clear,body:zero)!
        require(boot.binding==nil,"unarmed default")
        require(cue.finish(boot,command:command,drawable:drawable,phase:before,bound:nil,ok:true),"prior complete")
        require(state.settle(chart:world,origin:origin,wind:stormWind,column:stormCue),"manual source settle")
        let after=state.cameraPhase(chart:world,origin:origin)!
        let prior=cue
        cue.manualStorm(from:before,to:after,elapsed:start,scene:storm,body:zero)
        var unseen=Cue();unseen.manualStorm(from:before,to:after,elapsed:start,scene:storm,body:zero)
        var wrong=prior;wrong.manualStorm(from:nil,to:after,elapsed:start,scene:storm,body:zero)
        var early=prior;early.manualStorm(from:before,to:after,elapsed:start+0.001,scene:storm,body:zero)
        for invalid in [unseen,wrong,early] {
            require(invalid.stage(command:command,drawable:drawable,camera:view,before:after,after:after,
                          elapsed:start,seconds:0,scene:storm,body:zero)?.binding==nil,"cannot seed unobserved event")
            refused+=1
        }
        for frame in 0..<1100 {
            let previous=state.cameraPhase(chart:world,origin:origin)!
            elapsed+=dt
            guard case .source=state.advance(chart:world,origin:origin,seconds:dt,wind:stormWind,column:stormCue)
            else {preconditionFailure("must advance source")}
            let current=state.cameraPhase(chart:world,origin:origin)!,motion=body(elapsed)
            func attempt(_ input:Cue.Scene?=nil,elapsed stamp:Double?=nil,missingCamera:Bool=false)->Cue.Attempt? {
                cue.stage(command:command,drawable:drawable,camera:missingCamera ? nil:view,before:previous,after:current,
                          elapsed:stamp ?? elapsed,seconds:dt,scene:input ?? storm,body:motion)
            }
            let candidate=attempt()!,bound=candidate.binding!
            let wanted=weather.style
            func matches(command c:ObjectIdentifier?=nil,drawable image:ObjectIdentifier?=nil,
                         missingCamera:Bool=false,wind:SIMD2<Double>?=nil,hero:SIMD2<Double>?=nil,
                         scene observed:Cue.Scene?=nil,time:Double?=nil,stock:Bool=true,top:Double?=nil)->Bool {
                bound.matches(command:c ?? command,drawable:image ?? drawable,camera:missingCamera ? nil:view,
                    scene:observed ?? storm,elapsed:time ?? elapsed,
                    wind:wind ?? current.sample.wind,hero:hero ?? current.sample.hero,presetStyle:stock,
                    base:wanted.cloudBase,top:top ?? wanted.cloudTop)
            }
            require(matches(),"actual graph match")
            if frame==0 || frame==195 || frame==880 {
                for wrongValue in [matches(command:otherCommand),matches(drawable:otherDrawable),matches(missingCamera:true),
                   matches(wind:stormWind),matches(hero:.zero),matches(scene:noFX),matches(scene:otherPreference),
                   matches(time:elapsed+0.001),matches(stock:false),matches(top:wanted.cloudTop+0.5)] {
                    require(!wrongValue,"only current graph can use cue")
                    refused+=1
                }
                for invalid in [attempt(noFX),attempt(hidden),attempt(otherPreference),attempt(elapsed:elapsed+dt),attempt(missingCamera:true)] {
                    require(invalid?.binding==nil,"unsupported renderer input")
                    refused+=1
                }
                var stale=cue;stale.invalidate()
                require(!stale.finish(candidate,command:command,drawable:drawable,phase:current,bound:bound,ok:true),"late")
                refused+=1
                for (c,image,phase,seen,ok) in [
                    (otherCommand,drawable,Optional(current),Optional(bound),true),
                    (command,otherDrawable,Optional(current),Optional(bound),true),
                    (command,drawable,state.cameraPhase(chart:different,origin:origin),Optional(bound),true),
                    (command,drawable,Optional(current),Optional<Cue.Binding>.none,true),
                    (command,drawable,Optional(current),Optional(bound),false),
                ] {
                    var failure=cue
                    require(!failure.finish(candidate,command:c,drawable:image,phase:phase,bound:seen,ok:ok),
                            "missing or unsuccessful command cannot advance")
                    require(failure.stage(command:command,drawable:drawable,camera:view,before:previous,after:current,
                        elapsed:elapsed,seconds:dt,scene:storm,body:motion)?.binding==nil,"failed state stays unarmed")
                    refused+=1
                }
            }
            let light=bound.light
            func lane(_ v:SIMD3<Double>)->[Double] {[v.x,v.y,v.z]}
            rows.append(.init(elapsed:elapsed,position:lane(motion.position),velocity:lane(motion.velocity),
                              center:lane(light.position),axis:lane(light.axis),intensity:light.intensity))
            require(cue.finish(candidate,command:command,drawable:drawable,phase:current,bound:bound,ok:true),"complete")
            if frame==195 {
                require(!cue.finish(candidate,command:command,drawable:drawable,phase:current,bound:bound,ok:true),"duplicate completion")
                refused+=1
            }
        }
        require(rows.contains {$0.intensity>0},"must reach visible pulse")
        return .init(weather:weather.rawValue,reduced:reduced,start:start,rows:rows,refusals:refused)
    }
}

import Foundation
import TailfinCore

@main struct WitnessFixture {
    typealias W=StrictRenderCameraExposure
    struct Row:Encodable {
        let settings:String
        let exposure,amount,elapsed,seconds:Double
        let sun,oldEye,newEye:Double
        let settleSamples:Int
        let measured:[Double],sampleEyeY:[Double]
        let cockpit:Bool
    }
    struct Report:Encodable {
        let rows:[Row]
        let negatives:Int
        let rendered=false
    }
    static func main()throws {
        let chart=GeoAnchor(latitude:23.2,longitude:48.4)!
        let almost=GeoAnchor(latitude:23.2,longitude:48.4,center:.init(1e-15,0))!
        let origin=SIMD2<Double>(17,-11),local=SIMD2<Double>(90,-300)
        let camera:(Double)->W.Camera = { y in
            W.Camera(.init(eye:.init(17,y,-61),right:.init(1,0,0),up:.init(0,1,0),forward:.init(0,0,-1),lens:.init(1.2,1.6)))!
        }
        let first=camera(4200),second=camera(9650)
        let clear=W.Settings(weather:.skyClear,visible:true,cockpit:false,coverage:0.51,sun:14)
        let wet=W.Settings(weather:.overcastRain,visible:true,cockpit:true,coverage:0.51,sun:3)
        let imc=W.Settings(weather:.imcStorm,visible:true,cockpit:true,coverage:0.51,sun:-4)
        let golden=W.Settings(weather:.goldenCumulus,visible:true,cockpit:false,coverage:0.51,sun:14)
        let turrets=W.Settings(weather:.goldenCumulus,visible:true,cockpit:false,coverage:0.73,sun:14)
        var exposure=W(),phase=StrictRenderCloudPhase(),negative=0,rows=[Row]()
        var eyes=[Double](),values=[Double]()
        func field(_ camera:NativeCloudCamera,_ sample:StrictRenderCloudPhase.Sample,_ c:W.Settings)->Double? {
            precondition(c.weather == .overcastRain)
            let raw=0.35+camera.eye.y/30000+sin(sample.wind.x/50)*0.075
            eyes.append(camera.eye.y);values.append(raw)
            return raw
        }
        func frame(_ view:W.Camera,_ settings:W.Settings,_ ordinal:Int,_ elapsed:Double,
                   _ seconds:Double,_ prelude:W.Prelude)->W.Frame {
            let before=phase.cameraPhase(chart:chart,origin:origin)!
            guard case .source=phase.advance(chart:chart,origin:origin,seconds:seconds,wind:settings.wind)
            else {preconditionFailure()}
            let after=phase.cameraPhase(chart:chart,origin:origin)!
            return .init(ordinal:ordinal,elapsed:elapsed,seconds:seconds,camera:view,before:before,after:after,
                         settings:settings,prelude:prelude)
        }
        func consume(_ input:W.Frame,old:W.Camera)throws {
            eyes.removeAll();values.removeAll()
            let proof=exposure.stage(input,density:field)!
            let bound=phase.cameraPhase(chart:chart,origin:origin)
            precondition(!exposure.complete(proof,phase:bound,camera:input.camera,gpuCompleted:false));negative+=1
            precondition(!exposure.complete(proof,phase:phase.cameraPhase(chart:almost,origin:origin),camera:input.camera,gpuCompleted:true));negative+=1
            precondition(!exposure.complete(proof,phase:bound,camera:camera(900),gpuCompleted:true));negative+=1
            precondition(exposure.complete(proof,phase:bound,camera:input.camera,gpuCompleted:true))
            precondition(!exposure.complete(proof,phase:bound,camera:input.camera,gpuCompleted:true));negative+=1
            rows.append(.init(settings:input.settings.weather.rawValue,exposure:proof.exposure,amount:proof.amount,
                elapsed:input.elapsed,seconds:input.seconds,sun:input.settings.sun,oldEye:old.value.eye.y,
                newEye:input.camera.value.eye.y,settleSamples:proof.settleSamples,measured:values,sampleEyeY:eyes,
                cockpit:input.settings.cockpit))
        }
        func install(_ settings:W.Settings,_ arrival:LiveCloudCoordinates.Arrival) {
            precondition(phase.install(anchor:chart,installed:chart,local:local,origin:origin,wind:settings.wind,arrival:arrival))
        }
        install(clear,.geographicOnly)
        try consume(frame(first,clear,0,0,0,.geographic),old:first)
        precondition(phase.settle(chart:chart,origin:origin,wind:wet.wind))
        let dt=1.0/60
        let w=frame(second,wet,1,dt,dt,.weather(wet))
        let skipped=W.Frame(ordinal:2,elapsed:w.elapsed,seconds:w.seconds,camera:w.camera,before:w.before,
                            after:w.after,settings:w.settings,prelude:w.prelude)
        precondition(exposure.stage(skipped,density:field)==nil);negative+=1
        let wrongTime=W.Frame(ordinal:1,elapsed:w.elapsed+0.001,seconds:w.seconds,camera:w.camera,before:w.before,
                              after:w.after,settings:w.settings,prelude:w.prelude)
        precondition(exposure.stage(wrongTime,density:field)==nil);negative+=1
        let forged=W.Frame(ordinal:1,elapsed:w.elapsed,seconds:w.seconds,camera:w.camera,before:w.before,
                           after:w.before,settings:w.settings,prelude:w.prelude)
        precondition(exposure.stage(forged,density:field)==nil);negative+=1
        let missingPrelude=W.Frame(ordinal:1,elapsed:w.elapsed,seconds:w.seconds,camera:w.camera,before:w.before,
                                   after:w.after,settings:w.settings,prelude:.none)
        precondition(exposure.stage(missingPrelude,density:field)==nil);negative+=1
        precondition(exposure.stage(w,density:{_,_,_ in nil})==nil);negative+=1
        try consume(w,old:first)
        try consume(frame(first,wet,2,dt+dt,dt,.none),old:second)
        // Same-weather reset clears old density. IMC can be sampled without
        // a previous old-chart camera, but a spatially varying restore can't.
        install(imc,.restoredWeather)
        try consume(frame(first,imc,3,0,0,.geographic),old:first)
        install(imc,.restoredWeather)
        try consume(frame(first,imc,4,0,0,.geographic),old:first)
        install(golden,.restoredWeather)
        let unknown=frame(first,golden,5,0,0,.geographic)
        precondition(exposure.stage(unknown,density:field)==nil);negative+=1
        precondition(!turrets.admitted);negative+=1
        precondition(phase.cameraPhase(chart:chart,origin:.zero)==nil);negative+=1
        precondition(W.Camera(.init(eye:.zero,right:.init(-1,0,0),up:.init(0,1,0),forward:.init(0,0,-1),lens:.init(1,1)))==nil);negative+=1
        let report=Report(rows:rows,negatives:negative)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
    }
}

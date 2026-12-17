import Foundation
import TailfinCore

@main struct WitnessFixture {
    typealias W=StrictRenderCameraExposure
    final class SyntheticIdentity {}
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
        let negatives,bindingRefusals,observerRefusals,observerCompletions,observerBytes,attemptBytes:Int
        let cloudPreviews,cloudPreviewRefusals,cloudBindingFallbacks:Int
        let column:ColumnReport
        let rendered=false
    }
    struct ColumnStep:Encodable {
        let kind:String
        let coverage,seconds,top,local:Double
        let samples,eyes:[Double]
    }
    struct ColumnReport:Encodable {
        let rows:[ColumnStep]
        let refusals,rawFallbacks,completions:Int
    }
    static func columnControls() -> ColumnReport {
        let chart=GeoAnchor(latitude:0,longitude:0)!,wrongChart=GeoAnchor(latitude:0,longitude:0,center:.init(1,0))!
        let origin=SIMD2<Double>.zero,local=SIMD2<Double>(23,-17)
        func settings(_ coverage:Double)->W.Settings {
            .init(weather:.goldenCumulus,visible:true,cockpit:false,coverage:coverage,sun:12)
        }
        func view(_ y:Double)->W.Camera {
            W.Camera(.init(eye:.init(17,y,-61),right:.init(1,0,0),up:.init(0,1,0),forward:.init(0,0,-1),lens:.init(1.2,1.6)))!
        }
        let oldEye=view(8950),newEye=view(9650),dt=0.1,base=8400.0
        let synthetic=(0..<32).map {_ in SyntheticIdentity()}
        func id(_ i:Int)->ObjectIdentifier {ObjectIdentifier(synthetic[i])}
        let textures=StrictRenderExposureProof.Textures(base:id(1),weather:id(2),detail:id(3),rank:id(4))
        var phase=StrictRenderCloudPhase(),observer=StrictRenderExposureObserver()
        var rows=[ColumnStep](),samples=[Double](),eyes=[Double]()
        var refusals=0,rawFallbacks=0,completions=0,elapsed=0.0
        let sampler:W.Density={ cam,p,s in
            let top=p.certifiedTop ?? s.weather.style.cloudTop
            samples.append(top);eyes.append(cam.eye.y)
            // Deliberately distinct from the body proxy to show both raw/resolve use the witness.
            return min(1,max(0,(top-cam.eye.y)/1800))
        }
        func require(_ value:Bool, _ note:String) {
            precondition(value,note)
        }
        let low=settings(0.51),high=settings(0.95),returning=settings(0.72)
        let stockStyle=Weather.goldenCumulus.style
        require(StrictRenderCloudColumn.encodedGoldenTop(stockStyle.withCloudTop(10900))==10900,"known Golden style")
        for s in [stockStyle.withCloudTop(11400.01),stockStyle.withCloudTop(.nan),stockStyle.withCloudTop(8399.99),
                  Weather.overcastRain.style.withCloudTop(10900)] {
            require(StrictRenderCloudColumn.encodedGoldenTop(s)==nil,"invalid style")
            refusals+=1
        }
        require(phase.install(anchor:chart,installed:chart,local:local,origin:origin,wind:low.wind,arrival:.geographicOnly,column:low.columnCue),"install")
        observer.geographic()
        func step(_ cue:W.Settings,seconds:Double,kind:String,index:Int?,camera:W.Camera) {
            let before=phase.cameraPhase(chart:chart,origin:origin)!
            let previousPhase=phase
            elapsed+=seconds
            require(phase.advance(chart:chart,origin:origin,seconds:seconds,wind:cue.wind,column:cue.columnCue) != .hold,"tick")
            let after=phase.cameraPhase(chart:chart,origin:origin)!,top=after.knownTop(for:cue.weather)!
            let serial=UInt64(completions+1),command=id(completions+5),drawable=id(22),baseline=0.013
            let graph=StrictRenderExposureProof.Graph(encoder:id(0),command:command,drawable:drawable,serial:serial,
                textures:textures,camera:camera,settings:cue,solarAzimuth:318,effects:false,
                wind:after.sample.wind,hero:after.sample.hero,elapsed:elapsed,columnTop:index==nil ? nil:top)
            func preview(_ proposed:StrictRenderExposureProof.Graph,image:ObjectIdentifier?=nil,
                         view override:W.Camera?=nil,before basis:W.Phase?=nil,after live:W.Phase?=nil)->StrictRenderExposureObserver.CloudPreview? {
                observer.previewCloud(graph:proposed,command:command,drawable:image ?? drawable,camera:override ?? camera,
                    before:basis ?? before,after:live ?? after,elapsed:elapsed,seconds:seconds,density:sampler)
            }
            samples=[];eyes=[]
            let checked=preview(graph)!
            if index != nil {require(samples.last==top,"bound exact current top")}
            let firstCloud=checked.rawResolveAmount(for:graph,baseline:baseline)
            rows.append(.init(kind:kind,coverage:cue.coverage,seconds:seconds,top:top,local:firstCloud,samples:samples,eyes:eyes))
            if index != nil {
                var forged=graph;forged.columnTop=top+0.001
                var missing=graph;missing.columnTop=nil
                var sameWindDifferentColumn=previousPhase
                let wrongCue=cue.coverage==high.coverage ? returning:high
                _=sameWindDifferentColumn.advance(chart:chart,origin:origin,seconds:seconds,wind:cue.wind,column:wrongCue.columnCue)
                let wrongEnd=sameWindDifferentColumn.cameraPhase(chart:chart,origin:origin)!
                require(wrongEnd==after && wrongEnd.knownTop(for:cue.weather) != top,"independent column equality")
                require(preview(forged)==nil && preview(missing)==nil && preview(graph,image:id(23))==nil &&
                    preview(graph,view:view(12))==nil && preview(graph,after:wrongEnd)==nil &&
                    observer.previewCloud(graph:graph,command:command,drawable:drawable,camera:camera,
                        before:before,after:phase.cameraPhase(chart:wrongChart,origin:origin),
                        elapsed:elapsed,seconds:seconds,density:sampler)==nil,"atomic wrong inputs")
                refusals+=6
                for candidate in [nil,forged,missing] {
                    require(checked.rawResolveAmount(for:candidate,baseline:baseline).bitPattern==baseline.bitPattern,"unmodified raw/resolve baseline")
                    rawFallbacks+=1
                }
                let attempt=observer.stage(graph:graph,command:command,drawable:drawable,camera:camera,before:before,
                    after:after,elapsed:elapsed,seconds:seconds,density:sampler)
                var late=observer;late.geographic()
                var stale=observer
                var failure=observer
                var absent=observer
                let unbound=absent.stage(graph:nil,command:command,drawable:drawable,camera:camera,before:before,
                    after:after,elapsed:elapsed,seconds:seconds,density:sampler)
                require(!late.finish(attempt,command:command,drawable:drawable,phase:after,gpuCompleted:true) && !late.available &&
                    !stale.finish(attempt,command:command,drawable:drawable,phase:wrongEnd,gpuCompleted:true) && !stale.available &&
                    !failure.finish(attempt,command:command,drawable:drawable,phase:after,gpuCompleted:false) && !failure.available &&
                    !absent.finish(unbound,command:command,drawable:drawable,phase:after,gpuCompleted:true) && !absent.available &&
                    !absent.finish(attempt,command:command,drawable:drawable,phase:after,gpuCompleted:true),"failed/missing/late completion")
                refusals+=5
            }
            let attempt=observer.stage(graph:graph,command:command,drawable:drawable,camera:camera,before:before,
                after:after,elapsed:elapsed,seconds:seconds,density:sampler)
            require(observer.finish(attempt,command:command,drawable:drawable,phase:after,gpuCompleted:true),"matching completion")
            completions+=1
        }
        step(low,seconds:0,kind:"initial",index:nil,camera:oldEye)
        for i in 0..<6 {step(high,seconds:dt,kind:"raising",index:i,camera:oldEye)}
        observer.weather(high)
        require(phase.settle(chart:chart,origin:origin,wind:high.wind,column:high.columnCue),"manual settle")
        step(high,seconds:dt,kind:"settled",index:6,camera:newEye)
        for i in 0..<4 {step(returning,seconds:dt,kind:"lowering",index:7+i,camera:newEye)}
        require(rows.last!.top>base,"falling tail remains")
        // Busy/held work did not call advance on the installed chart.
        let held=phase.cameraPhase(chart:chart,origin:origin)
        require(phase.advance(chart:wrongChart,origin:origin,seconds:dt,wind:high.wind,column:high.columnCue) == .hold &&
                phase.cameraPhase(chart:chart,origin:origin)==held,"wrong-chart hold")
        refusals+=1
        require(phase.install(anchor:chart,installed:chart,local:local,origin:origin,wind:high.wind,arrival:.restoredWeather,column:high.columnCue),"prepared restore")
        observer.geographic()
        let prior=phase.cameraPhase(chart:chart,origin:origin)!
        let top=prior.knownTop(for:high.weather)!
        let graph=StrictRenderExposureProof.Graph(encoder:id(0),command:id(20),drawable:id(22),
            serial:UInt64(completions+1),textures:textures,camera:newEye,settings:high,solarAzimuth:318,effects:false,
            wind:prior.sample.wind,hero:prior.sample.hero,elapsed:elapsed,columnTop:top)
        require(observer.previewCloud(graph:graph,command:id(20),drawable:id(22),camera:newEye,before:prior,after:prior,
            elapsed:elapsed,seconds:0,density:sampler)==nil,"unknown prepared camera prehistory should never seed")
        refusals+=1
        var fresh=StrictRenderExposureObserver();fresh.geographic()
        require(fresh.previewCloud(graph:graph,command:id(20),drawable:id(22),camera:newEye,before:prior,after:prior,
            elapsed:0,seconds:0,density:sampler)==nil,"unknown initial camera prehistory")
        refusals+=1
        return .init(rows:rows,refusals:refusals,rawFallbacks:rawFallbacks,completions:completions)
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
        var commandProof=StrictRenderExposureProof(),bindingRefusals=0
        var observer=StrictRenderExposureObserver(),observerRefusals=0,observerCompletions=0
        var cloudPreviews=0,cloudPreviewRefusals=0,cloudBindingFallbacks=0
        let identities=(0..<20).map {_ in SyntheticIdentity()}
        let ids=StrictRenderExposureProof.Textures(base:ObjectIdentifier(identities[1]),weather:ObjectIdentifier(identities[2]),
            detail:ObjectIdentifier(identities[3]),rank:ObjectIdentifier(identities[4]))
        let wrongIDs=StrictRenderExposureProof.Textures(base:ObjectIdentifier(identities[5]),weather:ids.weather,detail:ids.detail,rank:ids.rank)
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
            let ticket=UInt64(input.ordinal+1)
            let c=ObjectIdentifier(identities[8+2*input.ordinal]),d=ObjectIdentifier(identities[9+2*input.ordinal])
            let bad=ObjectIdentifier(identities[7])
            func graph(command:ObjectIdentifier?=nil,drawable:ObjectIdentifier?=nil,
                       textures:StrictRenderExposureProof.Textures?=nil,camera:W.Camera?=nil,
                       settings:W.Settings?=nil,elapsed:Double?=nil,wind:SIMD2<Double>?=nil)->StrictRenderExposureProof.Graph {
                .init(encoder:ObjectIdentifier(identities[0]),command:command ?? c,drawable:drawable ?? d,
                      serial:ticket,textures:textures ?? ids,camera:camera ?? input.camera,
                      settings:settings ?? input.settings,solarAzimuth:335,effects:true,
                      wind:wind ?? input.after.sample.wind,hero:input.after.sample.hero,elapsed:elapsed ?? input.elapsed)
            }
            let exact=graph(),before=commandProof.last
            let sampler:W.Density={camera,sample,cue in
                precondition(cue.weather == .overcastRain)
                return 0.35+camera.eye.y/30000+sin(sample.wind.x/50)*0.075
            }
            func reject(_ x:StrictRenderExposureProof.Graph, strict:Bool=true,proofTextures:StrictRenderExposureProof.Textures?=nil) {
                precondition(commandProof.stage(strict:strict,graph:x,command:c,drawable:d,textures:proofTextures ?? ids,
                                                frame:input,previous:before,density:sampler)==nil)
                bindingRefusals+=1
            }
            reject(exact,strict:false)
            reject(graph(command:bad));reject(graph(drawable:bad))
            reject(exact,proofTextures:wrongIDs)
            reject(graph(textures:wrongIDs))
            reject(graph(camera:camera(123)))
            let changed=W.Settings(weather:input.settings.weather,visible:input.settings.visible,cockpit:input.settings.cockpit,
                                   coverage:input.settings.coverage,sun:input.settings.sun+0.01)
            reject(graph(settings:changed));reject(graph(elapsed:input.elapsed+0.001))
            reject(graph(wind:input.after.sample.wind+SIMD2(0.5,0)))
            if before != nil {
                precondition(commandProof.stage(strict:true,graph:exact,command:c,drawable:d,textures:ids,frame:input,
                                                previous:nil,density:sampler)==nil)
                bindingRefusals+=1
            }
            let attachment=commandProof.stage(strict:true,graph:exact,command:c,drawable:d,textures:ids,
                                              frame:input,previous:before,density:sampler)!
            func refuseCompletion(command:ObjectIdentifier?=nil,drawable:ObjectIdentifier?=nil,
                                  textures:StrictRenderExposureProof.Textures?=nil,observed:StrictRenderExposureProof.Graph?=nil,
                                  active:W.Phase?=nil,complete:Bool=true) {
                precondition(!commandProof.complete(attachment,command:command ?? c,drawable:drawable ?? d,textures:textures ?? ids,
                                                    phase:active,observed:observed,gpuCompleted:complete))
                precondition(commandProof.last==before);bindingRefusals+=1
            }
            refuseCompletion(command:bad,observed:exact,active:bound)
            refuseCompletion(drawable:bad,observed:exact,active:bound)
            refuseCompletion(textures:wrongIDs,observed:exact,active:bound)
            refuseCompletion(observed:graph(settings:changed),active:bound)
            refuseCompletion(observed:exact)
            refuseCompletion(observed:exact,active:bound,complete:false)
            precondition(commandProof.complete(attachment,command:c,drawable:d,textures:ids,
                                               phase:bound,observed:exact,gpuCompleted:true))
            precondition(!commandProof.complete(attachment,command:c,drawable:d,textures:ids,
                                                phase:bound,observed:exact,gpuCompleted:true));bindingRefusals+=1
            switch input.prelude {
            case .geographic: observer.geographic();precondition(!observer.available)
            case .weather(let cue): observer.weather(cue);precondition(!observer.available)
            case .none: precondition(observer.available)
            }
            // Generating a raw/resolve preview must not consume or install
            // anything in the original independent exposure observer.
            let originalAvailable=observer.available,baseline=0.013
            func preview(_ sampleGraph:StrictRenderExposureProof.Graph,command:ObjectIdentifier?=nil,
                         image:ObjectIdentifier?=nil,view:W.Camera?=nil,missingAfter:Bool=false,missingBefore:Bool=false,
                         elapsed:Double?=nil,seconds:Double?=nil)->StrictRenderExposureObserver.CloudPreview? {
                observer.previewCloud(graph:sampleGraph,command:command ?? c,drawable:image ?? d,camera:view ?? input.camera,
                    before:missingBefore ? nil:input.before,after:missingAfter ? nil:input.after,
                    elapsed:elapsed ?? input.elapsed,seconds:seconds ?? input.seconds,density:sampler)
            }
            if input.settings.enabled {
                let response=preview(exact)!
                precondition(response.rawResolveAmount(for:exact,baseline:baseline)==proof.amount)
                precondition(preview(exact)!.rawResolveAmount(for:exact,baseline:baseline)==proof.amount)
                cloudPreviews+=1
                let alternatives:[StrictRenderExposureProof.Graph?]=[nil,graph(command:bad),graph(drawable:bad),
                    graph(textures:wrongIDs),graph(camera:camera(123)),graph(settings:changed),
                    graph(elapsed:input.elapsed+0.001),graph(wind:input.after.sample.wind+SIMD2(0.5,0))]
                for alternative in alternatives {
                    precondition(response.rawResolveAmount(for:alternative,baseline:baseline).bitPattern==baseline.bitPattern)
                    cloudBindingFallbacks+=1
                }
            } else {
                precondition(preview(exact)==nil)
                cloudPreviewRefusals+=1
            }
            let disallowed=W.Settings(weather:.goldenCumulus,visible:true,cockpit:false,coverage:0.73,sun:input.settings.sun)
            precondition(preview(graph(settings:disallowed))==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,command:bad)==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,image:bad)==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,view:camera(123))==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,missingAfter:true)==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,missingBefore:true)==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,elapsed:input.elapsed+0.001)==nil);cloudPreviewRefusals+=1
            precondition(preview(exact,seconds:-1)==nil);cloudPreviewRefusals+=1
            precondition(observer.available==originalAvailable)
            let run=observer.stage(graph:exact,command:c,drawable:d,camera:input.camera,
                before:input.before,after:input.after,elapsed:input.elapsed,seconds:input.seconds,density:sampler)
            var invalid=observer
            let missed=invalid.stage(graph:nil,command:c,drawable:d,camera:input.camera,
                before:input.before,after:input.after,elapsed:input.elapsed,seconds:input.seconds,density:sampler)
            precondition(!invalid.finish(missed,command:c,drawable:d,phase:bound,gpuCompleted:true))
            precondition(!invalid.available);observerRefusals+=1
            precondition(!invalid.finish(run,command:c,drawable:d,phase:bound,gpuCompleted:true))
            precondition(!invalid.available);observerRefusals+=1
            var failed=observer
            precondition(!failed.finish(run,command:c,drawable:d,phase:bound,gpuCompleted:false))
            precondition(!failed.available);observerRefusals+=1
            var wrong=observer
            precondition(!wrong.finish(run,command:bad,drawable:d,phase:bound,gpuCompleted:true))
            precondition(!wrong.available);observerRefusals+=1
            var moved=observer
            precondition(!moved.finish(run,command:c,drawable:d,phase:nil,gpuCompleted:true))
            precondition(!moved.available);observerRefusals+=1
            var late=observer
            late.geographic()
            precondition(!late.finish(run,command:c,drawable:d,phase:bound,gpuCompleted:true))
            precondition(!late.available);observerRefusals+=1
            precondition(observer.finish(run,command:c,drawable:d,phase:bound,gpuCompleted:true))
            precondition(observer.available);observerCompletions+=1
            precondition(!observer.finish(run,command:c,drawable:d,phase:bound,gpuCompleted:true))
            precondition(observer.available);observerRefusals+=1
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
        let report=Report(rows:rows,negatives:negative,bindingRefusals:bindingRefusals,
            observerRefusals:observerRefusals,observerCompletions:observerCompletions,
            observerBytes:MemoryLayout<StrictRenderExposureObserver>.stride,
            attemptBytes:MemoryLayout<StrictRenderExposureObserver.Attempt>.stride,
            cloudPreviews:cloudPreviews,cloudPreviewRefusals:cloudPreviewRefusals,cloudBindingFallbacks:cloudBindingFallbacks,
            column:columnControls())
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
    }
}

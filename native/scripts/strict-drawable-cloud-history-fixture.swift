import Foundation
import TailfinCore

@main struct StrictDrawableCloudHistoryFixture {
    typealias Event=StrictDrawableCloudHistory
    static func main()throws {
        let a=Event.Raster(width:1920,height:1080)!
        let b=Event.Raster(width:3840,height:2160)!
        let c=Event.Raster(width:2560,height:1440)!
        let quality=FlightQuality.performance
        func size(_ p:Event.Raster)->SIMD2<Int> {
            quality.sceneSize(drawableWidth:Int(p.width),drawableHeight:Int(p.height))!
        }
        precondition(size(a)==size(b) && size(a)==SIMD2(1517,853))
        let raster=quality.sizes(pixelWidth:size(a).x,pixelHeight:size(a).y)
        precondition(raster.raw==SIMD2(720,405) && raster.resolve==SIMD2(1440,810))

        var event=Event(),history=CloudHistory(),graph=CloudFrameSchedule(),samples=[Int]()
        var invalid=0,refused=0,resets=0
        for inputs in [(0.0,1080.0),(1.0,0.0),(-1.0,1080.0),(.nan,1080.0),(1280.5,600.0),
                       (3840.0,.infinity),(Double(Int32.max)+1,1080.0)] {
            precondition(Event.Raster(width:inputs.0,height:inputs.1)==nil);invalid+=1
        }
        func reset() {history.reset();graph.reset();resets+=1}
        func begin()->CloudFrameSchedule.Work {
            history.advect(x:4,z:-2)
            let step=history.begin(position:.zero,rotation:SIMD4(0,0,0,1),viewProjection:.identity)
            samples.append(step.sample)
            let frame=graph.begin(width:size(a).x,height:size(a).y,quality:quality,enabled:true,history:step)!
            if !frame.historyValid && !step.valid {precondition(step.wind == .zero)}
            return frame
        }
        func completed(_ frame:CloudFrameSchedule.Work,success:Bool=true) {
            precondition(graph.finish(serial:frame.serial,succeeded:success)==success)
        }
        event.seed(nil)
        precondition(!event.resized(a))
        event.seed(c)
        precondition(!event.resized(nil) && !event.resized(a));refused+=2
        let first=begin();precondition(!first.historyValid);completed(first)
        let old=begin();precondition(old.historyValid && event.stage(actual:a)==nil)
        precondition(event.resized(b))
        reset() // Notification while old command is in flight.
        precondition(event.needsReset && event.stage(actual:nil)==nil && event.stage(actual:a)==nil);refused+=2
        completed(old)
        let wrong=begin();precondition(!wrong.historyValid);reset();completed(wrong)
        precondition(event.needsReset && !event.resized(b));refused+=1

        let attempt=event.stage(actual:b)!
        let failing=begin();precondition(!failing.historyValid);completed(failing,success:false)
        precondition(!event.finish(attempt,completed:false) && event.needsReset);refused+=1
        reset()
        let superseded=begin();precondition(!superseded.historyValid)
        precondition(event.resized(c));reset()
        let new=event.stage(actual:c)!
        precondition(new != attempt && !event.finish(attempt,completed:true));refused+=1
        completed(superseded)
        reset()
        let current=begin();precondition(!current.historyValid)
        completed(current)
        precondition(event.finish(new,completed:true) && !event.needsReset)
        precondition(!event.finish(new,completed:true));refused+=1
        let stable=begin();precondition(stable.historyValid);completed(stable)

        precondition(event.resized(b))
        let queued=event.stage(actual:b)!
        precondition(event.resized(c) && event.stage(actual:c) != queued)
        precondition(!event.finish(queued,completed:true) && event.needsReset);refused+=1
        reset()
        let returned=begin();precondition(!returned.historyValid);completed(returned)
        precondition(event.finish(event.stage(actual:c)!,completed:true) && !event.needsReset)
        precondition(!event.resized(c))
        let steady=begin();precondition(steady.historyValid);completed(steady)
        precondition(samples==Array(1...9))
        let report:[String:Any]=["invalidSizes":invalid,"refusals":refused,"resets":resets,"samples":samples,
            "cloudScene":[1517,853],"cloudRaw":[720,405],"cloudResolve":[1440,810],"rendered":false]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:report))
    }
}

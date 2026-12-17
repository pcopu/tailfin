import Foundation
import TailfinCore

@main struct StrictExteriorRainClockFixture {
    typealias T=StrictExteriorRainClock
    final class ID {}
    struct Row:Decodable {let start,wind,expect:[Double];let dt:Double}
    struct Report:Encodable {
        let rows,completedSteps,heldOrFailedRefusals,geographicResets,settles:Int
        let maxError:Double
        let rendered=false
    }
    static func main()throws {
        let rows=try JSONDecoder().decode([Row].self,from:FileHandle.standardInput.readDataToEndOfFile())
        func v(_ a:[Double])->SIMD3<Double> {SIMD3(a[0],a[1],a[2])}
        func w(_ a:[Double])->SIMD2<Double> {SIMD2(a[0],a[1])}
        func close(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Bool {(0..<3).allSatisfy {abs(a[$0]-b[$0])<1e-12}}
        var error=0.0
        for r in rows {
            let a=T.next(v(r.start),seconds:r.dt,wind:w(r.wind))!,b=v(r.expect)
            error=max(error,abs(a.x-b.x),abs(a.y-b.y),abs(a.z-b.z))
        }
        precondition(T.next(.zero,seconds:-1,wind:.zero)==nil)
        precondition(T.next(.zero,seconds:.infinity,wind:.zero)==nil)
        precondition(T.next(.zero,seconds:0.1,wind:SIMD2(.nan,1))==nil)
        let a=GeoAnchor(latitude:0,longitude:0)!,b=GeoAnchor(latitude:1,longitude:5)!
        let origin=SIMD2<Double>(700,-83),here=SIMD2<Double>(90,130)
        let identities=(0..<20).map {_ in ID()}
        var cloud=StrictRenderCloudPhase(),clock=T(),elapsed=0.0,nextSerial:UInt64=0
        var accepted=0,refused=0,geographic=0,settles=0
        func wind(_ weather:Weather)->SIMD2<Double> {SIMD2(weather.style.windX,weather.style.windZ)}
        func cue(_ weather:Weather)->StrictRenderCloudColumn.Cue {.init(weather:weather,coverage:0.51)}
        func install(_ at:GeoAnchor,_ weather:Weather,_ arrival:LiveCloudCoordinates.Arrival) {
            precondition(cloud.install(anchor:at,installed:at,local:here,origin:origin,
                wind:wind(weather),arrival:arrival,column:cue(weather)))
        }
        func advance(_ site:GeoAnchor,_ weather:Weather,_ seconds:Double)->(T.Phase,T.Phase) {
            let p=cloud.cameraPhase(chart:site,origin:origin)!
            guard case .source=cloud.advance(chart:site,origin:origin,seconds:seconds,
                                             wind:wind(weather),column:cue(weather)) else {preconditionFailure()}
            elapsed+=seconds
            return (p,cloud.cameraPhase(chart:site,origin:origin)!)
        }
        func submit(_ pair:(T.Phase,T.Phase),_ weather:Weather,_ dt:Double,_ prelude:T.Prelude)->T.Candidate {
            nextSerial+=1
            let cmd=ObjectIdentifier(identities[Int(nextSerial)])
            let next=clock.stage(strict:true,serial:nextSerial,command:cmd,before:pair.0,after:pair.1,
                                 weather:weather,seconds:dt,elapsed:elapsed,prelude:prelude)!
            precondition(clock.finish(next,serial:nextSerial,command:cmd,after:pair.1,completed:true))
            accepted+=1
            return next
        }

        install(a,.skyClear,.geographicOnly)
        _=submit(advance(a,.skyClear,0.1),.skyClear,0.1,.geographic);geographic+=1
        for _ in 1..<8 {_=submit(advance(a,.skyClear,0.1),.skyClear,0.1,.none)}
        precondition(close(clock.scroll!,SIMD3(376,184.80000000000007,4.800000000000182)))
        let dark=clock.scroll
        // Held or unavailable charts have no phase from which to advance.
        precondition(cloud.advance(chart:b,origin:origin,seconds:0.1,wind:wind(.skyClear)) == .hold)
        let wrong=ObjectIdentifier(identities[0])
        precondition(clock.stage(strict:true,serial:9,command:wrong,before:nil,after:nil,weather:.skyClear,
                                 seconds:0.1,elapsed:elapsed+0.1,prelude:.none)==nil);refused+=1
        precondition(clock.scroll==dark)
        precondition(cloud.settle(chart:a,origin:origin,wind:wind(.overcastRain),column:cue(.overcastRain)))
        let wet=advance(a,.overcastRain,1.0/60)
        let result=submit(wet,.overcastRain,1.0/60,.weather);settles+=1
        precondition(close(result.scroll,SIMD3(357.5,179.25000000000023,17.133333333333496)))

        let step=advance(a,.overcastRain,0.1)
        let cmd=ObjectIdentifier(identities[10]),prior=clock.scroll
        func request(_ strict:Bool=true,_ serial:UInt64=10,_ before:T.Phase?=nil,_ after:T.Phase?=nil,
                     _ time:Double?=nil,_ weather:Weather = .overcastRain)->T.Candidate? {
            clock.stage(strict:strict,serial:serial,command:cmd,before:before ?? step.0,after:after ?? step.1,
                        weather:weather,seconds:0.1,elapsed:time ?? elapsed,prelude:.none)
        }
        precondition(request(false)==nil);refused+=1
        precondition(request(true,9)==nil);refused+=1
        precondition(request(true,10,wet.0)==nil);refused+=1
        precondition(request(true,10,nil,wet.1)==nil);refused+=1
        precondition(request(true,10,nil,nil,elapsed+0.001)==nil);refused+=1
        precondition(request(true,10,nil,nil,nil,.goldenCumulus)==nil);refused+=1
        let trial=request()!
        precondition(!clock.finish(trial,serial:10,command:wrong,after:step.1,completed:true));refused+=1
        precondition(!clock.finish(trial,serial:11,command:cmd,after:step.1,completed:true));refused+=1
        precondition(!clock.finish(trial,serial:10,command:cmd,after:step.1,completed:false));refused+=1
        precondition(!clock.finish(trial,serial:10,command:cmd,after:step.1,completed:true));refused+=1
        precondition(clock.scroll==prior)
        let superseded=request(true,11)!
        precondition(!clock.finish(superseded,serial:11,command:cmd,after:wet.1,completed:true));refused+=1
        precondition(clock.scroll==prior)
        nextSerial=11
        _=submit(step,.overcastRain,0.1,.none)
        let new=advance(a,.overcastRain,0.1)
        let stale=request(true,13,nil,nil,elapsed-0.1)
        precondition(stale==nil);refused+=1
        _=submit(new,.overcastRain,0.1,.none)
        install(b,.overcastRain,.restoredWeather);elapsed=0
        let seed=submit(advance(b,.overcastRain,0),.overcastRain,0,.geographic);geographic+=1;settles+=1
        precondition(close(seed.scroll,SIMD3(366,186.60000000000002,12)))
        FileHandle.standardOutput.write(try JSONEncoder().encode(Report(rows:rows.count,completedSteps:accepted,
            heldOrFailedRefusals:refused,geographicResets:geographic,settles:settles,maxError:error)))
    }
}

import Foundation
import TailfinCore

@main struct StrictRenderPhaseFixture {
    struct Case:Encodable {
        let arrival:String
        let latitude,longitude:Double
        let local,wind,initial,hero:[Double]
        let stepTimes:[Double]
        let stepWinds,frames,settleFrame:[Double]
    }
    struct Report:Encodable {
        let cases:[Case]
        let held,invalidInstall,weatherOnlySettle,baseline,resetConsumedExactlyOnce,restoredChart:Int
        let rendered=false
    }
    static func main()throws {
        func v(_ q:SIMD2<Double>)->[Double] {[q.x,q.y]}
        let near:[SIMD2<Double>]=[.init(0,0),.init(46.58,7.98),.init(48.5,179.999),.init(48.5,-179.999),
            .init(-48.5,179.999),.init(-48.5,-179.999),.init(84.6,3.1),.init(-84.6,-30.0),
            .init(24.23,-40.0),.init(-25.1,174.2),.init(12.1,-30),.init(7.17,3.2)]
        var rows=[Case](),held=0,invalid=0,settled=0,baselines=0,resets=0,restored=0
        let seedWind=SIMD2<Double>(20,-14),newWind=SIMD2<Double>(-31.3,17.4)
        let sampleTimes=[-0.25,0,1.0/60,0.09,0.45,0.1,0.25]
        let winds=sampleTimes.enumerated().map { (i,_) in SIMD2(20+Double(i)*2,-14-Double(i)*2) }
        for p in near {
            let anchor=GeoAnchor(latitude:p.x,longitude:p.y)!
            let wrong=GeoAnchor(latitude:p.x,longitude:p.y+0.1)!
            let chart=anchor,mismatched=wrong
            let nearlySame=GeoAnchor(latitude:p.x,longitude:p.y,center:.init(1e-15,0))!
            precondition(chart != nearlySame)
            precondition(chart.tileFraction(world:.zero,zoom:0)==nearlySame.tileFraction(world:.zero,zoom:0))
            precondition(chart.tileFraction(world:SIMD2(repeating:1024),zoom:0)==nearlySame.tileFraction(world:SIMD2(repeating:1024),zoom:0))
            for arrival in [LiveCloudCoordinates.Arrival.geographicOnly,.restoredWeather] {
                var phase=StrictRenderCloudPhase()
                precondition(phase.advance(chart:chart,origin:.zero,seconds:1,wind:seedWind) == .unchanged)
                baselines+=1
                let local=SIMD2<Double>(1125.25,-989.75),origin=SIMD2<Double>(100,-54)
                let geo=anchor.coordinates(at:local)!
                precondition(!phase.install(anchor:anchor,installed:mismatched,local:local,origin:origin,wind:seedWind,arrival:arrival))
                precondition(!phase.needsHistoryReset)
                invalid+=1
                precondition(phase.install(anchor:anchor,installed:chart,local:local,origin:origin,wind:seedWind,arrival:arrival))
                precondition(phase.needsHistoryReset)
                if case .hold=phase.advance(chart:mismatched,origin:origin,seconds:50,wind:seedWind) {held+=1}
                else {preconditionFailure()}
                precondition(!phase.takeHistoryReset(chart:mismatched,origin:origin) && phase.needsHistoryReset)
                precondition(!phase.settle(chart:mismatched,origin:origin,wind:seedWind) && phase.needsHistoryReset)
                if case .hold=phase.advance(chart:chart,origin:.zero,seconds:50,wind:seedWind) {held+=1}
                else {preconditionFailure()}
                precondition(phase.takeHistoryReset(chart:chart,origin:origin))
                precondition(!phase.takeHistoryReset(chart:chart,origin:origin))
                resets+=1
                guard case .source(let initial)=phase.advance(chart:chart,origin:origin,seconds:0,wind:seedWind)
                else {preconditionFailure()}
                var history=[Double](),last=initial
                for (time,wind) in zip(sampleTimes,winds) {
                    guard case .source(let frame)=phase.advance(chart:chart,origin:origin,seconds:time,wind:wind)
                    else {preconditionFailure()}
                    precondition(frame.hero==initial.hero)
                    history+=v(frame.wind)
                    last=frame
                }
                precondition(!phase.install(anchor:wrong,installed:chart,local:local,origin:origin,wind:seedWind,arrival:arrival))
                precondition(!phase.needsHistoryReset)
                precondition(phase.advance(chart:chart,origin:origin,seconds:0,wind:seedWind) == .source(last))
                invalid+=1
                precondition(phase.settle(chart:chart,origin:origin,wind:newWind))
                precondition(phase.takeHistoryReset(chart:chart,origin:origin))
                precondition(!phase.takeHistoryReset(chart:chart,origin:origin))
                settled+=1
                guard case .source(let final)=phase.advance(chart:chart,origin:origin,seconds:0,wind:newWind)
                else {preconditionFailure()}
                precondition(final.hero==initial.hero)
                precondition(phase.held(chart:nearlySame,origin:origin))
                precondition(phase.advance(chart:nearlySame,origin:origin,seconds:0,wind:newWind) == .hold)
                precondition(phase.install(anchor:nearlySame,installed:nearlySame,local:local,origin:origin,wind:seedWind,arrival:arrival))
                precondition(phase.advance(chart:chart,origin:origin,seconds:0,wind:newWind) == .hold)
                precondition(phase.takeHistoryReset(chart:nearlySame,origin:origin))
                precondition(phase.advance(chart:nearlySame,origin:origin,seconds:0,wind:seedWind) == .source(initial))
                restored+=1
                rows.append(.init(arrival:arrival.rawValue,latitude:geo.x,longitude:geo.y,local:v(local),
                    wind:v(seedWind),initial:v(initial.wind),hero:v(initial.hero),stepTimes:sampleTimes,
                    stepWinds:winds.flatMap(v),frames:history,settleFrame:v(final.wind)))
            }
        }
        let encoder=JSONEncoder()
        let report=Report(cases:rows,held:held,invalidInstall:invalid,weatherOnlySettle:settled,baseline:baselines,resetConsumedExactlyOnce:resets,restoredChart:restored)
        FileHandle.standardOutput.write(try encoder.encode(report))
    }
}

import Foundation
import TailfinCore

@main struct TurretFixture {
    typealias Phase=StrictRenderCloudPhase
    struct Operation:Encodable {
        let weather:String
        let raw,seconds:Double
        let top:Double
    }
    struct Report:Encodable {
        let operations:[Operation]
        let holds,heldSettles,untouchedWind,disableControls:Int
        let rendered=false
    }

    static func main()throws {
        let chart=GeoAnchor(latitude:15.3,longitude:46.2)!
        let other=GeoAnchor(latitude:15.3,longitude:46.2,center:.init(1e-15,0))!
        let origin=SIMD2<Double>(-17,114),local=SIMD2<Double>(39,-621)
        var strict=Phase(),control=Phase(),rows=[Operation]()
        var holds=0,heldSettles=0,unchanged=0,disabled=0
        var weather=Weather.goldenCumulus,raw=0.95
        func wind(_ weather:Weather)->SIMD2<Double> {SIMD2(weather.style.windX,weather.style.windZ)}
        func cue()->StrictRenderCloudColumn.Cue {.init(weather:weather,coverage:raw)}
        func top()->Double {strict.renderStyle(chart:chart,origin:origin,weather:weather)?.cloudTop ?? weather.style.cloudTop}
        func noWindChange() {
            precondition(strict.cameraPhase(chart:chart,origin:origin)==control.cameraPhase(chart:chart,origin:origin))
            unchanged+=1
        }
        func record(_ seconds:Double,_ value:Double) {
            rows.append(.init(weather:weather.rawValue,raw:raw,seconds:seconds,top:value))
        }
        func install(_ arrival:LiveCloudCoordinates.Arrival) {
            precondition(strict.install(anchor:chart,installed:chart,local:local,origin:origin,wind:wind(weather),arrival:arrival,column:cue()))
            precondition(control.install(anchor:chart,installed:chart,local:local,origin:origin,wind:wind(weather),arrival:arrival))
            precondition(strict.takeHistoryReset(chart:chart,origin:origin)==control.takeHistoryReset(chart:chart,origin:origin))
            noWindChange()
        }
        func advance(_ seconds:Double) {
            precondition(strict.advance(chart:chart,origin:origin,seconds:seconds,wind:wind(weather),column:cue()) ==
                         control.advance(chart:chart,origin:origin,seconds:seconds,wind:wind(weather)))
            record(seconds,top());noWindChange()
        }
        func settle() {
            precondition(strict.settle(chart:chart,origin:origin,wind:wind(weather),column:cue()))
            precondition(control.settle(chart:chart,origin:origin,wind:wind(weather)))
            precondition(strict.takeHistoryReset(chart:chart,origin:origin)==control.takeHistoryReset(chart:chart,origin:origin))
            noWindChange()
        }
        // Both annotations are 6 rows so oracle slices can bind the exact
        // final observed value without pretending to have sampled past frames.
        func six() {
            for k in 0..<6 {record(0.45,k==5 ? top():0)}
        }

        install(.restoredWeather);six()
        precondition(top()>11000 && top()<11100)
        for _ in 0..<100 {advance(0.45)}
        precondition(abs(top()-11400)<1e-9)
        raw=0.51
        let held=top()
        for i in 0..<20 {
            let active=i%2==0 ? other:chart,offset=i%2==0 ? origin:.zero
            precondition(strict.advance(chart:active,origin:offset,seconds:0.45,wind:wind(weather),column:cue()) == .hold)
            precondition(control.advance(chart:active,origin:offset,seconds:0.45,wind:wind(weather)) == .hold)
            precondition(strict.renderStyle(chart:active,origin:offset,weather:weather)==nil)
            precondition(top()==held);holds+=1
            precondition(!strict.settle(chart:active,origin:offset,wind:wind(weather),column:cue()))
            precondition(top()==held);heldSettles+=1
        }
        settle();six()
        precondition(top()>8700 && top()<8900)
        install(.geographicOnly);record(0,top())
        advance(0.04)
        advance(0)
        advance(-0.5)
        install(.restoredWeather);six()
        weather = .overcastRain;settle();six();advance(0.016)
        precondition(top()==7150)
        weather = .goldenCumulus;raw=0.51;advance(0.016);precondition(top()==8400)
        raw=0.95;advance(0.05)
        precondition(top()>8400)
        // Rejected/unknown chart/phase does not consume a registered preset cue.
        let high=top(),known=strict.cameraPhase(chart:chart,origin:origin)
        precondition(!strict.install(anchor:other,installed:chart,local:local,origin:origin,
                                    wind:wind(weather),arrival:.restoredWeather,column:cue()))
        precondition(strict.cameraPhase(chart:chart,origin:origin)==known && top()==high);disabled+=1
        raw=0.99
        let oldWind=wind(weather)
        precondition(strict.advance(chart:chart,origin:origin,seconds:0.04,wind:oldWind,column:cue()) ==
                     control.advance(chart:chart,origin:origin,seconds:0.04,wind:oldWind))
        precondition(strict.renderStyle(chart:chart,origin:origin,weather:weather)==nil);disabled+=1
        raw=0.95
        let misW=oldWind+SIMD2(0.1,0)
        precondition(strict.advance(chart:chart,origin:origin,seconds:0.05,wind:misW,column:cue()) ==
                     control.advance(chart:chart,origin:origin,seconds:0.05,wind:misW))
        precondition(strict.renderStyle(chart:chart,origin:origin,weather:weather)==nil);disabled+=1
        precondition(strict.advance(chart:chart,origin:origin,seconds:0.05,wind:oldWind,column:cue()) ==
                     control.advance(chart:chart,origin:origin,seconds:0.05,wind:oldWind))
        precondition(strict.renderStyle(chart:chart,origin:origin,weather:weather)==nil);disabled+=1
        weather = .skyClear
        precondition(strict.advance(chart:chart,origin:origin,seconds:0.05,wind:wind(weather),column:cue()) ==
                     control.advance(chart:chart,origin:origin,seconds:0.05,wind:wind(weather)))
        precondition(strict.renderStyle(chart:chart,origin:origin,weather:weather)==nil);disabled+=1
        weather = .goldenCumulus
        precondition(strict.advance(chart:chart,origin:origin,seconds:0.05,wind:wind(weather),column:cue()) ==
                     control.advance(chart:chart,origin:origin,seconds:0.05,wind:wind(weather)))
        precondition(top()>8400);disabled+=1;noWindChange()
        let out=Report(operations:rows,holds:holds,heldSettles:heldSettles,untouchedWind:unchanged,disableControls:disabled)
        FileHandle.standardOutput.write(try JSONEncoder().encode(out))
    }
}

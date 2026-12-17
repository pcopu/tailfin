import Foundation
import TailfinCore

/// Portable, optional proof of the original exterior rain simulation clock.
/// No caller in the live renderer: precipitation lighting and visibility are
/// deliberately withheld. This is not a windshield, vapor, or sensor clock.
struct StrictExteriorRainClock {
    typealias Phase=StrictRenderCloudPhase.CameraPhase
    enum Prelude {case none,geographic,weather}
    struct Candidate {
        let scroll:SIMD3<Double>
        fileprivate let serial,prior:UInt64
        fileprivate let command:ObjectIdentifier
        fileprivate let after:Phase
        fileprivate let elapsed:Double
        fileprivate let weather:Weather
    }
    private var completed:Candidate?
    private var lastFinished:UInt64=0
    var scroll:SIMD3<Double>? {completed?.scroll}

    static func next(_ scroll:SIMD3<Double>,seconds:Double,wind:SIMD2<Double>)->SIMD3<Double>? {
        guard seconds.isFinite,seconds>=0,wind.x.isFinite,wind.y.isFinite else {return nil}
        let dt=min(seconds,0.1),span=FlightPrecipitation.rainBox*8
        var moved=scroll+SIMD3(-wind.x,-9,-wind.y)*dt
        for k in 0..<3 {
            guard moved[k].isFinite else {return nil}
            let n=span[k]
            moved[k]=((moved[k].truncatingRemainder(dividingBy:n)+n).truncatingRemainder(dividingBy:n))
        }
        return moved
    }

    func stage(strict:Bool,serial:UInt64,command:ObjectIdentifier,before:Phase?,after:Phase?,
               weather:Weather,seconds:Double,elapsed:Double,prelude:Prelude)->Candidate? {
        guard strict,serial>lastFinished,elapsed.isFinite,elapsed>=0,
              let before,let after else {return nil}
        let style=weather.style,wind=SIMD2(style.windX,style.windZ)
        guard before.next(seconds:seconds,wind:wind)==after else {return nil}
        let prior=completed?.serial ?? 0
        var start=completed?.scroll ?? .zero,settles=0
        switch prelude {
        case .geographic:
            if let completed {
                guard completed.after.revision<UInt64.max,before.revision==completed.after.revision+1,
                      elapsed==seconds || completed.elapsed+seconds==elapsed else {return nil}
            } else if elapsed != seconds {return nil}
            guard let original=before.geographicArrival(wind:wind) else {return nil}
            start = .zero;settles=original.count
        case .weather:
            guard let completed,completed.elapsed+seconds==elapsed,
                  let original=completed.after.weatherSettle(wind:wind),original.after==before else {return nil}
            settles=original.samples.count
        case .none:
            guard let completed,completed.after==before,completed.weather==weather,
                  completed.elapsed+seconds==elapsed else {return nil}
        }

        // Weather-only updates move the wrapped particle box even if the
        // preset is dry or weather effects hide every particle.
        for _ in 0..<settles {
            guard let next=Self.next(start,seconds:0.45,wind:wind) else {return nil}
            start=next
        }
        guard let next=Self.next(start,seconds:seconds,wind:wind) else {return nil}
        return Candidate(scroll:next,serial:serial,prior:prior,command:command,
                         after:after,elapsed:elapsed,weather:weather)
    }

    @discardableResult mutating func finish(_ candidate:Candidate,serial:UInt64,command:ObjectIdentifier,
                                            after:Phase?,completed ok:Bool)->Bool {
        guard serial>lastFinished,serial==candidate.serial,command==candidate.command,
              candidate.prior==(completed?.serial ?? 0) else {return false}
        lastFinished=serial
        guard ok,after==candidate.after else {return false}
        completed=candidate
        return true
    }
}

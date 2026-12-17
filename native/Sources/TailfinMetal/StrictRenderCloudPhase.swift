import Foundation
import TailfinCore

/// Optional, render-only geographic phase for an accepted strict scene.
/// This owns neither the flight clock nor the sensor/icing cloud field.
struct StrictRenderCloudPhase {
    // GeoAnchor equality checks the immutable coefficients and local centre,
    // not rounded samples of the projection or a geographic tolerance.
    typealias Chart=GeoAnchor

    struct Sample:Equatable {
        let wind,hero:SIMD2<Double>
    }

    enum Choice:Equatable {
        case unchanged
        case source(Sample)
        case hold
    }

    private struct Committed {
        let chart:Chart
        let renderOrigin:SIMD2<Double>
        var phase:LiveCloudCoordinates
    }

    private var committed:Committed?
    private(set) var needsHistoryReset=false

    /// Only a committed navigation/restoration invokes this. A candidate that
    /// cannot establish the same installed chart leaves the active state alone.
    @discardableResult mutating func install(anchor:GeoAnchor,installed:Chart?,local:SIMD2<Double>,
                                            origin:SIMD2<Double>,wind:SIMD2<Double>,
                                            arrival:LiveCloudCoordinates.Arrival)->Bool {
        guard anchor==installed,
              let location=anchor.coordinates(at:local),
              let phase=LiveCloudCoordinates(location:location,local:local,renderOrigin:origin,
                  weatherWind:wind,arrival:arrival),phase.offset(renderOrigin:origin) != nil
        else {return false}
        committed=Committed(chart:anchor,renderOrigin:origin,phase:phase)
        needsHistoryReset=true
        return true
    }

    func held(chart:Chart?,origin:SIMD2<Double>)->Bool {
        committed.map {$0.chart != chart || $0.renderOrigin != origin} ?? false
    }

    // Weather-only settling uses the original six clamped advances. It does
    // not advance or reset the simulation clock or the independent body field.
    @discardableResult mutating func settle(chart:Chart?,origin:SIMD2<Double>,wind:SIMD2<Double>)->Bool {
        guard var old=committed,!held(chart:chart,origin:origin),wind.x.isFinite,wind.y.isFinite else {return false}
        old.phase.settle(wind:wind)
        guard old.phase.offset(renderOrigin:origin) != nil else {return false}
        committed=old
        needsHistoryReset=true
        return true
    }

    @discardableResult mutating func takeHistoryReset(chart:Chart?,origin:SIMD2<Double>)->Bool {
        guard needsHistoryReset,!held(chart:chart,origin:origin) else {return false}
        needsHistoryReset=false
        return true
    }

    mutating func advance(chart:Chart?,origin:SIMD2<Double>,seconds:Double,wind:SIMD2<Double>)->Choice {
        guard var old=committed else {return .unchanged}
        guard !held(chart:chart,origin:origin) else {return .hold}
        old.phase.advance(seconds:seconds,wind:wind)
        guard let value=old.phase.offset(renderOrigin:origin) else {return .hold}
        committed=old
        return .source(.init(wind:value,hero:old.phase.hero))
    }
}

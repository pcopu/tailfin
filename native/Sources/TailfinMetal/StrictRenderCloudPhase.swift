import Foundation
import TailfinCore

/// Optional, render-only geographic phase for an accepted strict scene.
/// This owns neither the flight clock nor the sensor/icing cloud field.
struct StrictRenderCloudPhase {
    // GeoAnchor equality checks the immutable coefficients and local centre,
    // not rounded samples of the projection or a geographic tolerance.
    typealias Chart=GeoAnchor

    struct Sample:Equatable,Sendable {
        let wind,hero:SIMD2<Double>
        // Set only for a certified CPU measurement; never alters frame wind.
        var certifiedTop:Double?=nil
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
        var revision:UInt64
        let arrivalWind:SIMD2<Double>
        var column:StrictRenderCloudColumn
    }

    private var committed:Committed?
    private(set) var needsHistoryReset=false

    /// Only a committed navigation/restoration invokes this. A candidate that
    /// cannot establish the same installed chart leaves the active state alone.
    @discardableResult mutating func install(anchor:GeoAnchor,installed:Chart?,local:SIMD2<Double>,
                                            origin:SIMD2<Double>,wind:SIMD2<Double>,
                                            arrival:LiveCloudCoordinates.Arrival,
                                            column:StrictRenderCloudColumn.Cue?=nil)->Bool {
        guard anchor==installed,
              let location=anchor.coordinates(at:local),
              let phase=LiveCloudCoordinates(location:location,local:local,renderOrigin:origin,
                  weatherWind:wind,arrival:arrival),phase.offset(renderOrigin:origin) != nil
        else {return false}
        let revision=(committed?.revision ?? 0)&+1
        // Source geographic reset moves phase and hero, not the previous
        // column style; a new preset resets its own filter when it advances.
        var nextColumn=committed?.column ?? StrictRenderCloudColumn()
        if arrival == .restoredWeather {
            for _ in 0..<phase.seed.settleSteps {
                nextColumn.advance(column,seconds:phase.seed.requestedStep,wind:wind)
            }
        } else {nextColumn.advance(column,seconds:0,wind:wind)}
        committed=Committed(chart:anchor,renderOrigin:origin,phase:phase,revision:revision,arrivalWind:wind,column:nextColumn)
        needsHistoryReset=true
        return true
    }

    func held(chart:Chart?,origin:SIMD2<Double>)->Bool {
        committed.map {$0.chart != chart || $0.renderOrigin != origin} ?? false
    }

    // Weather-only settling uses the original six clamped advances. It does
    // not advance or reset the simulation clock or the independent body field.
    @discardableResult mutating func settle(chart:Chart?,origin:SIMD2<Double>,wind:SIMD2<Double>,
                                            column:StrictRenderCloudColumn.Cue?=nil)->Bool {
        guard var old=committed,!held(chart:chart,origin:origin),wind.x.isFinite,wind.y.isFinite else {return false}
        old.phase.settle(wind:wind)
        guard old.phase.offset(renderOrigin:origin) != nil else {return false}
        for _ in 0..<old.phase.seed.settleSteps {
            old.column.advance(column,seconds:old.phase.seed.requestedStep,wind:wind)
        }
        old.revision &+= 1
        committed=old
        needsHistoryReset=true
        return true
    }

    @discardableResult mutating func takeHistoryReset(chart:Chart?,origin:SIMD2<Double>)->Bool {
        guard needsHistoryReset,!held(chart:chart,origin:origin) else {return false}
        needsHistoryReset=false
        return true
    }

    mutating func advance(chart:Chart?,origin:SIMD2<Double>,seconds:Double,wind:SIMD2<Double>,
                          column:StrictRenderCloudColumn.Cue?=nil)->Choice {
        guard var old=committed else {return .unchanged}
        guard !held(chart:chart,origin:origin) else {return .hold}
        old.phase.advance(seconds:seconds,wind:wind)
        guard let value=old.phase.offset(renderOrigin:origin) else {return .hold}
        old.column.advance(column,seconds:seconds,wind:wind)
        committed=old
        return .source(.init(wind:value,hero:old.phase.hero))
    }

    func renderStyle(chart:Chart?,origin:SIMD2<Double>,weather:Weather)->WeatherStyle? {
        guard !held(chart:chart,origin:origin) else {return nil}
        return committed?.column.override(for:weather)
    }
}

// Read-only input binding for the isolated camera-exposure witness. None of
// this changes the renderer phase or needs an aircraft cloud reading.
extension StrictRenderCloudPhase {
    struct CameraPhase: Equatable, Sendable {
        let chart:Chart
        let origin:SIMD2<Double>
        let sample:Sample
        let revision:UInt64
        let arrivalWind:SIMD2<Double>
        fileprivate let coordinates:LiveCloudCoordinates
        fileprivate let column:StrictRenderCloudColumn

        func knownTop(for weather:Weather)->Double? {column.knownTop(for:weather)}

        // Reuse the actual scheduled state machine on a copy. No state in
        // the live cloud/flight phase is changed by an optical witness.
        func replayTops(_ cue:StrictRenderCloudColumn.Cue,seconds:Double,wind:SIMD2<Double>,
                        count:Int)->[Double]? {
            guard count>0,count<=6,column.knownPreset != nil else {return nil}
            var copy=column,tops=[Double]()
            for _ in 0..<count {
                copy.advance(cue,seconds:seconds,wind:wind)
                guard let top=copy.knownTop(for:cue.weather) else {return nil}
                tops.append(top)
            }
            return tops
        }

        static func == (lhs:Self,rhs:Self)->Bool {
            lhs.chart==rhs.chart && lhs.origin==rhs.origin && lhs.sample==rhs.sample && lhs.revision==rhs.revision && lhs.arrivalWind==rhs.arrivalWind &&
            lhs.coordinates.localAtReset==rhs.coordinates.localAtReset &&
            lhs.coordinates.arrival==rhs.coordinates.arrival
        }

        func next(seconds:Double,wind:SIMD2<Double>)->Self? {
            guard seconds.isFinite,seconds>=0,wind.x.isFinite,wind.y.isFinite else {return nil}
            var state=coordinates
            state.advance(seconds:seconds,wind:wind)
            guard let offset=state.offset(renderOrigin:origin) else {return nil}
            return .init(chart:chart,origin:origin,sample:.init(wind:offset,hero:state.hero),revision:revision,arrivalWind:arrivalWind,coordinates:state,column:column)
        }

        func weatherSettle(wind:SIMD2<Double>)->(samples:[Sample],after:Self)? {
            guard wind.x.isFinite,wind.y.isFinite,revision<UInt64.max else {return nil}
            var state=coordinates
            let offsets=state.settle(wind:wind,observingRenderOrigin:origin)
            guard offsets.count==6,let offset=offsets.last else {return nil}
            let samples=offsets.map {Sample(wind:$0,hero:state.hero)}
            return (samples,.init(chart:chart,origin:origin,sample:.init(wind:offset,hero:state.hero),
                                  revision:revision+1,arrivalWind:arrivalWind,coordinates:state,column:column))
        }

        /// Only the original sequence that ends at the installed arrival is
        /// eligible. A phase already used by a flight tick cannot masquerade
        /// as a fresh restore.
        func geographicArrival(wind:SIMD2<Double>)->[Sample]? {
            let state=coordinates
            let initial=state.arrival == .restoredWeather ? state.seed.wind:state.seed.geographic
            let span=state.seed.weatherTextureSpan
            // Verify the exact installation arithmetic, not rounded
            // agreement between cumulative additions and the stored phase.
            guard wind==arrivalWind,sample.wind==(initial/span)*span-state.localAtReset else {return nil}
            if state.arrival == .geographicOnly {return []}
            let frames=state.arrivalSamples(wind:wind,renderOrigin:origin).map {
                Sample(wind:$0,hero:state.hero)
            }
            return frames.count==6 ? frames:nil
        }
    }

    func cameraPhase(chart:Chart?,origin:SIMD2<Double>)->CameraPhase? {
        guard let active=committed,!held(chart:chart,origin:origin),
              let offset=active.phase.offset(renderOrigin:origin) else {return nil}
        return .init(chart:active.chart,origin:origin,sample:.init(wind:offset,hero:active.phase.hero),
                     revision:active.revision,arrivalWind:active.arrivalWind,coordinates:active.phase,column:active.column)
    }
}

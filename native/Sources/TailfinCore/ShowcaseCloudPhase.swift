// Geographic cloud coordinates and per-cue settle steps from Felix Yang's MIT
// Tailfin atmosphere-system.ts / scene-director.ts, separate from flight time.
import Foundation

public enum ShowcaseCloudPhase {
    public struct Sample: Encodable, Sendable, Equatable {
        public let wind,hero:SIMD2<Double>
    }
    public struct Frame: Encodable, Sendable, Equatable {
        public let warmup:[Sample]
        public let picture:Sample
        public let automaticSettles,manualSettles:Int
        public let resetSettles:Int?
        public let reset:Bool
        public let conditions:Landmark.Conditions
    }
    public struct Landmark:Sendable {
        public let geographic:SIMD2<Double>
        public struct Conditions:Encodable,Sendable,Equatable {
            public let weather:Weather
            public let coverage:Double
            public let sun:SIMD2<Double>
            public init(weather:Weather,coverage:Double,sun:SIMD2<Double>) {
                self.weather=weather;self.coverage=coverage;self.sun=sun
            }
            enum CodingKeys:String,CodingKey {case weather,coverage,sun}
            public func encode(to encoder:any Encoder)throws {
                var c=encoder.container(keyedBy:CodingKeys.self)
                try c.encode(weather.rawValue,forKey:.weather)
                try c.encode(coverage,forKey:.coverage)
                try c.encode([sun.x,sun.y],forKey:.sun)
            }
        }
        public let automatic:Conditions?
        public init(geographic:SIMD2<Double>,automatic:Conditions?=nil) {
            self.geographic=geographic;self.automatic=automatic
        }
    }
    // One explicit geographic command per covering cut. Never guess the
    // startup origin or an unsupported region. Bind conditions in cue order.
    public static func prepare(_ plan:ShowcasePlan, sequence:[ShowcaseDirector.Step],
                               landmark:(ShowcaseDirector.Location)throws->Landmark)throws->[Frame] {
        guard sequence.count==plan.total else {throw ShowcasePlan.Issue.plan}
        var axis:LiveCloudCoordinates?,policy=AtlasWeatherPolicy(),weather=Weather.goldenCumulus
        var coverage=0.51,sun=SIMD2(12.0,318.0)
        var results=[Frame](),heroSpawn=SIMD2<Double>.zero
        func wind(_ weather:Weather)->SIMD2<Double> {
            let style=weather.style
            return SIMD2(style.windX,style.windZ)
        }
        for step in sequence {
            let shot=try plan.frame(step.frame.index)
            var automaticSettles=0,manualSettles=0,resetSettles:Int?,reset=false
            for cue in shot.cues {
                switch cue.call {
                case "overfly":
                    guard !reset,let id=cue.args?.first?.string,
                          let lens=cue.args?.last?.number,[6,7].contains(lens)
                    else {throw ShowcasePlan.Issue.unsupported}
                    let place=try landmark(.overfly(id,lens==6 ? .survey:.formation))
                    let automatic=policy.arrive(.atlasDestination)
                    if automatic {
                        guard let conditions=place.automatic else {throw ShowcasePlan.Issue.unsupported}
                        weather=conditions.weather;coverage=conditions.coverage;sun=conditions.sun
                        automaticSettles+=1
                    }
                    guard let coordinate=LiveCloudCoordinates(location:place.geographic,local:.zero,renderOrigin:.zero,
                                                               weatherWind:wind(weather),
                                                               arrival:automatic ? .restoredWeather:.geographicOnly)
                    else {throw ShowcasePlan.Issue.detail}
                    axis=coordinate;heroSpawn = .zero;reset=true
                case "setAtlasWeather":
                    guard let value=cue.args?.first,case .boolean(let on)=value
                    else {throw ShowcasePlan.Issue.unsupported}
                    policy.chooseAutomatically(on)
                case "setWeather":
                    guard let value=cue.args?.first?.string,let preset=Weather(rawValue:value)
                    else {throw ShowcasePlan.Issue.unsupported}
                    policy.editConditions();weather=preset
                    if axis != nil {_=axis?.settle(wind:wind(weather));manualSettles+=1}
                case "setTimeOfDay":
                    guard let y=cue.args?.first?.number else {throw ShowcasePlan.Issue.unsupported}
                    sun.x=min(65,max(-12,y))
                    if cue.args?.count==2,let x=cue.args?.last?.number {
                        sun.y=(x.truncatingRemainder(dividingBy:360)+360).truncatingRemainder(dividingBy:360)
                    }
                    policy.editConditions()
                case "setCloudCoverage":
                    guard let raw=cue.args?.first?.number else {throw ShowcasePlan.Issue.unsupported}
                    coverage=min(0.95,max(0.05,raw));policy.editConditions()
                case "setRegion", "teleportToLocation":
                    // Basic original teleports never request automatic Atlas weather.
                    guard !reset else {throw ShowcasePlan.Issue.unsupported}
                    let geographic:SIMD2<Double>
                    if cue.call=="setRegion" {
                        guard let text=cue.args?.first?.string,let location=ShowcaseDirector.Location.regional(text)
                        else {throw ShowcasePlan.Issue.unsupported}
                        geographic=try landmark(location).geographic
                    } else {
                        geographic=try ShowcaseDirector.Fix.from(cue.args ?? []).geographic
                    }
                    guard let coordinate=LiveCloudCoordinates(location:geographic,local:.zero,renderOrigin:.zero,
                                                               weatherWind:wind(weather),arrival:.geographicOnly)
                    else {throw ShowcasePlan.Issue.detail}
                    axis=coordinate;heroSpawn = .zero;reset=true
                case "reset":
                    guard !reset else {throw ShowcasePlan.Issue.unsupported}
                    let alpine=FlightRegion.swissAlps
                    policy=AtlasWeatherPolicy()
                    weather = .goldenCumulus;coverage=0.51;sun=SIMD2(12,318)
                    // The original reset's chart is unchanged by the nonzero
                    // regional spawn; only the hero point adds that spawn.
                    guard let coordinate=LiveCloudCoordinates(location:alpine.reference,local:.zero,renderOrigin:.zero,
                                                               weatherWind:wind(weather),arrival:.restoredWeather)
                    else {throw ShowcasePlan.Issue.detail}
                    axis=coordinate;heroSpawn=alpine.spawn;reset=true;resetSettles=1
                default:
                    break
                }
            }
            guard reset==step.frame.relocate,var current=axis
            else {throw ShowcasePlan.Issue.unsupported}
            func tick(_ seconds:Double)throws->Sample {
                current.advance(seconds:seconds,wind:wind(weather))
                guard let offset=current.offset(renderOrigin:.zero) else {throw ShowcasePlan.Issue.detail}
                return Sample(wind:offset,hero:current.hero+heroSpawn)
            }
            var warmup=[Sample]()
            for _ in 0..<step.frame.warmup {warmup.append(try tick(step.frame.warmupDt))}
            let picture=try tick(step.frame.dt)
            axis=current
            results.append(Frame(warmup:warmup,picture:picture,automaticSettles:automaticSettles,
                                 manualSettles:manualSettles,resetSettles:resetSettles,reset:reset,
                                 conditions:.init(weather:weather,coverage:coverage,sun:sun)))
        }
        return results
    }
}

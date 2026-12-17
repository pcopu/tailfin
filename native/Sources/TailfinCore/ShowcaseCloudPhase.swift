// Geographic cloud coordinates and per-cue settle steps from Felix Yang's MIT
// Tailfin atmosphere-system.ts / scene-director.ts, separate from flight time.
import Foundation

public enum ShowcaseCloudPhase {
    public struct Sample: Encodable, Sendable, Equatable {
        public let wind,hero:SIMD2<Double>
        public let cloudTop:Double
    }
    /// The original aircraft reads the previous atmospheric state before
    /// flight. The distinct post-step sample drives the rendered atmosphere.
    public struct BodyProbe: Encodable,Sendable,Equatable {
        public let phase:Sample
        public let cloudTop:Double
    }
    /// Ordered pre-draw camera atmosphere work, separate from body physics or
    /// the post-step mounted eye. A settle with an unbound origin may not be
    /// sampled from an arbitrary camera: the consumer must prove the input.
    public struct CameraCue:Encodable,Sendable,Equatable {
        public enum Kind:String,Encodable,Sendable {case geographicReset, settle}
        public let kind:Kind
        public let seconds:Double?
        public let sample:Sample?
        public let conditions:Landmark.Conditions?
        static let geographicReset=Self(kind:.geographicReset,seconds:nil,sample:nil,conditions:nil)
    }
    public struct Frame: Encodable, Sendable, Equatable {
        public let warmup:[Sample]
        public let picture:Sample
        public let beforeWarmup:[BodyProbe]
        public let beforePicture:BodyProbe
        public let cameraCues:[CameraCue]
        public let automaticSettles,manualSettles:Int
        public let resetSettles:Int?
        public let explicitHistoryReset:Bool?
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
    /// Lazily owns the exact source procedural textures only for a body
    /// sample in an ordinary cloud column. Clear, out-of-layer and IMC
    /// shortcuts are the same as the original CPU probe.
    public struct BodyDensity {
        private var field:CloudField?,moisture:CloudMoisture?
        public init() {}
        public mutating func sample(at point:SIMD3<Double>,weather:Weather,coverage:Double,probe:BodyProbe)->Double {
            guard point.x.isFinite,point.y.isFinite,point.z.isFinite,
                  weather != .skyClear,coverage>0.005 else {return 0}
            let style=weather.style.withCloudTop(probe.cloudTop)
            if style.imcCoreStrength>0.85 {return 0.96}
            guard point.y>=style.cloudBase-360,point.y<=style.cloudTop+160 else {return 0}
            if field==nil {field=CloudField();moisture=CloudMoisture()}
            guard let field,let moisture else {return 0}
            let env=FlightAtmosphere(weather:weather,cloudsVisible:true,weatherEffects:true,cockpit:false,
                                     rawCoverage:coverage,altitude:point.y,sunElevation:0,styleOverride:style)
            let wind=probe.phase.wind
            return field.flightDensity(at:point+SIMD3(wind.x,0,wind.y),enabled:env.enabled,style:style,
                                       coverage:env.coverage,hero:probe.phase.hero,heroStrength:env.heroClearance,
                                       moisture:moisture)
        }
    }

    // One explicit geographic command per covering cut. Never guess the
    // startup origin or an unsupported region. Bind conditions in cue order.
    public static func prepare(_ plan:ShowcasePlan, sequence:[ShowcaseDirector.Step],
                               landmark:(ShowcaseDirector.Location)throws->Landmark)throws->[Frame] {
        guard sequence.count==plan.total else {throw ShowcasePlan.Issue.plan}
        var axis:LiveCloudCoordinates?,policy=AtlasWeatherPolicy(),weather=Weather.goldenCumulus
        var coverage=0.51,sun=SIMD2(12.0,318.0)
        var results=[Frame](),heroSpawn=SIMD2<Double>.zero,turrets=LiveCloudTurrets()
        var cloudTop=weather.style.cloudTop
        func advanceStyle(_ seconds:Double) {
            cloudTop=turrets.advance(weather:weather,rawCoverage:coverage,seconds:seconds).cloudTop
        }
        func settleStyle(offsets:[SIMD2<Double>]?,hero:SIMD2<Double>?,events:inout [CameraCue])throws {
            guard offsets==nil || offsets?.count==6 else {throw ShowcasePlan.Issue.detail}
            let conditions=Landmark.Conditions(weather:weather,coverage:coverage,sun:sun)
            for i in 0..<6 {
                advanceStyle(0.45)
                let measured:Sample?
                if let offsets,let hero {measured=Sample(wind:offsets[i],hero:hero,cloudTop:cloudTop)}
                else {measured=nil}
                events.append(CameraCue(kind:.settle,seconds:0.1,sample:measured,conditions:conditions))
            }
        }
        func wind(_ weather:Weather)->SIMD2<Double> {
            let style=weather.style
            return SIMD2(style.windX,style.windZ)
        }
        for step in sequence {
            let shot=try plan.frame(step.frame.index)
            var automaticSettles=0,manualSettles=0,resetSettles:Int?,reset=false,explicitHistoryReset=false
            var cameraCues=[CameraCue]()
            for cue in shot.cues {
                // Repeated calls still invalidate cloud history without
                // resetting the camera or starting a new sample sequence.
                if cue.shot != nil {explicitHistoryReset=true}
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
                    cameraCues.append(.geographicReset)
                    if automatic {
                        let offsets=coordinate.arrivalSamples(wind:wind(weather),renderOrigin:.zero)
                        try settleStyle(offsets:offsets,hero:coordinate.hero,events:&cameraCues)
                    }
                case "setAtlasWeather":
                    guard let value=cue.args?.first,case .boolean(let on)=value
                    else {throw ShowcasePlan.Issue.unsupported}
                    policy.chooseAutomatically(on)
                case "setWeather":
                    guard let value=cue.args?.first?.string,let preset=Weather(rawValue:value)
                    else {throw ShowcasePlan.Issue.unsupported}
                    policy.editConditions();weather=preset
                    let offsets=axis?.settle(wind:wind(weather),observingRenderOrigin:.zero)
                    let hero=axis.map {$0.hero+heroSpawn}
                    if offsets != nil {manualSettles+=1}
                    try settleStyle(offsets:offsets,hero:hero,events:&cameraCues)
                case "setTimeOfDay":
                    guard let y=cue.args?.first?.number else {throw ShowcasePlan.Issue.unsupported}
                    let prior=sun
                    sun.x=min(65,max(-12,y))
                    if cue.args?.count==2,let x=cue.args?.last?.number {
                        sun.y=(x.truncatingRemainder(dividingBy:360)+360).truncatingRemainder(dividingBy:360)
                    }
                    if LiveCloudHistoryConditions.solarReset(from:prior,to:sun) {explicitHistoryReset=true}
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
                    cameraCues.append(.geographicReset)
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
                    cameraCues.append(.geographicReset)
                    let offsets=coordinate.arrivalSamples(wind:wind(weather),renderOrigin:.zero)
                    try settleStyle(offsets:offsets,hero:coordinate.hero+heroSpawn,events:&cameraCues)
                default:
                    break
                }
            }
            guard reset==step.frame.relocate,var current=axis
            else {throw ShowcasePlan.Issue.unsupported}
            func sample()throws->Sample {
                guard let offset=current.offset(renderOrigin:.zero) else {throw ShowcasePlan.Issue.detail}
                return Sample(wind:offset,hero:current.hero+heroSpawn,cloudTop:cloudTop)
            }
            func tick(_ seconds:Double)throws->Sample {
                current.advance(seconds:seconds,wind:wind(weather));advanceStyle(seconds)
                return try sample()
            }
            // Same zero-step update after authored changes, without movement.
            advanceStyle(0)
            var warmup=[Sample](),beforeWarmup=[BodyProbe]()
            for _ in 0..<step.frame.warmup {
                beforeWarmup.append(.init(phase:try sample(),cloudTop:cloudTop))
                warmup.append(try tick(step.frame.warmupDt))
            }
            let beforePicture=BodyProbe(phase:try sample(),cloudTop:cloudTop)
            let picture=try tick(step.frame.dt)
            axis=current
            results.append(Frame(warmup:warmup,picture:picture,beforeWarmup:beforeWarmup,beforePicture:beforePicture,
                                 cameraCues:cameraCues,automaticSettles:automaticSettles,
                                 manualSettles:manualSettles,resetSettles:resetSettles,
                                 explicitHistoryReset:explicitHistoryReset ? true:nil,reset:reset,
                                 conditions:.init(weather:weather,coverage:coverage,sun:sun)))
        }
        return results
    }
}

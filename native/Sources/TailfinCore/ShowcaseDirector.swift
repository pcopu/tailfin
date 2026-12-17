// The original manual recorder protocol, portable and independent of the renderer.
import Foundation

public struct ShowcaseDirector {
    public enum Location:Sendable,Equatable {
        case region(FlightRegion)
        case openOcean
        case coordinate(Fix)
        case alpineReset
        case overfly(String,LocalAtlas.Mode)
        public var id:String {
            switch self {
            case .region(let r):
                return [FlightRegion.swissAlps:"jungfrau-swiss-alps",.norwegianFjords:"geirangerfjord",.sanFranciscoBay:"golden-gate-sf-bay"][r]!
            case .openOcean: return "bora-bora"
            case .coordinate: return "coordinate"
            case .alpineReset: return "jungfrau-swiss-alps"
            case .overfly(let id,_): return id
            }
        }
        public var isOverfly:Bool {if case .overfly=self {return true};return false}
        public var fix:Fix? {if case .coordinate(let fix)=self {return fix};return nil}
        public static func regional(_ region:String)->Self? {
            if region=="open-ocean" {return .openOcean}
            return FlightRegion(rawValue:region).map(Self.region)
        }
    }
    public struct Fix:Sendable,Equatable {
        public let geographic:SIMD2<Double>
        public let heading:Double
        public let recommendedAltitude:Double?
        static func from(_ values:[ShowcasePlan.Value])throws->Self {
            guard values.count==1,case .object(let row)=values[0],
                  let lat=row["lat"]?.number,let lon=row["lon"]?.number
            else {throw ShowcasePlan.Issue.unsupported}
            let wrapped=((lon+180).truncatingRemainder(dividingBy:360)+360).truncatingRemainder(dividingBy:360)-180
            return .init(geographic:SIMD2(lat,wrapped),
                         heading:(row["headingDeg"]?.number ?? 335).truncatingRemainder(dividingBy:360),
                         recommendedAltitude:row["recommendedAltM"]?.number)
        }
    }
    public struct Frame:Encodable {
        public let index,shot:Int
        public let cut,relocate:Bool
        public let span:Double?
        public let location:String
        public let heading:[Double]
        public let weather,aircraft:String
        public let coverage,elapsed,dt,warmupStart,warmupDt:Double
        public let warmup:Int
        public let actions:[String]
        public let sample:Int
        public let timeScale:Double
        public let cameraReset,absoluteCockpitLook:Bool

        public func resolvingAtmosphere(_ bound:ShowcaseCloudPhase.Landmark.Conditions?)->Self {
            guard let bound else {return self}
            return .init(index:index,shot:shot,cut:cut,relocate:relocate,span:span,location:location,
                         heading:[bound.sun.x,bound.sun.y],weather:bound.weather.rawValue,aircraft:aircraft,
                         coverage:bound.coverage,elapsed:elapsed,dt:dt,warmupStart:warmupStart,warmupDt:warmupDt,
                         warmup:warmup,actions:actions,sample:sample,timeScale:timeScale,
                         cameraReset:cameraReset,absoluteCockpitLook:absoluteCockpitLook)
        }
    }
    public enum Command {
        case shot(FlightCameraMode), relocation(FlightCameraMode?), resetAlpine
        case cockpitLook(yaw:Double,pitch:Double), autopilot(Bool), flaps(Double), altitude(Double)
    }
    public struct Step {
        public let frame:Frame
        public let shot:FlightCameraMode
        public let location:Location
        public let profile:FlightAirframe
        public let weather:Weather
        public let sun:SIMD2<Double>
        public let coverage:Double
        public let pointers:[ShowcasePlan.Pointer]
        public let commands:[Command]
    }

    public static func compile(_ plan:ShowcasePlan,sourceAtmosphere:Bool=false)throws->[Step] {
        guard plan.total<=7200,var shot=FlightCameraMode(rawValue:plan.initialShot) else {throw ShowcasePlan.Issue.plan}
        var profile=FlightAirframe.light,weather=Weather.goldenCumulus
        var location=Location.region(.swissAlps),coverage=0.51,sun=SIMD2(12.0,318.0)
        var elapsed=12/Double(plan.fps)
        var output=[Step](),scale=1.0
        for index in 0..<plan.total {
            let frame=try plan.frame(index)
            var relocate=index==0,actions=[String](),commands=[Command]()
            var cameraReset=index==0,absoluteLook=false
            func select(_ new:FlightCameraMode) {
                if shot != new {cameraReset=true;absoluteLook=false}
                shot=new
            }
            for cue in frame.cues {
                if let id=cue.shot,let mode=FlightCameraMode(rawValue:id) {
                    select(mode);actions.append("setShot");commands.append(.shot(mode))
                }
                if let call=cue.call {
                    actions.append(call)
                    let args=cue.args ?? []
                    switch call {
                    case "setRegion":
                        guard let text=args.first?.string,let destination=Location.regional(text) else {throw ShowcasePlan.Issue.unsupported}
                        location=destination;relocate=true;cameraReset=true
                        commands.append(.relocation(nil))
                    case "overfly":
                        guard let id=args.first?.string else {throw ShowcasePlan.Issue.unsupported}
                        let mode:LocalAtlas.Mode=args.last?.number==6 ? .survey:.formation
                        location = .overfly(id,mode);select(mode == .survey ? .survey:.formation);relocate=true
                        cameraReset=true;absoluteLook=false;commands.append(.relocation(shot))
                    case "teleportToLocation":
                        location = .coordinate(try Fix.from(args));relocate=true;cameraReset=true
                        commands.append(.relocation(nil))
                    case "reset":
                        // Original recorder returns to the stock regional circuit,
                        // not to the Atlas destination's separate launch chart.
                        location = .alpineReset;relocate=true;cameraReset=true;absoluteLook=false
                        shot = .chase
                        weather = .goldenCumulus;coverage=0.51;sun=SIMD2(12,318)
                        commands.append(.resetAlpine)
                    case "setAircraft":
                        guard index==0,let id=args.first?.string else {throw ShowcasePlan.Issue.unsupported}
                        if id=="sr22t" {profile = .light} else if id=="a350-1000" {profile = .heavy} else {throw ShowcasePlan.Issue.unsupported}
                    case "setAtlasWeather":
                        // This authored cue has meaning only for the covered
                        // original atmosphere/timeline, never the legacy mode.
                        guard sourceAtmosphere else {throw ShowcasePlan.Issue.unsupported}
                    case "setWeather":
                        guard let id=args.first?.string,let next=Weather(rawValue:id) else {throw ShowcasePlan.Issue.unsupported}
                        weather=next
                    case "setTimeOfDay":
                        guard let elev=args.first?.number else {throw ShowcasePlan.Issue.unsupported}
                        sun.x=min(65,max(-12,elev))
                        if args.count==2,let az=args.last?.number {
                            sun.y=(az.truncatingRemainder(dividingBy:360)+360).truncatingRemainder(dividingBy:360)
                        }
                    case "setCloudCoverage":
                        guard let value=args.first?.number else {throw ShowcasePlan.Issue.unsupported}
                        coverage=min(0.95,max(0.05,value))
                    case "setAutopilot":
                        guard let first=args.first,case .boolean(let on)=first else {throw ShowcasePlan.Issue.unsupported}
                        commands.append(.autopilot(on))
                    case "setFlaps":
                        guard let value=args.first?.number else {throw ShowcasePlan.Issue.unsupported}
                        commands.append(.flaps(value))
                    case "setTargetAltitude":
                        guard let value=args.first?.number else {throw ShowcasePlan.Issue.unsupported}
                        commands.append(.altitude(value))
                    case "setCockpitLook":
                        guard args.count==2,let yaw=args[0].number,let pitch=args[1].number else {throw ShowcasePlan.Issue.unsupported}
                        select(.cockpit);absoluteLook=true;commands.append(.cockpitLook(yaw:yaw,pitch:pitch))
                    default:throw ShowcasePlan.Issue.unsupported
                    }
                }
                if let t=cue.timeScale {
                    // Offline draws are bounded; refuse a slider value outside
                    // the supported capture range rather than silently changing it.
                    guard t>0,t<=8 else {throw ShowcasePlan.Issue.unsupported}
                    scale=t;actions.append("setTimeScale")
                }
            }
            if frame.cues.contains(where:{$0.call=="teleportToLocation" || $0.call=="reset"}) {
                // One real archive per frame; don't collapse two requested
                // coordinate/region cuts into the same geographic scene.
                guard commands.filter({switch $0 {case .relocation,.resetAlpine: true;default: false}}).count==1
                else {throw ShowcasePlan.Issue.unsupported}
            }
            let warmup=frame.cut ? 8:0
            let warmupStart=elapsed,warmupDt=(1.0/60.0)*scale,dt=frame.dt*scale
            for _ in 0..<warmup {elapsed+=warmupDt}
            elapsed+=dt
            let state=Frame(index:index,shot:shot.rawValue,cut:frame.cut,relocate:relocate,span:frame.spanMeters,
                            location:location.id,heading:[sun.x,sun.y],weather:weather.rawValue,
                            aircraft:profile == .light ? "sr22t":"a350-1000",coverage:coverage,elapsed:elapsed,
                            dt:dt,warmupStart:warmupStart,warmupDt:warmupDt,
                            warmup:warmup,actions:actions,sample:index,timeScale:scale,
                            cameraReset:cameraReset,absoluteCockpitLook:absoluteLook)
            output.append(Step(frame:state,shot:shot,location:location,profile:profile,weather:weather,
                               sun:sun,coverage:coverage,pointers:frame.pointer,commands:commands))
        }
        return output
    }
}

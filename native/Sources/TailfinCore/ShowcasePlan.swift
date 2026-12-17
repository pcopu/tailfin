// Fixed-frame director schedule ported from Felix Yang's MIT Tailfin.
import Foundation

public struct ShowcasePlan {
    public enum Issue: LocalizedError {
        case plan, detail, unsupported
        public var errorDescription: String? {
            switch self {
            case .plan: "Invalid or oversized showcase plan."
            case .detail: "Showcase requires complete local detail elevation and imagery."
            case .unsupported: "The showcase command is not implemented by the native pose director."
            }
        }
    }
    public indirect enum Value: Codable, Equatable {
        case boolean(Bool), number(Double), string(String), object([String:Value]), array([Value])
        public init(from decoder: any Decoder) throws {
            let c=try decoder.singleValueContainer()
            if let v=try? c.decode(Bool.self) { self = .boolean(v) }
            else if let v=try? c.decode(Double.self),v.isFinite { self = .number(v) }
            else if let v=try? c.decode(String.self) { self = .string(v) }
            else if let v=try? c.decode([String:Value].self) { self = .object(v) }
            else { self = .array(try c.decode([Value].self)) }
        }
        public func encode(to encoder:any Encoder)throws {
            var c=encoder.singleValueContainer()
            switch self {
            case .boolean(let v): try c.encode(v)
            case .number(let v): try c.encode(v)
            case .string(let v): try c.encode(v)
            case .object(let v): try c.encode(v)
            case .array(let v): try c.encode(v)
            }
        }
        public var string:String? {if case .string(let v)=self {return v};return nil}
        public var number:Double? {if case .number(let v)=self {return v};return nil}
    }
    public struct Cue: Codable {
        public let at,duration,spanMeters,timeScale,zoom:Double?
        public let shot:Int?
        public let call,easing:String?
        public let orbit:[Double]?
        public let args:[Value]?
        fileprivate init(_ data:Value)throws {
            guard case .object(let fields)=data,
                  Set(fields.keys).isSubset(of:["at","duration","spanMeters","timeScale","zoom","shot","call","easing","orbit","args"]) else {throw Issue.plan}
            self=try JSONDecoder().decode(Cue.self,from:JSONEncoder().encode(data))
            guard [at,duration,spanMeters,timeScale,zoom].compactMap({$0}).allSatisfy(\.isFinite),
                  (0...1e12).contains(at ?? 0), [duration,timeScale].compactMap({$0}).allSatisfy({$0>0 && $0<=1e12}),
                  spanMeters.map({(920...28000).contains($0)}) ?? true, shot.map({(1...7).contains($0)}) ?? true,
                  orbit.map({$0.count==2 && $0.allSatisfy(\.isFinite)}) ?? true,
                  easing.map({["linear","smoothstep"].contains($0)}) ?? true,
                  shot != nil || call != nil || orbit != nil || zoom != nil || spanMeters != nil || timeScale != nil else {throw Issue.plan}
            guard let call else {if args != nil {throw Issue.plan};return}
            let p=args ?? []
            func numbers(_ limits:[ClosedRange<Double>])->Bool {
                p.count==limits.count && zip(p,limits).allSatisfy {value,range in value.number.map(range.contains) ?? false}
            }
            func identifier(_ v:Value)->Bool {
                v.string?.utf8.first.map { (48...57).contains($0) || (97...122).contains($0) } == true &&
                v.string?.utf8.allSatisfy { (48...57).contains($0) || (97...122).contains($0) || $0==45 } == true
            }
            var ok=false
            switch call {
            case "reset": ok=p.isEmpty
            case "setAircraft": ok=p.count==1 && identifier(p[0])
            case "overfly": ok=(1...2).contains(p.count) && identifier(p[0]) && (p.count==1 || [6,7].contains(p[1].number ?? 0))
            case "setRegion": ok=p.count==1 && ["swiss-alps","norwegian-fjords","sf-bay","open-ocean"].contains(p[0].string ?? "")
            case "setWeather": ok=p.count==1 && ["sky-clear","golden-cumulus","clear-alpine","overcast-rain","thunderstorm","imc-storm"].contains(p[0].string ?? "")
            case "setTimeOfDay": ok=numbers([-12...65]) || numbers([-12...65,-360...360])
            case "setCloudCoverage","setFlaps": ok=numbers([0...1])
            case "setTargetAltitude": ok=numbers([4000...12000])
            case "setCockpitLook": ok=numbers([-360...360,-360...360])
            case "setAutopilot","setAtlasWeather": if p.count==1,case .boolean=p[0] {ok=true}
            case "teleportToLocation":
                if p.count==1,case .object(let m)=p[0],Set(m.keys).isSubset(of:["label","lat","lon","headingDeg","recommendedAltM"]) {
                    func within(_ k:String,_ r:ClosedRange<Double>,required:Bool=false)->Bool {
                        guard let v=m[k] else {return !required};return v.number.map(r.contains) ?? false
                    }
                    ok=m["label"]?.string?.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty==false &&
                       within("lat",-85...85,required:true) && within("lon",-180...180,required:true) &&
                       within("headingDeg",-360...360) && within("recommendedAltM",4000...12000)
                }
            default: break
            }
            guard ok else {throw Issue.plan}
        }
    }
    public struct Frame: Encodable {
        public let index:Int
        public let time,dt:Double
        public let cut:Bool
        public let spanMeters:Double?
        public let cues:[Cue]
        public let pointer:[Pointer]
    }
    public struct Pointer: Encodable {
        public let kind:String
        public let x,y:Double
    }
    public let initialShot,fps,total:Int
    public let duration:Double
    private let cues:[Int:[Cue]]
    private let tracks:[Track]
    private struct Track {
        let start,end:Int
        let x,y:Double
        let zoom,linear:Bool
    }

    public init(_ data:Data,fps rate:Double)throws {
        guard (1...131072).contains(data.count),rate.isFinite,rate>0,
              case .object(let fields)=try JSONDecoder().decode(Value.self,from:data),
              Set(fields.keys).isSubset(of:["initialShot","duration","cues"]) else {throw Issue.plan}
        func number(_ key:String,_ fallback:Double)throws ->Double {
            guard let v=fields[key] else {return fallback}
            guard let n=v.number else {throw Issue.plan};return n
        }
        let shot=try number("initialShot",1),duration=try number("duration",15)
        guard (1...7).contains(shot),shot.rounded()==shot,duration>0,duration<=300 else {throw Issue.plan}
        let frameRate=Int(min(120,max(15,rate.rounded())));fps=frameRate;initialShot=Int(shot);self.duration=duration
        let count=max(1,Int((duration*Double(frameRate)).rounded()));total=count
        guard case .array(let input)=fields["cues"] ?? .array([]),input.count<=256 else {throw Issue.plan}
        var events=[Int:[Cue]](),orbits=[Track](),wheels=[Track]()
        for raw in input {
            let cue=try Cue(raw)
            let at=((cue.at ?? 0)*Double(frameRate)).rounded()
            guard at<Double(count) else {continue}
            let start=Int(at)
            func end(_ seconds:Double)->Int {min(count-1,start+max(2,Int((seconds*Double(frameRate)).rounded())))}
            if let orbit=cue.orbit {orbits.append(Track(start:start,end:end(cue.duration ?? 2.5),x:orbit[0],y:orbit[1],zoom:false,linear:cue.easing=="linear"))}
            if let zoom=cue.zoom {wheels.append(Track(start:start,end:end(cue.duration ?? 1.5),x:0,y:zoom,zoom:true,linear:true))}
            if cue.call != nil || cue.shot != nil || cue.spanMeters != nil || cue.timeScale != nil {events[start,default:[]].append(cue)}
        }
        cues=events;tracks=orbits+wheels
    }

    public static func read(_ url:URL,fps:Double)throws -> Self {
        let info=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,(1...131072).contains(info.fileSize ?? 0)
        else {throw Issue.plan}
        let file=try FileHandle(forReadingFrom:url)
        defer {try? file.close()}
        return try Self(try file.read(upToCount:131073) ?? Data(),fps:fps)
    }

    public func frame(_ index:Int)throws -> Frame {
        guard (0..<total).contains(index) else {throw Issue.plan}
        let instant=cues[index] ?? []
        let cut=index==0 || instant.contains {cue in
            cue.shot != nil || cue.spanMeters != nil || ["overfly","teleportToLocation","setRegion","setAircraft","reset"].contains(cue.call ?? "")
        }
        var pointer:[Pointer]=[]
        for t in tracks {
            if t.zoom {
                if index>=t.start && index<t.end {pointer.append(Pointer(kind:"wheel",x:0,y:t.y/Double(t.end-t.start)))}
            } else if index==t.start {pointer.append(Pointer(kind:"down",x:0,y:0))}
            else if index>t.start && index<=t.end {
                let u=Double(index-t.start)/Double(t.end-t.start),ease=t.linear ? u : u*u*(3-2*u)
                pointer.append(Pointer(kind:"move",x:t.x*ease,y:t.y*ease))
                if index==t.end {pointer.append(Pointer(kind:"up",x:t.x,y:t.y))}
            }
        }
        return Frame(index:index,time:Double(index)/Double(fps),dt:1/Double(fps),cut:cut,
                     spanMeters:cut ? (instant.compactMap(\.spanMeters).first ?? 24000) : nil,cues:instant,pointer:pointer)
    }
}

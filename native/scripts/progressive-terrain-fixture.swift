import Foundation
import TailfinCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@main struct ProgressiveTerrainFixture {
    struct Frame:Decodable {
        let lat,lon,alt,width,x,z,dx,dz:Double
        let skip:Bool
    }
    struct Tile:Encodable {let z,x,y:Int;let dem,color:Bool;let weight:Double}
    struct Key:Codable {
        let z,x,y:Int;let layer:String
        init(_ k:SurfaceStream.Key) {z=k.address.zoom;x=k.address.x;y=k.address.y;layer=k.layer.rawValue}
    }
    actor Transport {
        let base:URL
        var made=[Key](),mode="base"
        init(_ endpoint:String) {base=URL(string:endpoint)!}
        func set(_ mode:String) {self.mode=mode;made=[]}
        func pull(_ key:SurfaceStream.Key)async throws->Data? {
            let k=Key(key),url=base.appendingPathComponent("\(mode)/\(k.layer)/\(k.z)/\(k.x)/\(k.y)")
            made.append(k)
            let (bytes,response)=try await URLSession.shared.data(from:url)
            return (response as? HTTPURLResponse)?.statusCode==200 ? bytes:nil
        }
    }
    static func main()async throws {
        let argument=CommandLine.arguments[1]
        if argument.hasPrefix("http:") {try await flight(argument);return}
        let cases=try JSONDecoder().decode([Frame].self,from:Data(contentsOf:URL(fileURLWithPath:argument)))
        let frames=cases.map {f in
            let p=SurfaceDetail.profile(altitude:f.alt,frameWidth:f.width),a=GeoAnchor(latitude:f.lat,longitude:f.lon)!
            let layout=AdaptiveTerrainLayout(latitude:f.lat,profile:p)!
            return TerrainTilePriority.Tier.allCases.map {tier in
                TerrainTilePriority.jobs(anchor:a,layout:layout,tier:tier,center:SIMD2(f.x,f.z),
                    forward:SIMD2(f.dx,f.dz),detailWindow:Double(p.window),available:{ k in
                        let a=k.address
                        return f.skip && (a.zoom+a.x+a.y)%(k.layer == .elevation ? 7:5)==0
                    }).map { j in
                        Tile(z:j.address.zoom,x:j.address.x,y:j.address.y,dem:j.dem,color:j.color,weight:j.weight)
                    }
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(frames))
    }

    private static func flight(_ url:String)async throws {
        let a=GeoAnchor(latitude:78,longitude:179.97)!,source=Transport(url)
        let anchorZoom=AdaptiveTerrainLayout(latitude:78,profile:SurfaceDetail.profile(altitude:7_000,frameWidth:99999))!
        let forward=SIMD2<Double>(1,0)
        let p=RollingTerrainCascade.Movement(position:.zero,forward:forward,altitude:7_000,latitude:78)
        let plan=RollingTerrainCascade.Plan(p)
        let globalBudget=48
        let inputs=try (0..<3).map {_ in try SurfaceStream(anchor:a,spacing:125,budget:globalBudget,source:{try await source.pull($0)})}
        let spans=[220_000.0,64_000,28_000]
        // Start from the regular local reader; the fixture intentionally makes
        // all ring baselines real paired z7 bytes (not fabricated missing tiles).
        let base=SurfaceStream.Level(dem:7,color:7)
        var initial=[TerrainCascade.Ring]()
        for i in 0..<3 {
            let point=plan.snapped(i)
            let scene=try await inputs[i].adaptive(at:point,snap:plan.snaps[i],window:spans[i],levels:[base])!
            initial.append(TerrainCascade.Ring(scene)!)
        }
        let near=inputs[2],center=SIMD2<Double>.zero
        precondition(a.coordinates(at:plan.snapped(2))!.y < -179)
        let half=SIMD2<Double>(repeating:14_000),target=plan.snapped(2)
        do {
            _=try TerrainStream.addresses(anchor:a,zoom:anchorZoom.detailColor,min:target-half,max:target+half,limit:24)
            preconditionFailure("the full fine rectangle must not fit in this budget")
        } catch TerrainStream.Issue.configuration {}

        let snapshot=await near.current!
        await source.set("sample")
        let selected=try await near.warm(layout:anchorZoom,tier:.detail,at:center,forward:forward,window:28_000,limit:10)
        let warmKeys=await source.made
        precondition(selected.reads==10 && selected.hits==4)
        let after=await near.current!
        precondition(snapshot.generation==after.generation && snapshot.rgba==after.rgba && snapshot.mesh.heights==after.mesh.heights)
        let repeated=try await near.warm(layout:anchorZoom,tier:.detail,at:center,forward:-forward,window:28_000,limit:10)
        let turnKeys=Array(await source.made.dropFirst(10))
        precondition(repeated.reads==10 && !turnKeys.contains{q in warmKeys.contains {same($0,q)}})
        let receipt=try JSONEncoder().encode([warmKeys,turnKeys])
        print(String(decoding:receipt,as:UTF8.self))
        for (t,d,f,expected) in [(259.0,0,0,[]),(260,0,0,[2,1,0]),(260,6,0,[2,1]),(260,0,8,[2,1]),(260,12,0,[])] {
            precondition(TerrainTilePriority.idleOrder(nowMS:t,lastMS:0,detailPending:d,farPending:f).map(\.rawValue)==expected)
        }

        let old=try TerrainCascade(far:initial[0],mid:initial[1],detail:initial[2])
        let rollingInputs=try (0..<3).map {_ in try SurfaceStream(anchor:a,spacing:125,budget:globalBudget,source:{try await source.pull($0)})}
        let roller=RollingTerrainCascade(initial:old,adaptive:{tier,center,snap,span,levels in
            // The injected fixture uses the production adaptive reader. Give
            // it the complete coarsest paired body before any fine tiles exist.
            let allow=tier==0 ? [base]:levels+[base]
            return try await rollingInputs[tier].adaptive(at:center,snap:snap,window:span,levels:allow).flatMap {TerrainCascade.Ring($0)}
        },warm:{tier,point,direction,window,layout,budget in
            try await rollingInputs[tier.rawValue].warm(layout:layout,tier:tier,at:point,forward:direction,window:window,limit:budget)
        },read:{_,_,_ in preconditionFailure("unexpected fixed layer")})

        let baseline=await roller.snapshot()
        await source.set("refine")
        var refined:RollingTerrainCascade.Candidate?
        for frame in stride(from:8.0,through:9.8,by:0.12) {
            refined=try await roller.prepare(p,now:frame)
            if let refined,refined.rings.detail!.surface.rgba != baseline.detail!.surface.rgba {break}
            if let refined {_=await roller.admit(refined,at:.zero)}
            refined=nil
        }
        guard let refined else {
            let log=await source.made,news=await roller.snapshot()
            FileHandle.standardError.write(Data("Idle refinement missing; \(log.count) local reads, layout \(anchorZoom), current \(String(describing:news.detail?.surface.mixedLevels))\n".utf8))
            throw SurfaceStream.Issue.uncovered
        }
        let staged=await roller.snapshot()
        precondition(staged.detail!.surface.rgba==baseline.detail!.surface.rgba)
        let better=refined.rings.detail!.surface
        precondition((better.mixedLevels?.color ?? 0)>7 && better.mesh.heights==baseline.detail!.mesh.heights)
        precondition(better.level==base && better.rgba.contains(35) && better.rgba.contains(95))
        let cancelled=await Task {
            withUnsafeCurrentTask {$0?.cancel()}
            return await roller.admit(refined,at:.zero)
        }.value
        precondition(!cancelled)
        let admitted=await roller.admit(refined,at:.zero)
        precondition(admitted)
        let retained=await roller.snapshot()
        precondition(retained.detail!.surface.rgba==better.rgba)
        await source.set("missing")
        let gone=RollingTerrainCascade.Movement(position:SIMD2(150_000,0),forward:forward,altitude:7_000,latitude:78)
        let failed=try await roller.prepare(gone,now:10)
        precondition(failed==nil)
        let obsolete=await roller.admit(refined,at:.zero)
        precondition(!obsolete)
        let whileOffline=await roller.snapshot()
        precondition(whileOffline.far.surface.rgba==retained.far.surface.rgba && whileOffline.detail!.mesh.heights==retained.detail!.mesh.heights)
        print("Loopback: two 10-read ordered selection passes retained the original paired snapshot; a later fully paired image refinement staged then admitted, and cancelled, stale and failed relocation left the last pair intact.")
    }
    private static func same(_ a:Key,_ b:Key)->Bool {(a.z,a.x,a.y,a.layer)==(b.z,b.x,b.y,b.layer)}
}

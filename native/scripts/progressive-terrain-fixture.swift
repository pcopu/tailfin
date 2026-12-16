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
    actor AdmissionProbe {
        var peer:TerrainCascade.Ring?,inspected=0
        func set(_ peer:TerrainCascade.Ring?) {self.peer=peer;inspected=0}
        func staged() -> TerrainCascade.Ring? {
            if peer != nil {inspected+=1}
            return peer
        }
        func available()->Bool {peer != nil}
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

        // Use fewer cache entries than one pass on purpose. A valid page
        // evicted by a later view must not be warmed repeatedly at this target.
        let churn=try SurfaceStream(anchor:a,spacing:125,budget:8,source:{try await source.pull($0)})
        await source.set("cache")
        for step in 0..<5 {
            let turn=step%2==0 ? forward:-forward
            let load=try await churn.warm(layout:anchorZoom,tier:.detail,at:center,forward:turn,window:28_000,limit:12)
            precondition(load.hits==load.reads)
        }
        let bounded=await source.made
        precondition(bounded.count>=48 && Set(bounded.map {"\($0.layer)/\($0.z)/\($0.x)/\($0.y)"}).count==bounded.count)

        let old=try TerrainCascade(far:initial[0],mid:initial[1],detail:initial[2])
        func coordinator(probe:AdmissionProbe?=nil)throws->RollingTerrainCascade {
            let inputs=try (0..<3).map {_ in try SurfaceStream(anchor:a,spacing:125,budget:globalBudget,source:{try await source.pull($0)})}
            return RollingTerrainCascade(initial:old,adaptive:{tier,center,snap,span,levels in
                // Complete z7 parents must remain while any actual finer
                // samples arrive through the production adaptive reader.
                if tier==2,let candidate=await probe?.staged() {return candidate}
                let allow=tier==0 ? [base]:levels+[base]
                return try await inputs[tier].adaptive(at:center,snap:snap,window:span,levels:allow,
                    spatialDetail:true).flatMap {TerrainCascade.Ring($0)}
            },warm:{tier,point,direction,window,layout,budget in
                if tier == .detail,await probe?.available()==true {return (1,1)}
                return try await inputs[tier.rawValue].warm(layout:layout,tier:tier,at:point,forward:direction,window:window,limit:budget)
            },read:{_,_,_ in preconditionFailure("unexpected fixed layer")})
        }
        let probe=AdmissionProbe(),roller=try coordinator(probe:probe)

        let baseline=await roller.snapshot()
        await source.set("refine")
        var refined:RollingTerrainCascade.Candidate?,firstTime=0.0
        for frame in stride(from:8.0,through:9.8,by:0.12) {
            firstTime=frame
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
        let first=await roller.snapshot()
        precondition(first.detail!.surface.rgba==better.rgba)
        let initialFine=await source.made.filter {$0.layer=="imagery" && $0.z==12}

        // Serve a second batch at the identical permitted maximum zoom.
        // The coarse and fine extrema, terrain heights, and footprint must
        // be the same; only the original fine region grows.
        await source.set("extend")
        var second:RollingTerrainCascade.Candidate?,secondTime=firstTime
        for i in 1...20 {
            secondTime=firstTime+Double(i)*0.12
            if let staged=try await roller.prepare(p,now:secondTime) {
                if staged.rings.detail!.surface.rgba != better.rgba {second=staged;break}
                _=await roller.admit(staged,at:.zero)
            }
        }
        guard let second else {throw SurfaceStream.Issue.uncovered}
        let expanded=second.rings.detail!.surface
        precondition(expanded.level==better.level && expanded.mixedLevels==better.mixedLevels &&
                     expanded.mesh.origin==better.mesh.origin && expanded.mesh.heights==better.mesh.heights)
        let previousCount=stride(from:0,to:better.rgba.count,by:4).filter {better.rgba[$0]==95}.count
        var newCount=0
        for k in stride(from:0,to:expanded.rgba.count,by:4) {
            if better.rgba[k]==95 && better.rgba[k+1]==137 && better.rgba[k+2]==200 {
                precondition(expanded.rgba[k..<(k+3)]==better.rgba[k..<(k+3)])
            }
            if expanded.rgba[k]==105 && expanded.rgba[k+1]==161 && expanded.rgba[k+2]==224 {newCount+=1}
        }
        precondition(previousCount>0 && newCount>0 && expanded.rgba.contains(35))
        let notYet=await roller.snapshot()
        precondition(notYet.detail!.surface.generation==better.generation)
        let secondAccepted=await roller.admit(second,at:.zero)
        precondition(secondAccepted)
        let retained=await roller.snapshot()
        let laterFine=await source.made.filter {$0.layer=="imagery" && $0.z==12}
        print(String(decoding:try JSONEncoder().encode([initialFine,laterFine]),as:UTF8.self))

        // Inject a successfully decoded mixed candidate with the wrong source
        // chart. Same lattice shape and extrema, but not this admitted scene.
        let wrong=GeoAnchor(latitude:78,longitude:179.987)!
        let wrongStream=try SurfaceStream(anchor:wrong,spacing:125,budget:globalBudget,source:{try await source.pull($0)})
        await source.set("extend")
        _=try await wrongStream.warm(layout:anchorZoom,tier:.detail,at:target,forward:forward,window:28_000,limit:12)
        let wrongSnapshot=try await wrongStream.adaptive(at:target,snap:plan.snaps[2],window:28_000,
            levels:anchorZoom.levels(2),spatialDetail:true)!
        precondition(wrongSnapshot.level==expanded.level && wrongSnapshot.mixedLevels==expanded.mixedLevels &&
                     wrongSnapshot.mesh.origin==expanded.mesh.origin && wrongSnapshot.rgba != expanded.rgba)
        await probe.set(TerrainCascade.Ring(wrongSnapshot)!)
        let mismatched=try await roller.prepare(p,now:secondTime+0.9)
        let touchedWrong=await probe.inspected
        precondition(mismatched==nil && touchedWrong==1)
        await probe.set(nil)

        // Authentically loaded fine bytes that render identically must not
        // generate a publish. All layers still flow through the real reader.
        await source.set("flat")
        let flat=try coordinator()
        for frame in [30.0,30.12,30.24,30.36,30.48,30.6] {
            let noChange=try await flat.prepare(p,now:frame)
            precondition(noChange==nil)
        }
        let flatCalls=await source.made
        precondition(flatCalls.contains(where:{$0.z==12 && $0.layer=="imagery"}))
        let unchanged=await flat.snapshot()
        precondition(unchanged.detail!.surface.rgba==baseline.detail!.surface.rgba &&
                     unchanged.detail!.surface.generation==baseline.detail!.surface.generation)

        await source.set("missing")
        let gone=RollingTerrainCascade.Movement(position:SIMD2(150_000,0),forward:forward,altitude:7_000,latitude:78)
        let failed=try await roller.prepare(gone,now:secondTime+2)
        precondition(failed==nil)
        let obsolete=await roller.admit(second,at:.zero)
        precondition(!obsolete)
        let whileOffline=await roller.snapshot()
        precondition(whileOffline.far.surface.rgba==retained.far.surface.rgba && whileOffline.detail!.mesh.heights==retained.detail!.mesh.heights && whileOffline.detail!.surface.rgba==expanded.rgba)
        print("Loopback: z12 held \(previousCount) full-colour samples, then gained \(newCount) distinct z12 samples over unchanged z7 parents; identical bytes caused no publication, \(bounded.count) cache-thrashing page requests had no repeats, and mismatched/cancelled/stale/missing updates retained the last pair.")
    }
    private static func same(_ a:Key,_ b:Key)->Bool {(a.z,a.x,a.y,a.layer)==(b.z,b.x,b.y,b.layer)}
}

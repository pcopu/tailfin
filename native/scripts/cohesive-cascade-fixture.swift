import Foundation
import TailfinCore

@main struct CohesiveCascadeFixture {
    enum Missing:Error {case dem}
    actor AdaptiveFixture {
        var miss:Int?=1,calls=[Int]()
        func repair() {miss=nil;calls=[]}
        func read(tier:Int,center:SIMD2<Double>,span:Double,levels:[SurfaceStream.Level])throws->TerrainCascade.Ring? {
            calls.append(tier)
            if tier==miss {return nil}
            let count=tier==0 ? 257:129,spacing=span/Double(count-1)
            let mesh=GroundMesh(count:count,spacing:spacing,origin:center-SIMD2(repeating:span/2),
                                sample:{p in 400+Double(tier)*60+(p.x-center.x)*0.001+(p.y-center.y)*0.002})!
            let rgba=(0..<(count*count)).flatMap {_ -> [UInt8] in [UInt8(40+tier*70),80,120,255]}
            return TerrainCascade.Ring(.init(mesh:mesh,rgba:rgba,level:levels[0],generation:UInt64(10+tier)))
        }
    }

    static func main()async throws {
        let args=CommandLine.arguments,starting=URL(fileURLWithPath:args[1]),future=URL(fileURLWithPath:args[2]),atlas=URL(fileURLWithPath:args[3])
        let initial=try await LocalTerrainCascade.load(starting,cohesive:true)
        let movement=RollingTerrainCascade.Movement(position:SIMD2(30_100,0),forward:SIMD2(1,0),altitude:1000,latitude:78)
        let sourceGeo=initial.anchor.coordinates(at:movement.position)!
        precondition(sourceGeo.y < -178 && sourceGeo.x>77)
        let loader=try LocalTerrainCascade.rolling(future,initial:initial,cohesive:true)
        precondition(loader.sealedCohesive)
        let ordinary=try LocalTerrainCascade.rolling(future,initial:initial)
        precondition(!ordinary.sealedCohesive)
        let queued=try await loader.prepare(movement)!
        let initialNormals=try TerrainCascadeNormals.pack(initial.rings)
        let initialMips=photography(initial.rings)
        precondition(initialMips.map(\.count)==[9,8,8])
        precondition(initialNormals.map(\.side)==[257,129,129])
        precondition(initialNormals.map {$0.words.count}==[264196,66564,66564])
        let partial=try TerrainCascade(far:initial.rings.far,
             mid:TerrainCascade.Ring(initial.rings.mid!.surface,opacity:0.65),
             detail:initial.rings.detail)
        let missing=try TerrainCascade(far:initial.rings.far,mid:initial.rings.mid,detail:nil)
        for bad in [partial,missing] {
            do {_=try TerrainCascadeNormals.pack(bad);preconditionFailure("Partial packed normal group accepted")}
            catch TerrainCascade.Issue.invalid {}
        }
        let shifted=try TerrainOriginRebase.convert(initial.rings,origin:movement.position,scale:1.08)
        precondition(TerrainCascadeNormals.canRelocate(initial.rings,to:shifted))
        precondition(photography(shifted)==initialMips)
        // Source coordinates and tier feather ratios stay the same; the
        // published 220km source texture must not be re-packed from a
        // stretched display footprint outside its source admission range.
        do {_=try TerrainCascadeNormals.pack(shifted);preconditionFailure("Accepted stretched display extent as a source")}
        catch TerrainBaseAtlas.Issue.layout {}
        for i in 0...24 {
            let point=SIMD2<Double>(2800+Double(i)*1135,650+Double(i)*183)
            let x=initial.rings.weights(at:point)!,y=shifted.weights(at:(point-movement.position)*1.08)!
            precondition(abs(x.x-y.x)+abs(x.y-y.y)+abs(x.z-y.z)<1e-10)
        }
        let offset=try TerrainOriginRebase.convert(shifted.mid!.surface,origin:SIMD2(20,0),scale:1)
        let fractured=try TerrainCascade(far:shifted.far,mid:TerrainCascade.Ring(offset),detail:shifted.detail)
        precondition(!TerrainCascadeNormals.canRelocate(initial.rings,to:fractured))
        same(await loader.snapshot(),initial.rings)
        let metadata=future.appendingPathComponent("mid/surface.json"),config=try Data(contentsOf:metadata)
        try (config+Data([10])).write(to:metadata,options:.atomic)
        let acceptedInvalid=await loader.admit(queued,at:movement.position)
        precondition(!acceptedInvalid)
        same(await loader.snapshot(),initial.rings)
        try config.write(to:metadata,options:.atomic)
        let revoked=await loader.admit(queued,at:movement.position)
        precondition(!revoked)
        let postFailureNormals=try TerrainCascadeNormals.pack(await loader.snapshot())
        precondition(zip(initialNormals,postFailureNormals).allSatisfy {a,b in a.words==b.words})
        let heldMips=photography(await loader.snapshot())
        precondition(heldMips==initialMips)
        let newest=try await loader.prepare(movement)!
        let stagedNormals=try TerrainCascadeNormals.pack(newest.rings)
        let stagedMips=photography(newest.rings)
        precondition(zip(stagedMips,initialMips).allSatisfy {a,b in a != b})
        let stale=await loader.admit(queued,at:movement.position)
        precondition(!stale)
        let cancelled=await Task {
            withUnsafeCurrentTask {$0?.cancel()}
            return await loader.admit(newest,at:movement.position)
        }.value
        precondition(!cancelled)
        same(await loader.snapshot(),initial.rings)
        let ready=await loader.admit(newest,at:movement.position)
        precondition(ready)
        same(await loader.snapshot(),newest.rings)
        let admittedNormals=try TerrainCascadeNormals.pack(await loader.snapshot())
        precondition(zip(stagedNormals,admittedNormals).allSatisfy {a,b in a.words==b.words})
        let admittedMips=photography(await loader.snapshot())
        precondition(admittedMips==stagedMips)
        precondition(zip(initialNormals,admittedNormals).allSatisfy {a,b in a.words != b.words})
        precondition(!TerrainCascadeNormals.canRelocate(initial.rings,to:newest.rings))
        feather(newest.rings)

        let provider=AdaptiveFixture()
        let adaptive=RollingTerrainCascade(initial:initial.rings,adaptive:{ i,p,_,span,levels in
            try await provider.read(tier:i,center:p,span:span,levels:levels)
        },cohesive:true,read:{_,_,_ in preconditionFailure("incorrect fixed reader")})
        precondition(!adaptive.sealedCohesive)
        let unavailable=try await adaptive.prepare(movement,now:1)
        let attempt=await provider.calls
        precondition(unavailable==nil && attempt==[2,1])
        same(await adaptive.snapshot(),initial.rings)
        await provider.repair()
        let cooldown=try await adaptive.prepare(movement,now:1.1)
        let early=await provider.calls
        precondition(cooldown==nil && early.isEmpty)
        let group=try await adaptive.prepare(movement,now:3)!
        let calls=await provider.calls
        precondition(calls==[2,1,0])
        same(await adaptive.snapshot(),initial.rings)

        // Optional high-resolution textures/packed DEM have a separate on-disk
        // owner marker, and must finish all three uploads before admission.
        let marker=atlas.appendingPathComponent("source-revision"),revision=initial.revision!
        try Data((revision+"\n").utf8).write(to:marker)
        let atlasSource=try RollingAtlasSource(atlas,revision:revision)
        try atlasSource.validateRevision()
        try Data("wrong\n".utf8).write(to:marker)
        do {try atlasSource.validateRevision();preconditionFailure("mismatched atlas accepted")}
        catch RollingAtlasSource.Issue.incomplete {}
        try Data((revision+"\n").utf8).write(to:marker)
        for missing in 0..<3 {
            do {
                _=try await RollingAtlasSource.stage(group.rings,adaptive:true) {key in
                    if key.tier==missing {throw Missing.dem}
                    return key.demFilename
                }
                preconditionFailure("partial atlas staged")
            } catch Missing.dem {}
            same(await adaptive.snapshot(),initial.rings)
        }
        let prepared=try await RollingAtlasSource.stage(group.rings,adaptive:true) {key in key.demFilename}
        precondition(prepared.values.count==3 && prepared.matches(group.rings,adaptive:true))
        let committed=await adaptive.admit(group,at:movement.position)
        precondition(committed)
        same(await adaptive.snapshot(),group.rings)
        feather(group.rings)
        let sloped=try TerrainCascadeNormals.pack(group.rings)
        for new in sloped {
            let axes=stride(from:1,to:new.words.count-1,by:4)
            precondition(axes.contains {new.words[$0] != 0 && new.words[$0+1] != 0})
        }
        print("Original rolling photography: full generated mip chains at 257/129/129 stayed byte-exact on relocation, remained unchanged on failure, and advanced as a group with the same terrain snapshot.")
        print("Original macro normals: six refreshed source tuples, both axes on authored slopes, 25 reprojected weight samples, missing/partial/stale/mixed placement fail closed.")
        print("Cohesive rolling: fixed and adaptive three-tier commits across the date line; manifest mutation, cancellation, stale tickets, cooldown and missing atlas upload retained all prior bytes.")
    }

    static func photography(_ rings:TerrainCascade)->[[String]] {
        [rings.far,rings.mid!,rings.detail!].map { ring in
            let levels=PairedPhotographyFootprint.levels(side:ring.mesh.count,rgba:ring.surface.rgba)!
            let side=ring.mesh.count
            precondition(levels.first?.side==side && levels.last?.side==1)
            precondition(zip(levels,levels.dropFirst()).allSatisfy {a,b in b.side==max(1,a.side/2)})
            return levels.map { level in
                precondition(level.rgba.count==level.side*level.side*4)
                precondition(stride(from:3,to:level.rgba.count,by:4).allSatisfy {level.rgba[$0]==255})
                return LocalDigest.sha256(Data(level.rgba))
            }
        }
    }

    static func feather(_ rings:TerrainCascade) {
        for ring in [rings.mid!,rings.detail!] {
            let a=ring.mesh.origin,s=ring.span
            let edge=a+SIMD2(s,0.5*s)
            precondition(ring.weight(at:edge)==0 && ring.weight(at:a+SIMD2(repeating:0.5*s))==1)
            for k in 0...20 {
                let p=a+SIMD2(s*Double(k)/20,0.5*s),w=rings.weights(at:p)!
                precondition(abs(w.x+w.y+w.z-1)<1e-12 && w.x>=0 && w.y>=0 && w.z>=0)
            }
        }
    }
    static func same(_ a:TerrainCascade,_ b:TerrainCascade) {
        for (x,y) in zip([a.far,a.mid!,a.detail!],[b.far,b.mid!,b.detail!]) {
            precondition(x.mesh.origin==y.mesh.origin && x.mesh.heights==y.mesh.heights && x.surface.rgba==y.surface.rgba)
        }
    }
}

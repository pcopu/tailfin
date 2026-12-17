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
                                sample:{_ in 400+Double(tier)*60})!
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
        same(await loader.snapshot(),initial.rings)
        let metadata=future.appendingPathComponent("mid/surface.json"),config=try Data(contentsOf:metadata)
        try (config+Data([10])).write(to:metadata,options:.atomic)
        let acceptedInvalid=await loader.admit(queued,at:movement.position)
        precondition(!acceptedInvalid)
        same(await loader.snapshot(),initial.rings)
        try config.write(to:metadata,options:.atomic)
        let revoked=await loader.admit(queued,at:movement.position)
        precondition(!revoked)
        let newest=try await loader.prepare(movement)!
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
        print("Cohesive rolling: fixed and adaptive three-tier commits across the date line; manifest mutation, cancellation, stale tickets, cooldown and missing atlas upload retained all prior bytes.")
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

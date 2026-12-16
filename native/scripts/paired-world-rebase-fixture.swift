import Foundation
import TailfinCore

@main struct PairedWorldRebaseFixture {
    static func main()async throws {
        let dir=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try Data(#"{"latitude":84.7,"longitude":179.9,"spacing":125,"baseDEM":8,"baseColor":8,"detailDEM":9,"detailColor":9,"waterCoverageZoom":9}"#.utf8)
            .write(to:dir.appendingPathComponent("surface.json"))
        try PairedRollingFlight.validate(enabled:false,local:false,pairedOnly:false)
        try PairedRollingFlight.validate(enabled:true,local:true,pairedOnly:true)
        do {try PairedRollingFlight.validate(enabled:true,local:false,pairedOnly:true);preconditionFailure("unowned provider")}
        catch PairedRollingFlight.Issue.configuration {}
        do {try PairedRollingFlight.validate(enabled:true,local:true,pairedOnly:false);preconditionFailure("unsupported provider mix")}
        catch PairedRollingFlight.Issue.configuration {}
        let input=try LocalSurfaceInput.open(dir)
        precondition(input.hasWaterCoverage && !input.hasLocalVectors)
        let trace=Array(stride(from:0,through:36_000,by:4_000))+Array(stride(from:32_000,through:-8_000,by:-4_000))
        func point(_ metres:Int)->SIMD2<Double> {.init(Double(metres),Double(metres)*0.04)}
        var files=Set<SurfaceStream.Key>()
        for m in trace+[-12_000,108_000] {
            for level in [input.base,input.detail!] {
                files.formUnion(try await input.stream.plan(at:point(m),level:level))
            }
        }
        // Complete synthetic regular local RGB and R8, with distinct data
        // on both sides of the seam and a continuous local pixel gradient.
        try prepare(files,dir:dir)
        let first=try await input.initial(nil,checkDetail:true)
        precondition(first.status == .detail)
        var state=PairedRollingFlight(anchor:input.anchor,initial:first.surface)
        var previousLon=179.9,completed=0,rebases=0,seams=0,projected=SIMD2<Double>.zero
        var usingFreshDetail=0,vectors=0
        for m in trace {
            let providerPoint=point(m),here=state.basis.view(providerPoint),original=input.anchor.coordinates(at:providerPoint)!
            let request=state.begin(at:here)
            precondition(hypot(request.point.x-providerPoint.x,request.point.y-providerPoint.y)<1e-6)
            let candidate=try await input.stream.request(at:request.point,base:input.base,detail:input.detail)
            precondition(candidate.status == .detail)
            if let next=try state.stage(candidate,for:request,at:here) {
                compare(next.transition,old:state.snapshot,to:candidate.surface,at:here)
                state=next.rolling;usingFreshDetail+=1
            }
            completed+=1;projected=here
            let flight=FixedWing(tuning:FlightAirframe.light.tuning,position:.init(here.x,4200,here.y),yaw:1,altitude:4200)
            let moved=try state.rebase(flight)
            precondition((moved != nil)==(hypot(here.x,here.y)>30_000))
            if let moved {
                let old=state.snapshot,new=moved.rolling.snapshot
                precondition(old.rgba==new.rgba && old.mesh.heights==new.mesh.heights)
                precondition(old.level==new.level && old.generation==new.generation && moved.shift.scale != 1)
                precondition(moved.flight.position==SIMD3(0,flight.position.y,0) && moved.flight.velocity==flight.velocity && moved.flight.yaw==flight.yaw)
                let sample=here+SIMD2(350.125,-120.25)
                precondition(abs(old.mesh.height(at:sample)!-new.mesh.height(at:moved.shift.point(sample))!)<1e-7)
                do {_=try moved.rolling.stage(candidate,for:request,at:.zero);preconditionFailure("accepted previous coordinates")}
                catch PairedRollingFlight.Issue.stale {}
                if rebases==0 {
                    vectors=try vectorCheck(candidate.surface,anchor:input.anchor,at:providerPoint)
                }
                state=moved.rolling;projected = .zero;rebases+=1
            }
            let location=state.anchor.coordinates(at:projected)!
            precondition(abs(location.x-original.x)<1e-10 && abs(sin((location.y-original.y)*Double.pi/360))<1e-10)
            if abs(location.y-previousLon)>180 {seams+=1}
            previousLon=location.y
        }
        precondition(completed==21 && rebases==2 && seams==2 && usingFreshDetail>=18 && vectors>0)
        let prior=state.snapshot
        let wet=Set(stride(from:3,to:prior.rgba.count,by:4).map {prior.rgba[$0]})
        precondition(wet.count>50)
        let nextPoint=state.basis.view(point(-12_000)),attempt=state.begin(at:nextPoint)
        let keys=try await input.stream.plan(at:attempt.point,level:input.detail!)
        let mask=maskPath(dir,keys.first(where:{$0.layer == .imagery})!.address)
        let intact=try Data(contentsOf:mask)
        try Data([0]).write(to:mask,options:.atomic)
        let withheld=try await input.stream.request(at:attempt.point,base:input.base,detail:input.detail)
        let retained=try state.stage(withheld,for:attempt,at:projected)
        precondition(withheld.status == .retained && retained==nil && state.snapshot.rgba==prior.rgba && state.snapshot.mesh.heights==prior.mesh.heights)
        try intact.write(to:mask,options:.atomic)
        let repaired=try await input.stream.request(at:attempt.point,base:input.base,detail:input.detail)
        let resumed=try state.stage(repaired,for:attempt,at:projected)
        precondition(resumed != nil && repaired.status == .detail)
        let elsewhere=state.basis.view(point(108_000)),far=state.begin(at:elsewhere)
        let complete=try await input.stream.request(at:far.point,base:input.base,detail:input.detail)
        do {_=try state.stage(complete,for:far,at:projected);preconditionFailure("distant complete result applied over current view")}
        catch PairedRollingFlight.Issue.overlap {}
        do {_=try state.stage(repaired,for:attempt,at:projected);preconditionFailure("superseded result applied")}
        catch PairedRollingFlight.Issue.stale {}
        let pending=state.begin(at:nextPoint),saved=state,current=projected
        let cancelled=Task {
            do {try await Task.sleep(for:.seconds(2))} catch {}
            return try saved.stage(repaired,for:pending,at:current)
        }
        cancelled.cancel()
        do {_=try await cancelled.value;preconditionFailure("cancelled pair applied")}
        catch is CancellationError {}
        state.reset(anchor:input.anchor,initial:first.surface)
        do {_=try state.stage(repaired,for:pending,at:.zero);preconditionFailure("pre-reset pair applied")}
        catch PairedRollingFlight.Issue.stale {}
        precondition(state.basis.origin == .zero && state.snapshot.rgba==first.surface.rgba)
        print("Paired local flight: \(completed) windows, \(usingFreshDetail) crossfades, \(rebases) chained 30 km rebases, \(seams) date-line crossings; exact elevation/RGBA bytes at rebases, \(wet.count) mask values, \(vectors) reprojected vector vertices.")
        print("Truncated R8 retained complete prior pair; repaired mask recovered. Disjoint, stale, cancelled and pre-reset results refused.")
    }

    static func compare(_ transition:SurfaceTransition,old:SurfaceStream.Snapshot,to:SurfaceStream.Snapshot,at point:SIMD2<Double>) {
        precondition(transition.to.rgba==to.rgba && transition.to.mesh.heights==to.mesh.heights)
        let a=old.mesh,b=transition.to.mesh
        if let oldHeight=a.height(at:point),let initial=transition.height(at:point,elapsed:0) {
            precondition(abs(initial-oldHeight)<1e-7)
        } else {preconditionFailure("the aircraft lost admitted ground during a crossfade")}
        precondition(abs(transition.height(at:point,elapsed:0.45)!-b.height(at:point)!)<1e-7)
        let ij=(b.origin-a.origin)/b.spacing,ox=Int(ij.x.rounded()),oy=Int(ij.y.rounded())
        for y in [8,36,64,92,120] {for x in [8,36,64,92,120] {
            let oldX=x+ox,oldY=y+oy,dst=(y*b.count+x)*4
            if (0..<a.count).contains(oldX),(0..<a.count).contains(oldY) {
                let src=(oldY*a.count+oldX)*4
                precondition(transition.from.rgba[dst..<(dst+4)].elementsEqual(old.rgba[src..<(src+4)]))
            } else {precondition(transition.from.rgba[dst..<(dst+4)].elementsEqual(to.rgba[dst..<(dst+4)]))}
        }}
    }

    static func vectorCheck(_ source:SurfaceStream.Snapshot,anchor:GeoAnchor,at:SIMD2<Double>) throws->Int {
        var withVectors=source
        let square=[at+SIMD2(-8.0,-8),at+SIMD2(8.0,-8),at+SIMD2(8.0,8),at+SIMD2(-8.0,8)]
        withVectors.buildings=VectorBuildingMesh.extrude(rings:[square],bottom:0,height:20,ground:5)!
        let world=PairedRollingFlight(anchor:anchor,initial:withVectors)
        let flight=FixedWing(tuning:FlightAirframe.light.tuning,position:.init(at.x,4200,at.y),yaw:1,altitude:4200)
        let moved=try world.rebase(flight)!
        let result=moved.rolling.snapshot
        precondition(result.rgba==source.rgba)
        for (old,new) in zip(withVectors.buildings,result.buildings) {
            let expected=moved.shift.point(SIMD2(Double(old.position.x),Double(old.position.z)))
            precondition(abs(Double(new.position.x)-expected.x)<0.01 && abs(Double(new.position.z)-expected.y)<0.01)
            precondition(old.position.y==new.position.y && old.normal==new.normal)
            precondition(new.site.x==old.site.x*Float(moved.shift.scale) && new.site.y==old.site.y*Float(moved.shift.scale))
        }
        return result.buildings.count
    }

    static func maskPath(_ dir:URL,_ a:TerrainStream.Address)->URL {
        dir.appendingPathComponent("water/\(a.zoom)/\(a.x)-\(a.y).r8")
    }

    static func prepare(_ files:Set<SurfaceStream.Key>,dir:URL)throws {
        for tile in files {
            let a=tile.address,path=dir.appendingPathComponent("\(tile.layer.rawValue)/\(a.zoom)/\(a.x)-\(a.y).rgb")
            var data=[UInt8](repeating:0,count:256*256*3),mask=[UInt8](repeating:0,count:256*256)
            for y in 0..<256 {for x in 0..<256 {
                let i=y*256+x,p=i*3,w=(x+2*y+a.y)%251
                if tile.layer == .elevation {
                    let h=32768+64+(a.zoom-8)*12+w%43
                    data[p]=UInt8(h>>8);data[p+1]=UInt8(h&255)
                } else {
                    let east=a.x<(1<<(a.zoom-1))
                    data[p]=east ? 200:20;data[p+1]=UInt8(w);data[p+2]=UInt8(26+a.zoom)
                    mask[i]=UInt8((east ? 255-w:w))
                }
            }}
            try FileManager.default.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data(data).write(to:path)
            if tile.layer == .imagery,a.zoom==9 {
                let r8=maskPath(dir,a)
                try FileManager.default.createDirectory(at:r8.deletingLastPathComponent(),withIntermediateDirectories:true)
                try Data(mask).write(to:r8)
            }
        }
    }
}

import Foundation
import TailfinCore

/// Felix Yang's MIT Tailfin geo-math.ts and atlas-compositor.ts. The source
/// itself synthesizes the poles. Do not pass these bytes off as map data.
enum PolarSurface: String, Sendable {
    case arctic, antarctic
    static let side = 256
    static let step = 128.0
    static let strideMeters = Double(side / 4) * step
    var title: String { self == .arctic ? "Arctic sea ice" : "Antarctic plateau" }

    enum Issue: LocalizedError {
        case launch
        var errorDescription: String? {
            "Use --polar-surface arctic|antarctic with local aircraft, weather, audio or rendering options, optional --polar-origin LAT,LON or --polar-coverage original-browser with HDR."
        }
    }

    func chart(_ rawOrigin:String)throws->PolarChart {
        guard let point=TerrainStart.parse(rawOrigin,allowPolar:true),
              let region=PolarChart(latitude:point.x,longitude:point.y),region.north==(self == .arctic)
        else {throw Issue.launch}
        return region
    }

    static func option(_ args: [String]) throws -> (kind:PolarSurface,chart:PolarChart?,rebase:Bool,wide:Bool,water:Bool,aerial:Bool,sky:Bool,normals:Bool,terrainSun:Bool,landMaterial:Bool,detailProfile:Bool,waterClouds:Bool,history:Bool,cloudPhase:Bool,display:Bool,bloom:Bool,packedMid:Bool,packedDetail:Bool,packedFar:Bool,packedWater:Bool)? {
        guard args.contains("--polar-surface") else { return nil }
        guard args.count >= 2, args.count.isMultiple(of: 2), args[0] == "--polar-surface",
              let mode = PolarSurface(rawValue: args[1]) else { throw Issue.launch }
        let allowed: Set<String> = [
            "--renderer", "--cloud-field", "--airframe", "--aircraft", "--airframe-rig",
            "--airframe-optics", "--airliner-paint", "--hangar", "--hangar-state",
            "--flight-handling", "--flight-audio", "--audio-directory", "--wing-light-spill",
            "--storm-precipitation", "--storm-lightning", "--reduce-flashes", "--cloud-surface-shadows"
        ]
        var chart:PolarChart?,rebase=false,wide=false,water=false,aerial=false,sky=false,normals=false,terrainSun=false,landMaterial=false,detailProfile=false,waterClouds=false,history=false,cloudPhase=false,display=false,bloom=false,packedMid=false,packedDetail=false,packedFar=false,packedWater=false
        for index in stride(from: 2, to: args.count, by: 2) {
            if args[index]=="--polar-origin",chart==nil {chart=try mode.chart(args[index+1])}
            else if args[index]=="--polar-rebase",args[index+1]=="original-browser",!rebase {rebase=true}
            else if args[index]=="--polar-coverage",args[index+1]=="original-browser",!wide {wide=true}
            else if args[index]=="--polar-arctic-water",args[index+1]=="original-browser",!water {water=true}
            else if args[index]=="--terrain-aerial",args[index+1]=="original-browser",!aerial {aerial=true}
            else if args[index]=="--sky-radiance",args[index+1]=="original-browser",!sky {sky=true}
            else if args[index]=="--polar-macro-normals",args[index+1]=="original-browser",!normals {normals=true}
            else if args[index]=="--polar-terrain-sun",args[index+1]=="original-browser",!terrainSun {terrainSun=true}
            else if args[index]=="--polar-land-material",args[index+1]=="original-browser",!landMaterial {landMaterial=true}
            else if args[index]=="--polar-detail-profile",args[index+1]=="original-browser",!detailProfile {detailProfile=true}
            else if args[index]=="--polar-water-clouds",args[index+1]=="original-browser",!waterClouds {waterClouds=true}
            else if args[index]=="--cloud-history",args[index+1]=="original-browser",!history {history=true}
            else if args[index]=="--polar-cloud-phase",args[index+1]=="original-browser",!cloudPhase {cloudPhase=true}
            else if args[index]=="--output-transform",args[index+1]=="original-browser",!display {display=true}
            else if args[index]=="--source-bloom",args[index+1]=="original-browser",!bloom {bloom=true}
            else if args[index]=="--polar-packed-mid",args[index+1]=="original-browser",!packedMid {packedMid=true}
            else if args[index]=="--polar-packed-detail",args[index+1]=="original-browser",!packedDetail {packedDetail=true}
            else if args[index]=="--polar-packed-far",args[index+1]=="original-browser",!packedFar {packedFar=true}
            else if args[index]=="--polar-packed-water",args[index+1]=="original-browser",!packedWater {packedWater=true}
            else if !allowed.contains(args[index]) {throw Issue.launch}
        }
        let hdr=stride(from:2,to:args.count,by:2).contains {
            args[$0]=="--renderer" && args[$0+1]=="experimental-hdr"
        }
        guard (!rebase || chart != nil),(!water || (mode == .arctic && wide)),
              (!(aerial || normals) || wide),(!(aerial || sky || normals) || hdr) else {throw Issue.launch}
        guard !terrainSun || normals else {throw Issue.launch}
        guard !landMaterial || (mode == .antarctic && terrainSun && !water) else {throw Issue.launch}
        guard !detailProfile || (wide && hdr) else {throw Issue.launch}
        guard !waterClouds || (water && hdr) else {throw Issue.launch}
        if history || cloudPhase || packedMid {
            let options=stride(from:2,to:args.count,by:2)
            let renderers=options.filter {args[$0]=="--renderer"}
            let clouds=options.filter {args[$0]=="--cloud-field"}
            guard hdr,renderers.count==1,clouds.count==1,args[clouds[0]+1]=="original" else {throw Issue.launch}
        }
        guard !packedMid || (wide && (!water || packedWater) && ((!rebase && !landMaterial) || packedFar))
        else {throw Issue.launch}
        guard (!packedDetail || (packedMid && detailProfile)),(!packedFar || packedDetail) else {throw Issue.launch}
        guard !packedWater || (packedFar && water && normals && !rebase && !terrainSun && !landMaterial)
        else {throw Issue.launch}
        let anchored=cloudPhase && chart != nil
        guard (!cloudPhase || anchored),FlightDisplayTransform.admitsLive(output:display,bloom:bloom,hdr:hdr,
              originalClouds:anchored,localPair:false,geographicWeather:anchored,polarPhase:anchored)
        else {throw Issue.launch}
        return (mode,chart,rebase,wide,water,aerial,sky,normals,terrainSun,landMaterial,detailProfile,waterClouds,
                history,cloudPhase,display,bloom,packedMid,packedDetail,packedFar,packedWater)
    }

    static func cloudLocation(_ chart:PolarChart?,at point:SIMD2<Double>)->SIMD2<Double>? {
        chart?.coordinates(at:point)
    }

    /// Original cloud history is governed by the source atmosphere/camera,
    /// not the detail tile pump. Our distinct canonical chart rebuild still
    /// changes the depth geometry, and is not the same-chart case.
    static func invalidatesCloudHistory(rebuild:Bool,detail:Bool,original:Bool)->Bool {
        rebuild || (detail && !original)
    }

    struct Shift {
        let origin:SIMD2<Double>,chart:PolarChart,flight:FixedWing,surface:SurfaceStream.Snapshot
    }

    /// Preserve the active raster and aircraft, changing only chart metadata
    /// and their frame of reference. A later source patch can replace it.
    func shift(chart:PolarChart,flight:FixedWing,holding previous:SurfaceStream.Snapshot)throws->Shift? {
        try Task.checkCancellation()
        let at=SIMD2(flight.position.x,flight.position.z)
        guard chart.north==(self == .arctic),let nextChart=chart.rebase(at:at) else {return nil}
        guard previous.level.dem==0,previous.level.color==0,previous.mesh.count==Self.side,
              previous.mesh.spacing==Self.step,previous.buildings.isEmpty,
              let oldHeight=previous.mesh.height(at:at) else {throw Issue.launch}
        let translated=try TerrainOriginRebase.convert(previous,origin:at,scale:1)
        guard let newHeight=translated.mesh.height(at:.zero),abs(newHeight-oldHeight)<1e-8
        else {throw Issue.launch}
        var plane=flight
        plane.shiftOrigin(by:at)
        return .init(origin:at,chart:nextChart,flight:plane,surface:translated)
    }

    func admitsReplacement(_ next:SurfaceStream.Snapshot,after previous:SurfaceStream.Snapshot,
                           flight:FixedWing,chartShifted:Bool)->Bool {
        let point=SIMD2(flight.position.x,flight.position.z)
        guard next.generation==previous.generation &+ 1,next.level.dem==0,next.level.color==0,
              let a=previous.mesh.height(at:point),let b=next.mesh.height(at:point) else {return false}
        if !chartShifted {return abs(a-b)<1e-5}
        // A new chart uses source coordinates again, so its procedural field
        // will not equal the held translated pixels. Keep the held patch if
        // replacement is incomplete or would position the plane underground.
        return flight.position.y>max(0,b)
    }

    struct Handoff {
        let origin:SIMD2<Double>,chart:PolarChart,flight:FixedWing,surface:SurfaceStream.Snapshot
        func reproject(_ point:SIMD2<Double>,from previous:GeoAnchor)->SIMD2<Double>? {
            guard let place=previous.originalPolarContinuation(at:point) else {return nil}
            return chart.world(latitude:place.x,longitude:place.y)
        }
    }

    /// Same source chart threshold and origin shift. This controlled path
    /// only leaves an entirely analytic prior window: no measured cell may
    /// be replaced by a synthesized cap. The new cap must be ready first.
    func handoff(anchor:GeoAnchor,flight:FixedWing,holding old:GroundMesh,
                 proceduralSamples:Int,seed:SurfaceStream.Snapshot)throws->Handoff? {
        try Task.checkCancellation()
        let at=SIMD2(flight.position.x,flight.position.z)
        guard proceduralSamples==old.heights.count,hypot(at.x-anchor.center.x,at.y-anchor.center.y)>30_000,
              old.height(at:at) != nil,let point=anchor.originalPolarContinuation(at:at),
              let chart=PolarChart(latitude:point.x,longitude:point.y),
              chart.north==(self == .arctic) else {return nil}
        guard seed.mesh.count==Self.side,seed.mesh.spacing==Self.step,
              seed.mesh.origin == -SIMD2(repeating:Double(Self.side-1)*Self.step/2),
              seed.level.dem==0,seed.level.color==0,seed.buildings.isEmpty,
              seed.rgba.count==Self.side*Self.side*4,
              let height=seed.mesh.height(at:.zero),height.isFinite,flight.position.y>max(0,height)
        else {return nil}
        var shifted=flight
        shifted.shiftOrigin(by:at)
        return .init(origin:at,chart:chart,flight:shifted,surface:seed)
    }

    /// The guarded inverse handoff. Prepare all real raster taps in the
    /// new chart before replacing the active procedural cap. Stock can
    /// switch earlier through a mixed band, which this arm leaves open.
    struct ReturnIntent:Sendable {
        let previous:PolarChart,location:SIMD2<Double>,anchor:GeoAnchor
        static let grid=129,step=125.0,z=10,capacity=36
        private static var radius:Double {Double(grid/2)*step}

        init?(chart:PolarChart,holding old:GroundMesh,at point:SIMD2<Double>) {
            guard hypot(point.x,point.y)>30_000,old.height(at:point) != nil,
                  let location=chart.coordinates(at:point),abs(location.x)<=85.05,
                  let next=GeoAnchor(latitude:location.x,longitude:location.y),
                  // Require the whole 16 km base window and bilinear apron
                  // inside real Mercator rows, not just its center.
                  let addresses=try? Self.addresses(in:next),!addresses.isEmpty
            else {return nil}
            self.previous=chart;self.location=location;anchor=next
        }

        private static func addresses(in anchor:GeoAnchor)throws->[TerrainStream.Address] {
            let edge=SIMD2(repeating:radius)
            return try TerrainStream.addresses(anchor:anchor,zoom:z,min:-edge,max:edge,limit:capacity)
        }
        func plan()throws->[TerrainStream.Address] {try Self.addresses(in:anchor)}
        func project(_ point:SIMD2<Double>)->SIMD2<Double>? {
            guard let coords=previous.coordinates(at:point) else {return nil}
            return anchor.originalPolarContinuation(latitude:coords.x,longitude:coords.y)
        }

        func prepare(from original:TerrainStream)async throws->PreparedReturn {
            let next=try await original.reanchored(at:anchor)
            let window=try await next.update(around:.zero)
            let expected=try plan()
            guard window.proceduralPolarSamples==0,window.addresses==expected,
                  window.mesh.origin == -SIMD2(repeating:Self.radius),
                  window.mesh.count==Self.grid,window.mesh.spacing==Self.step
            else {throw TerrainStream.Issue.coverage}
            return PreparedReturn(intent:self,stream:next,window:window)
        }
    }

    struct PreparedReturn:Sendable {
        let intent:ReturnIntent,stream:TerrainStream,window:TerrainStream.Window

        /// A completing async window cannot move the camera/flight back to
        /// the request position. Transfer the plane's current measured
        /// coordinate only if both complete scenes cover it at safe height.
        func admit(_ flight:FixedWing,holding prior:GroundMesh)->FixedWing? {
            let point=SIMD2(flight.position.x,flight.position.z)
            guard let old=prior.height(at:point),let target=intent.project(point),
                  let next=window.mesh.height(at:target),flight.position.y>max(0,old,next)
            else {return nil}
            var shifted=flight
            shifted.shiftOrigin(by:point-target)
            return shifted
        }
    }

    /// Source atlas-streamer.ts detail intent: optical axis, actual body
    /// altitude, focused lens if present, source thresholds and tie rule.
    struct DetailIntent:Sendable {
        let focus:SIMD2<Double>,profile:SurfaceDetail.Profile
        init?(point:SIMD2<Double>,look:SIMD2<Double>,altitude:Double,lens:(SIMD2<Double>,Double)?=nil) {
            guard point.x.isFinite,point.y.isFinite,look.x.isFinite,look.y.isFinite,altitude.isFinite,
                  lens.map({$0.0.x.isFinite && $0.0.y.isFinite && $0.1.isFinite && $0.1>0}) ?? true
            else {return nil}
            profile=SurfaceDetail.profile(altitude:altitude,frameWidth:lens?.1 ?? .infinity)
            let optical=look/max(0.68,hypot(look.x,look.y))
            focus=lens?.0 ?? point+optical*Double(profile.bias)
            guard focus.x.isFinite,focus.y.isFinite else {return nil}
        }
        func center(holding old:Wide?,force:Bool)->SIMD2<Double> {
            if let old,!force,admits(old) {return old.nearCenter}
            let step=min(500,Double(profile.recenter)*0.5)
            return SIMD2(floor(focus.x/step+0.5),floor(focus.y/step+0.5))*step
        }
        func admits(_ prepared:Wide)->Bool {
            prepared.nearProfile==profile &&
            hypot(focus.x-prepared.nearCenter.x,focus.y-prepared.nearCenter.y)<=Double(profile.recenter)
        }
    }

    struct Wide:Sendable {
        let rings:TerrainCascade
        let farCenter,midCenter,nearCenter:SIMD2<Double>
        let nearProfile:SurfaceDetail.Profile?
        static let farSpan=220_000.0,midSpan=64_000.0
        private static func snap(_ point:SIMD2<Double>,step:Double)->SIMD2<Double> {
            SIMD2(floor(point.x/step+0.5),floor(point.y/step+0.5))*step
        }
        static func next(point:SIMD2<Double>,direction:SIMD2<Double>,previous:Wide?,detail:DetailIntent?,warp:Bool)
            ->(far:SIMD2<Double>,mid:SIMD2<Double>,near:SIMD2<Double>,profile:SurfaceDetail.Profile?)? {
            guard point.x.isFinite,point.y.isFinite,direction.x.isFinite,direction.y.isFinite else {return nil}
            let d=direction/max(0.68,hypot(direction.x,direction.y)),mid=point+d*9_000
            let a=previous?.farCenter,b=previous?.midCenter,c=previous?.nearCenter
            let far=a.flatMap {hypot(point.x-$0.x,point.y-$0.y)<=24_000 ? $0:nil} ?? snap(point,step:6_000)
            let middle=b.flatMap {hypot(mid.x-$0.x,mid.y-$0.y)<=6_000 ? $0:nil} ?? snap(mid,step:1_500)
            let near=detail?.center(holding:previous,force:warp) ??
                (c.flatMap {max(abs(point.x-$0.x),abs(point.y-$0.y))<PolarSurface.strideMeters ? $0:nil}
                 ?? PolarSurface.center(near:point))
            return (far,middle,near,detail?.profile)
        }
    }

    /// Source's separate rectangular windows and scratch pixel centers.
    /// The far/mid draw is a native 256-sample pilot, not the browser's
    /// higher-resolution packed DEM/Canvas or its raster filtering.
    private func wideRing(center:SIMD2<Double>,span:Double,generation:UInt64)throws->TerrainCascade.Ring {
        let origin=center-SIMD2(repeating:span/2),step=span/Double(Self.side-1)
        let north=self == .arctic
        let sampled=step<20 ? PolarTerrain.focusedGround(north:north,origin:origin,span:span) :
            GroundMesh(count:Self.side,spacing:step,origin:origin,sample:{
                Task.isCancelled ? nil:PolarTerrain.height(north:north,world:$0)
            })
        guard let mesh=sampled else {throw TerrainCascade.Issue.invalid}
        let extent=span/Double(Self.side)
        var raw=[UInt8]();raw.reserveCapacity(Self.side*Self.side*4)
        for y in 0..<Self.side {
            try Task.checkCancellation()
            for x in 0..<Self.side {
                let point=origin+SIMD2(Double(x)+0.5,Double(y)+0.5)*extent
                let h=PolarTerrain.height(north:north,world:point),drift=PolarTerrain.drift(world:point)
                let color:SIMD3<Double>
                if !north || h>0.2 {color=SIMD3(216,228,240)*(0.86+drift*0.14)}
                else {color=SIMD3(14,36,58)+SIMD3(10,16,22)*drift}
                raw.append(contentsOf:[UInt8(clamping:Int(color.x.rounded())),UInt8(clamping:Int(color.y.rounded())),
                                       UInt8(clamping:Int(color.z.rounded())),255])
            }
        }
        guard let ring=TerrainCascade.Ring(.init(mesh:mesh,rgba:raw,level:.init(dem:0,color:0),generation:generation))
        else {throw TerrainCascade.Issue.invalid}
        return ring
    }

    struct WideShift {
        let origin:SIMD2<Double>,chart:PolarChart,flight:FixedWing,field:Wide
    }

    func shiftWide(chart:PolarChart,flight:FixedWing,holding old:Wide)throws->WideShift? {
        try Task.checkCancellation()
        let point=SIMD2(flight.position.x,flight.position.z)
        guard chart.north==(self == .arctic),let next=chart.rebase(at:point) else {return nil}
        let translated=try TerrainOriginRebase.convert(old.rings,origin:point,scale:1)
        guard let before=old.rings.flightHeight(at:point),let after=translated.flightHeight(at:.zero),
              abs(after-before)<1e-7,flight.position.y>max(0,before,after)
        else {return nil}
        let field=Wide(rings:translated,farCenter:old.farCenter-point,midCenter:old.midCenter-point,
                       nearCenter:old.nearCenter-point,nearProfile:old.nearProfile)
        var shifted=flight;shifted.shiftOrigin(by:point)
        return WideShift(origin:point,chart:next,flight:shifted,field:field)
    }

    func expanded(point:SIMD2<Double>,direction:SIMD2<Double>,previous:Wide?=nil,
                  rebuildChart:Bool=false,detailIntent:DetailIntent?=nil,warp:Bool=false)throws->Wide? {
        try Task.checkCancellation()
        let basis=rebuildChart ? nil:previous
        guard let plan=Wide.next(point:point,direction:direction,previous:basis,detail:detailIntent,warp:warp)
        else {throw TerrainCascade.Issue.invalid}
        let old=previous?.rings
        let farStable=plan.far==basis?.farCenter,midStable=plan.mid==basis?.midCenter
        let nearStable=plan.near==basis?.nearCenter && plan.profile==basis?.nearProfile
        if farStable && midStable && nearStable {return nil}
        let id=max(old?.far.surface.generation ?? 0,old?.mid?.surface.generation ?? 0,
                   old?.detail?.surface.generation ?? 0) &+ 1
        let far=try ((farStable ? old?.far:nil) ?? wideRing(center:plan.far,span:Wide.farSpan,generation:id))
        let mid=try ((midStable ? old?.mid:nil) ?? wideRing(center:plan.mid,span:Wide.midSpan,generation:id))
        let detail:TerrainCascade.Ring
        if nearStable,let held=old?.detail {detail=held}
        else if let profile=plan.profile {detail=try wideRing(center:plan.near,span:Double(profile.window),generation:id)}
        else if let original=try TerrainCascade.Ring(generate(at:plan.near,generation:id)) {detail=original}
        else {throw TerrainCascade.Issue.invalid}
        let rings=try TerrainCascade(far:far,mid:mid,detail:detail)
        guard rings.flightHeight(at:point) != nil else {throw TerrainCascade.Issue.invalid}
        return Wide(rings:rings,farCenter:plan.far,midCenter:plan.mid,nearCenter:plan.near,nearProfile:plan.profile)
    }

    static func center(near point: SIMD2<Double>) -> SIMD2<Double> {
        let unit = strideMeters
        return SIMD2((point.x/unit).rounded(), (point.y/unit).rounded()) * unit
    }

    /// Match the upstream 256x256 image scratch pad at pixel centers. A
    /// quarter-span move leaves the overlap exactly aligned, even below zero.
    func generate(at center: SIMD2<Double>, generation: UInt64) throws -> SurfaceStream.Snapshot {
        let origin = center - SIMD2(repeating: Double(Self.side-1)*Self.step/2)
        var rgba = [UInt8]()
        rgba.reserveCapacity(Self.side*Self.side*4)
        func byte(_ value: Double) -> UInt8 { UInt8(clamping: Int(value.rounded())) }
        let mesh = GroundMesh(count: Self.side, spacing: Self.step, origin: origin) { point in
            let h=PolarTerrain.height(north:self == .arctic,world:point)
            let drift=PolarTerrain.drift(world:point)
            if self == .antarctic || h > 0.2 {
                let shade = 0.86 + drift*0.14
                rgba.append(byte(216*shade)); rgba.append(byte(228*shade)); rgba.append(byte(240*shade))
            } else {
                rgba.append(byte(14 + drift*10)); rgba.append(byte(36 + drift*16)); rgba.append(byte(58 + drift*22))
            }
            rgba.append(255)
            return h
        }
        guard let mesh else { throw Issue.launch }
        return .init(mesh: mesh, rgba: rgba, level: .init(dem: 0,color: 0), generation: generation)
    }
}

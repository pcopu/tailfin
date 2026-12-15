import Foundation
import TailfinCore

/// Multi-scene covered capture using the same native flight and camera state
/// as the standalone take; terrain is frozen at each original recorder cut.
enum DirectedShowcase {
    static func prepare(plan:ShowcasePlan,catalog:LocalAtlas,archives:URL)async throws->ShowcasePreflight.Take {
        let sequence=try ShowcaseDirector.compile(plan)
        guard let first=sequence.first,sequence.filter({$0.frame.cut}).count<=12 else {throw ShowcasePlan.Issue.plan}
        var start:PreparedFlyby?,flight:FixedWing?,boot:LocalCaptureTerrain.Result?,current:LocalCaptureTerrain.Result?
        var location:PreparedFlyby?,pointer:SIMD2<Double>?,camera=CameraInput()
        var frames=[ShowcasePreflight.RenderFrame](),poses=[ShowcasePreflight.Pose]()
        var cuts=[Int:LocalCaptureTerrain.Result]()
        var ancillary=[Int:LocalCaptureAncillary.Prepared](),cutIndex=0
        let directory=archives.standardizedFileURL
        let marker=directory.appendingPathComponent("ancillary-index.json")
        let withAncillary=FileManager.default.fileExists(atPath:marker.path)
        if withAncillary {
            let spec=try JSONDecoder().decode([String:Int].self,from:HangarFinishes.read(marker,cap:1024))
            guard spec==["version":1] else {throw ShowcasePlan.Issue.detail}
        }
        let epoch=CaptureTerrainEpoch(),token=await epoch.begin()
        for step in sequence {
            try Task.checkCancellation()
            let f=step.frame
            guard let destination=catalog.destinations.first(where:{$0.id==step.location.id})
            else {throw ShowcasePlan.Issue.detail}
            let flyby:FlightPlaceCode.Frame?
            if case .overfly(_,let mode)=step.location {flyby=try destination.frame(step.profile,mode:mode)}
            else {flyby=nil}
            if let span=f.span {
                let root=directory.appendingPathComponent("cut-\(f.index)",isDirectory:true)
                let anchor:GeoAnchor
                if f.relocate {
                    guard let next=GeoAnchor(latitude:flyby?.lat ?? destination.lat,longitude:flyby?.lon ?? destination.lon)
                    else {throw ShowcasePlan.Issue.detail}
                    anchor=next
                } else {
                    guard let old=location?.anchor else {throw ShowcasePlan.Issue.detail}
                    anchor=old
                }
                let focus=try LocalCaptureTerrain.captureFocus(root)
                let packed=try await LocalCaptureTerrain.prepare(root,anchor:anchor,span:span,subject:focus,epoch:epoch,token:token)
                cuts[f.index]=packed;current=packed;cutIndex=f.index
                if boot==nil {boot=packed}
                if f.relocate {
                    let launched:PreparedFlyby
                    if let flyby {
                        launched=try PreparedFlyby.make(flyby,anchor:anchor,mesh:packed.rings.far.mesh)
                    } else {
                        guard let ground=packed.rings.height(at:.zero) else {throw ShowcasePlan.Issue.detail}
                        let alt=Altitude.target(selected:destination.recommendedAltM,terrainPeak:ground).selected
                        launched=PreparedFlyby(anchor:anchor,position:SIMD3(0,max(ground+65,alt),0),
                            yaw:(-destination.headingDeg * .pi/180).truncatingRemainder(dividingBy:2 * .pi),
                            weather:step.weather,sun:step.sun,coverage:step.coverage,camera:step.shot,orbit:nil,subject:nil)
                    }
                    flight=FixedWing(tuning:step.profile.tuning,position:launched.position,yaw:launched.yaw,altitude:launched.position.y)
                    location=launched
                    if start==nil {start=launched}
                }
            }
            guard let covered=current,let scene=location,var state=flight else {throw ShowcasePlan.Issue.detail}
            if f.index==0 || f.actions.contains("setShot") || f.actions.contains("overfly") {
                camera.select(step.shot,cockpitPitchDegrees:step.profile.cockpitPitchDegrees)
            }
            if f.relocate {
                pointer=nil
                if let orbit=scene.orbit {camera.restoreFlyby(orbit,mode:step.shot)}
            }
            let fov=scene.subject?.fov ?? 26
            for event in step.pointers {
                let p=SIMD2(event.x,event.y)
                switch event.kind {
                case "down": pointer=p
                case "move":
                    if let last=pointer {camera.drag(horizontal:p.x-last.x,vertical:p.y-last.y,subjectFOV:fov)}
                    pointer=p
                case "up": pointer=nil
                case "wheel": camera.scroll(p.y,subjectFOV:fov)
                default: throw ShowcasePlan.Issue.plan
                }
            }
            func advance(_ dt:Double,_ t:Double) {
                state.step(FlightStep(dt:dt,elapsed:t,weather:step.weather),
                    ground:{x,z in covered.rings.height(at:SIMD2(x,z)) ?? .nan},
                    surroundingPeak:{x,z,y in TerrainLookahead.peak(at:SIMD2(x,z),yaw:y,
                        elevation:{covered.rings.height(at:$0) ?? .nan},
                        regionalMax:{covered.rings.far.mesh.maximum(near:$0,radius:$1)})})
            }
            var warmup=[ShowcasePreflight.Warmup]()
            for tick in 0..<f.warmup {
                let t=f.elapsed-f.dt-Double(f.warmup-tick-1)/60
                advance(1/60,t)
                warmup.append(.init(flight:state,elapsed:t))
            }
            advance(f.dt,f.elapsed)
            let p=state.position
            guard p.x.isFinite,p.y.isFinite,p.z.isFinite,covered.rings.far.contains(SIMD2(p.x,p.z))
            else {throw ShowcasePlan.Issue.detail}
            if withAncillary {
                let sunY=Daylight.direction(for:step.sun).y
                if f.cut {ancillary[cutIndex]=try LocalCaptureAncillary.prepare(covered,altitude:p.y,sunY:sunY)}
                guard let ready=ancillary[cutIndex] else {throw ShowcasePlan.Issue.detail}
                try ready.validate(CaptureAncillaryPlan(anchor:covered.anchor,focus:covered.plan.windows[2].center,
                    cityFocus:ready.cityFocus,altitude:p.y,sunY:sunY,transportation:ready.transportation))
            }
            flight=state
            frames.append(.init(flight:state,camera:camera,director:f,subject:scene.subject,warmup:warmup))
            poses.append(.init(index:f.index,time:Double(f.index+1)/Double(plan.fps),position:[p.x,p.y,p.z],
                               camera:camera.saved,heading:state.instruments.headingDegrees))
        }
        guard let start,let boot,let initial=boot.rings.detail else {throw ShowcasePlan.Issue.detail}
        for snapshot in cuts.values {try await snapshot.ensure()}
        for item in ancillary.values {try item.ensure()}
        let p=start.subject?.point ?? SIMD2(start.position.x,start.position.z)
        let report=ShowcasePreflight.Report(destination:first.location.id,aircraft:first.frame.aircraft,weather:first.frame.weather,
            shot:first.frame.shot,elevationZoom:initial.surface.level.dem,imageryZoom:initial.surface.level.color,
            spanMeters:boot.plan.profile.window,sun:first.frame.heading,subject:[p.x,start.subject?.elevation ?? 0,p.y,start.subject?.fov ?? 0],
            poses:poses,verifiedTiles:[boot.plan.dem.count,boot.plan.imagery.count],
            verifiedAncillary:withAncillary ? ancillary.mapValues(\.counts):nil)
        return .init(report:report,start:start,surface:boot.rings.far.surface,aircraft:first.profile,clock:plan.fps,
                     frames:frames,capturedTerrain:boot,cutTerrain:cuts,ancillary:ancillary)
    }
}

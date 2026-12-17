import Foundation
import TailfinCore

/// Multi-scene covered capture using the same native flight and camera state
/// as the standalone take; terrain is frozen at each original recorder cut.
enum DirectedShowcase {
    static func cloudPhase(plan:ShowcasePlan,catalog:LocalAtlas,sequence:[ShowcaseDirector.Step])throws->[ShowcaseCloudPhase.Frame] {
        try ShowcaseCloudPhase.prepare(plan,sequence:sequence) { location in
            guard let destination=catalog.destinations.first(where:{$0.id==location.id})
            else {throw ShowcasePlan.Issue.detail}
            switch location {
            case .coordinate,.alpineReset:
                throw ShowcasePlan.Issue.unsupported // handled directly by the phase decoder
            case .region,.openOcean:
                return .init(geographic:SIMD2(destination.lat,destination.lon))
            case .overfly(_,let mode):
                guard let launch=mode == .formation ? destination.launch:destination.direct,
                      let weather=Weather(rawValue:launch.weather) else {throw ShowcasePlan.Issue.detail}
                return .init(geographic:SIMD2(launch.lat,launch.lon),
                             automatic:.init(weather:weather,coverage:launch.cloudCoverage,
                                             sun:SIMD2(launch.sunElevation,launch.sunAzimuth)))
            }
        }
    }
    static func prepare(plan:ShowcasePlan,catalog:LocalAtlas,archives:URL,sourcePhase:Bool=false,sourceNightLights:Bool=false,sourceCityShadowFocus:Bool=false,sourceCityShrink:Bool=false,sourceCityGround:Bool=false,sourceHarborWetGate:Bool=false,sourceCityPriority:Bool=false,sourceCityRoofPlant:Bool=false,sourceCityManhattan:Bool=false,sourceCityManhattanMaterial:Bool=false,sourceCityBrooklyn:Bool=false,sourceCityBridges:Bool=false,sourceCityMonuments:Bool=false,sourceCityAuthoredMaterial:Bool=false)async throws->ShowcasePreflight.Take {
        let sequence=try ShowcaseDirector.compile(plan,sourceAtmosphere:sourcePhase)
        let phases=sourcePhase ? try cloudPhase(plan:plan,catalog:catalog,sequence:sequence):nil
        guard let first=sequence.first,sequence.filter({$0.frame.cut}).count<=12 else {throw ShowcasePlan.Issue.plan}
        var start:PreparedFlyby?,flight:FixedWing?,boot:LocalCaptureTerrain.Result?,current:LocalCaptureTerrain.Result?
        var location:PreparedFlyby?,pointer:SIMD2<Double>?,camera=CameraInput()
        var frames=[ShowcasePreflight.RenderFrame](),poses=[ShowcasePreflight.Pose]()
        var bodyDensity=ShowcaseCloudPhase.BodyDensity()
        var cuts=[Int:LocalCaptureTerrain.Result]()
        var ancillary=[Int:LocalCaptureAncillary.Prepared](),cutIndex=0
        let directory=archives.standardizedFileURL
        let marker=directory.appendingPathComponent("ancillary-index.json")
        let withAncillary=FileManager.default.fileExists(atPath:marker.path)
        if withAncillary {
            let spec=try JSONDecoder().decode([String:Int].self,from:HangarFinishes.read(marker,cap:1024))
            guard spec==["version":1] else {throw ShowcasePlan.Issue.detail}
        }
        var reservedNight=Set<Int>()
        if sourceNightLights {
            guard withAncillary,let phases,phases.count==sequence.count,sequence.first?.frame.cut==true
            else {throw ShowcaseRendering.Issue.mappedNightLights}
            var cut=0
            for (step,phase) in zip(sequence,phases) {
                if step.frame.cut {cut=step.frame.index}
                // Stock prepareCapture asks for the mosaic at this
                // irradiance guard, while the shader needs it only below .025.
                if Daylight.direction(for:phase.conditions.sun).y<0.064 {reservedNight.insert(cut)}
            }
        }
        let epoch=CaptureTerrainEpoch(),token=await epoch.begin()
        for step in sequence {
            try Task.checkCancellation()
            let fieldTimeline=phases?[step.frame.index],bound=fieldTimeline?.conditions
            let f=step.frame.resolvingAtmosphere(bound),weather=bound?.weather ?? step.weather
            guard fieldTimeline.map({$0.beforeWarmup.count==f.warmup}) ?? true
            else {throw ShowcasePlan.Issue.detail}
            let sun=bound?.sun ?? step.sun,coverage=bound?.coverage ?? step.coverage
            let destination=catalog.destinations.first(where:{$0.id==step.location.id})
            let fix=step.location.fix,alpineReset=step.location == .alpineReset
            guard fix != nil || destination != nil || alpineReset else {throw ShowcasePlan.Issue.detail}
            var launch:PreparedFlyby?
            var preparedDeparture:FixedWing?
            let flyby:FlightPlaceCode.Frame?
            if case .overfly(_,let mode)=step.location {
                guard let destination else {throw ShowcasePlan.Issue.detail}
                flyby=try destination.frame(step.profile,mode:mode)
            } else {flyby=nil}
            if let span=f.span {
                let root=directory.appendingPathComponent("cut-\(f.index)",isDirectory:true)
                let anchor:GeoAnchor
                if f.relocate {
                    let stock=alpineReset ? FlightRegion.swissAlps.reference:nil
                    guard let lat=stock?.x ?? flyby?.lat ?? fix?.geographic.x ?? destination?.lat,
                          let lon=stock?.y ?? flyby?.lon ?? fix?.geographic.y ?? destination?.lon,
                          let next=GeoAnchor(latitude:lat,longitude:lon)
                    else {throw ShowcasePlan.Issue.detail}
                    anchor=next
                } else {
                    guard let old=location?.anchor else {throw ShowcasePlan.Issue.detail}
                    anchor=old
                }
                let focus=try LocalCaptureTerrain.captureFocus(root)
                let packed=try await LocalCaptureTerrain.prepare(root,anchor:anchor,span:span,subject:focus,epoch:epoch,token:token,sourceCityShadowFocus:sourceCityShadowFocus)
                cuts[f.index]=packed;current=packed;cutIndex=f.index
                if boot==nil {boot=packed}
                if f.relocate {
                    var launched:PreparedFlyby
                    if let flyby {
                        launched=try PreparedFlyby.make(flyby,anchor:anchor,mesh:packed.rings.far.mesh)
                    } else if alpineReset {
                        let region=FlightRegion.swissAlps
                        guard packed.rings.height(at:region.spawn) != nil else {throw ShowcasePlan.Issue.detail}
                        let seed=FixedWing.departure(tuning:step.profile.tuning,point:region.spawn,yaw:region.yaw,
                            altitude:7000,waypoints:region.route,elevation:{packed.rings.height(at:$0) ?? .nan},
                            regionalMax:{packed.rings.far.mesh.maximum(near:$0,radius:$1)})
                        preparedDeparture=seed
                        // Same landmark that syncRegion supplies to the camera rig.
                        let subject=SurveyCamera.Subject(point:SIMD2(-1320,4820),elevation:4158,fov:42)
                        launched=PreparedFlyby(anchor:anchor,position:seed.position,yaw:seed.yaw,
                            weather:step.weather,sun:step.sun,coverage:step.coverage,camera:step.shot,orbit:nil,subject:subject)
                    } else {
                        guard let ground=packed.rings.height(at:.zero) else {throw ShowcasePlan.Issue.detail}
                        let recommendation:Double,heading:Double
                        if let fix {
                            heading=fix.heading
                            var selected=flight?.selectedAltitude ?? 7000
                            for command in step.commands {
                                if case .relocation=command {break}
                                if case .altitude(let requested)=command {
                                    selected=Altitude.target(selected:requested,terrainPeak:0).selected
                                }
                            }
                            recommendation=fix.recommendedAltitude ?? selected
                        } else {
                            guard let destination else {throw ShowcasePlan.Issue.detail}
                            recommendation=destination.recommendedAltM;heading=destination.headingDeg
                        }
                        let yaw=(-heading * .pi/180).truncatingRemainder(dividingBy:2 * .pi)
                        if fix != nil {
                            preparedDeparture=FixedWing.departure(tuning:step.profile.tuning,point:.zero,yaw:yaw,
                                altitude:recommendation,waypoints:[],elevation:{packed.rings.height(at:$0) ?? .nan},
                                regionalMax:{packed.rings.far.mesh.maximum(near:$0,radius:$1)})
                        }
                        let alt=Altitude.target(selected:recommendation,terrainPeak:ground).selected
                        let position=preparedDeparture?.position ?? SIMD3(0,max(ground+65,alt),0)
                        launched=PreparedFlyby(anchor:anchor,position:position,yaw:yaw,
                            weather:step.weather,sun:step.sun,coverage:step.coverage,camera:step.shot,orbit:nil,subject:nil)
                    }
                    if bound != nil {launched=launched.retainingConditions(weather:weather,sun:sun,coverage:coverage)}
                    if sourcePhase && !alpineReset {
                        guard abs(launched.position.x)<1e-6,abs(launched.position.z)<1e-6
                        else {throw ShowcasePlan.Issue.detail}
                    }
                    launch=launched;location=launched
                    if start==nil {start=launched}
                }
            }
            guard let covered=current,let scene=location else {throw ShowcasePlan.Issue.detail}
            func depart(_ from:PreparedFlyby,autopilot:Bool)->FixedWing {
                FixedWing(tuning:step.profile.tuning,position:from.position,yaw:from.yaw,altitude:from.position.y,autopilot:autopilot)
            }
            var state=flight ?? depart(scene,autopilot:true)
            if f.index==0 {
                guard let initial=FlightCameraMode(rawValue:plan.initialShot) else {throw ShowcasePlan.Issue.plan}
                camera.select(initial,cockpitPitchDegrees:step.profile.cockpitPitchDegrees)
            }
            var cockpitSnap:CameraInput?
            for command in step.commands {
                switch command {
                case .shot(let mode):
                    if camera.cut(to:mode,cockpitPitchDegrees:step.profile.cockpitPitchDegrees) {cockpitSnap=nil}
                case .relocation(let mode):
                    guard let launch else {throw ShowcasePlan.Issue.detail}
                    // Like original spawn: reset trim/flaps/flight pose, but
                    // retain the current autopilot setting across the cut.
                    if var seed=preparedDeparture {
                        seed.setAutopilot(state.autopilot);state=seed
                    } else {
                        state=depart(launch,autopilot:state.autopilot)
                    }
                    pointer=nil
                    if let mode {
                        cockpitSnap=nil
                        camera.select(mode,cockpitPitchDegrees:step.profile.cockpitPitchDegrees)
                        if let orbit=launch.orbit {camera.restoreFlyby(orbit,mode:mode)}
                    } else {
                        let old=camera.saved,mode=camera.mode
                        camera.select(mode,cockpitPitchDegrees:step.profile.cockpitPitchDegrees)
                        if mode == .cockpit {_ = camera.restore(old,mode:mode)}
                    }
                case .resetAlpine:
                    guard let seed=preparedDeparture,alpineReset else {throw ShowcasePlan.Issue.detail}
                    state=seed;pointer=nil;cockpitSnap=nil
                    camera.select(.chase,cockpitPitchDegrees:step.profile.cockpitPitchDegrees)
                case .cockpitLook(let yaw,let pitch):
                    camera.setCockpitLook(yawDegrees:yaw,pitchDegrees:pitch);cockpitSnap=camera
                case .autopilot(let value):state.setAutopilot(value)
                case .flaps(let value):state.setFlaps(value)
                case .altitude(let value):state.selectAltitude(value);advance(0,f.warmupStart)
                }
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
            @discardableResult func advance(_ dt:Double,_ t:Double,_ probe:ShowcaseCloudPhase.BodyProbe?=nil)->Double? {
                let cloud=probe.map {bodyDensity.sample(at:state.position,weather:weather,coverage:coverage,probe:$0)}
                state.step(FlightStep(dt:dt,elapsed:t,weather:weather,inCloud:cloud ?? 0),
                    ground:{x,z in covered.rings.height(at:SIMD2(x,z)) ?? .nan},
                    surroundingPeak:{x,z,y in TerrainLookahead.peak(at:SIMD2(x,z),yaw:y,
                        elevation:{covered.rings.height(at:$0) ?? .nan},
                        regionalMax:{covered.rings.far.mesh.maximum(near:$0,radius:$1)})})
                return cloud
            }
            var warmup=[ShowcasePreflight.Warmup]()
            var time=f.warmupStart
            for i in 0..<f.warmup {
                time+=f.warmupDt
                advance(f.warmupDt,time,fieldTimeline?.beforeWarmup[i])
                warmup.append(.init(flight:state,elapsed:time,dt:f.warmupDt))
            }
            let body=advance(f.dt,f.elapsed,fieldTimeline?.beforePicture)
            let p=state.position
            guard p.x.isFinite,p.y.isFinite,p.z.isFinite,covered.rings.far.contains(SIMD2(p.x,p.z))
            else {throw ShowcasePlan.Issue.detail}
            if withAncillary {
                let sunY=Daylight.direction(for:sun).y
                let reserved=reservedNight.contains(cutIndex)
                if f.cut {ancillary[cutIndex]=try LocalCaptureAncillary.prepare(covered,altitude:p.y,sunY:sunY,reservesNight:reserved,sourceCityShrink:sourceCityShrink,sourceCityGround:sourceCityGround,sourceHarborWetGate:sourceHarborWetGate,sourceCityPriority:sourceCityPriority,sourceCityRoofPlant:sourceCityRoofPlant,sourceCityManhattan:sourceCityManhattan,sourceCityManhattanMaterial:sourceCityManhattanMaterial,sourceCityBrooklyn:sourceCityBrooklyn,sourceCityBridges:sourceCityBridges,sourceCityMonuments:sourceCityMonuments,sourceCityAuthoredMaterial:sourceCityAuthoredMaterial)}
                if reserved,ancillary[cutIndex]?.plan.night.isEmpty != false {throw ShowcaseRendering.Issue.mappedNightLights}
                guard let ready=ancillary[cutIndex] else {throw ShowcasePlan.Issue.detail}
                try ready.validate(CaptureAncillaryPlan(anchor:covered.anchor,focus:covered.plan.windows[2].center,
                    cityFocus:ready.cityFocus,altitude:p.y,sunY:sunY,transportation:ready.transportation),allowsDormantNight:reserved)
            }
            flight=state
            frames.append(.init(flight:state,camera:camera,director:f,cockpitSnap:cockpitSnap,subject:scene.subject,warmup:warmup))
            poses.append(.init(index:f.index,time:Double(f.index+1)/Double(plan.fps),position:[p.x,p.y,p.z],
                               camera:camera.saved,heading:state.instruments.headingDegrees,
                               controls:.init(autopilot:state.autopilot,flaps:state.flapsTarget,actualFlaps:state.flapsActual,
                                              selectedAltitude:state.selectedAltitude,simulationTime:f.elapsed,originalBodyCloud:body)))
        }
        guard let start,let boot,let initial=boot.rings.detail,let state=frames.first?.director else {throw ShowcasePlan.Issue.detail}
        for snapshot in cuts.values {try await snapshot.ensure()}
        for item in ancillary.values {try item.ensure()}
        let p=start.subject?.point ?? SIMD2(start.position.x,start.position.z)
        var report=ShowcasePreflight.Report(destination:first.location.id,aircraft:first.frame.aircraft,weather:state.weather,
            shot:first.frame.shot,elevationZoom:initial.surface.level.dem,imageryZoom:initial.surface.level.color,
            spanMeters:boot.plan.profile.window,sun:state.heading,subject:[p.x,start.subject?.elevation ?? 0,p.y,start.subject?.fov ?? 0],
            poses:poses,verifiedTiles:[boot.plan.dem.count,boot.plan.imagery.count],
            verifiedAncillary:withAncillary ? ancillary.mapValues(\.counts):nil,preparedCloudFrames:phases?.count)
        if sourceNightLights {
            guard Set(ancillary.keys)==Set(cuts.keys) else {throw ShowcaseRendering.Issue.mappedNightLights}
            report.plannedMappedNightCuts=reservedNight.sorted()
        }
        return .init(report:report,start:start,surface:boot.rings.far.surface,aircraft:first.profile,clock:plan.fps,
                     frames:frames,capturedTerrain:boot,cutTerrain:cuts,ancillary:ancillary,cloudPhase:phases)
    }
}

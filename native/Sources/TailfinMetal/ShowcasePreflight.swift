import Foundation
import TailfinCore

/// Offline preflight for one authored overflight. Reports port flight/camera
/// state, not a prerecorded movie or proof that Apple's live renderer ran.
enum ShowcasePreflight {
    struct Pose:Encodable {
        let index:Int
        let time:Double
        let position:[Double]
        let camera:CameraInput.Saved
        let heading:Double
        var controls:ControlState?=nil
    }
    struct ControlState:Encodable {
        let autopilot:Bool
        let flaps,actualFlaps,selectedAltitude,simulationTime:Double
        var originalBodyCloud:Double?=nil
    }
    struct Report:Encodable {
        let destination,aircraft,weather:String
        let shot,elevationZoom,imageryZoom:Int
        let spanMeters:Double
        let sun,subject:[Double]
        let poses:[Pose]
        let verifiedTiles:[Int]?
        var verifiedAncillary:[Int:[Int]]?=nil
        var preparedCloudFrames:Int?=nil
        var cameraStartupAdmitted:Bool?=nil
        var plannedDisplayTransform:FlightDisplayTransform?=nil
        var plannedSourceBloom:Bool?=nil
        var plannedSourceSky:Bool?=nil
        var plannedTerrainAerial:Bool?=nil
        var plannedPackedTerrainSun:Bool?=nil
        var plannedGeographicLandClimate:Bool?=nil
        var plannedGroundIlluminant:Bool?=nil
        var plannedDaylightCloudShadow:Bool?=nil
        var plannedLunarCloudKey:Bool?=nil
        var plannedMappedLunarReflection:Bool?=nil
        var plannedPackedGeometricBump:Bool?=nil
        var plannedThermalBasinCuts:[Int]?=nil
        var plannedMappedNightCuts:[Int]?=nil
        var plannedExteriorPrecipitation:Bool?=nil
        var plannedPackedSpectralWater:Bool?=nil
        var plannedCityAerialVertices:[Int:Int]?=nil
        var plannedCityCurvatureVertices:[Int:Int]?=nil
        var plannedCityShadowFocus:[Int:[Double]]?=nil
        var plannedCityShadowCadence:Bool?=nil
        var plannedShrunkCityVertices:[Int:Int]?=nil
        var plannedCityRestY:[Int:[Float]]?=nil
        var plannedPackedCityGround:[Int:LocalCaptureAncillary.GroundEvidence]?=nil
        var plannedCityIrradianceVertices:[Int:Int]?=nil
        var plannedCityRoofVertices:[Int:Int]?=nil
        var plannedCityStreetVertices:[Int:Int]?=nil
        var plannedHarborWetTiles:[Int:Int]?=nil
        var plannedHarborIrradianceVertices:[Int:Int]?=nil
        var plannedHarborPhotoVertices:[Int:Int]?=nil
        var plannedHarborSolarVertices:[Int:Int]?=nil
        var plannedHarborAerialVertices:[Int:Int]?=nil
        var plannedHarborCloudVertices:[Int:Int]?=nil
        var plannedCityPriority:[Int:LocalCaptureAncillary.PriorityEvidence]?=nil
        var plannedCityRoofPlant:[Int:LocalCaptureAncillary.RoofEvidence]?=nil
        var plannedCityManhattan:[Int:LocalCaptureAncillary.ManhattanEvidence]?=nil
        var plannedCityManhattanMaterials:[Int:Int]?=nil
        var plannedCoveredBrooklyn:[Int:LocalCaptureAncillary.BrooklynEvidence]?=nil
        var plannedCoveredBridges:[Int:[String:LocalCaptureAncillary.BrooklynEvidence]]?=nil
        var plannedCoveredMonuments:[Int:[String:LocalCaptureAncillary.MonumentEvidence]]?=nil
        var plannedCoveredAuthoredMaterials:[Int:[String:LocalCaptureAncillary.MaterialEvidence]]?=nil
    }

    struct Take {
        let report:Report
        let start:PreparedFlyby
        let surface:SurfaceStream.Snapshot
        let aircraft:FlightAirframe
        let clock:Int
        let frames:[RenderFrame]
        let capturedTerrain:LocalCaptureTerrain.Result?
        var cutTerrain:[Int:LocalCaptureTerrain.Result]=[:]
        var ancillary:[Int:LocalCaptureAncillary.Prepared]=[:]
        var cloudPhase:[ShowcaseCloudPhase.Frame]?=nil
        // Original atmosphere-rig.ts switches the volume key to the
        // moon below -4°. A mapped take must own all receivers before launch.
        func validateCloudShadow(_ mode:ShowcaseRendering.CloudShadow)throws {
            guard let cloudPhase,!cloudPhase.isEmpty,
                  cloudPhase.allSatisfy({(-90...90).contains($0.conditions.sun.x)})
            else {throw ShowcaseRendering.Issue.options}
            if mode == .daylight,!cloudPhase.allSatisfy({$0.conditions.sun.x>=(-4)}) {
                throw ShowcaseRendering.Issue.nightCloudShadow
            }
            guard mode.admitsMappedCuts(Set(ancillary.keys),packed:Set(cutTerrain.keys))
            else {throw ShowcaseRendering.Issue.mappedCloudShadow}
        }
        func validatePackedGeometricBump()throws {
            let scheduled=Set(frames.compactMap { item in
                item.director.flatMap {$0.cut ? $0.index:nil}
            })
            guard !scheduled.isEmpty,Set(cutTerrain.keys)==scheduled,
                  cutTerrain.values.allSatisfy({$0.rings.mid?.opacity==1 && $0.rings.detail?.opacity==1})
            else {throw ShowcasePlan.Issue.detail}
        }
        func packedThermalBasin()throws->[Int:SIMD2<Double>] {
            guard let cloudPhase,!cloudPhase.isEmpty else {throw ShowcasePlan.Issue.detail}
            var admitted=[Int:SIMD2<Double>]()
            for (index,cut) in cutTerrain {
                guard let point=HydrothermalBasin.origin(in:cut.anchor) else {throw ShowcasePlan.Issue.detail}
                let span=SIMD2<Double>(repeating:280),far=cut.rings.far
                let upper=far.mesh.origin+SIMD2(repeating:far.span)
                // Cut is geographically unrelated; no feature in this scene.
                if (point+span).x<far.mesh.origin.x || (point+span).y<far.mesh.origin.y ||
                   (point-span).x>upper.x || (point-span).y>upper.y {continue}
                guard let exact=HydrothermalBasin.coveredOrigin(in:cut.anchor,rings:cut.rings)
                else {throw ShowcasePlan.Issue.detail}
                admitted[index]=exact
            }
            guard !admitted.isEmpty else {throw ShowcasePlan.Issue.detail}
            return admitted
        }
        func validateSpectralWater()throws {
            guard !cutTerrain.isEmpty,Set(ancillary.keys)==Set(cutTerrain.keys),
                  cutTerrain.values.allSatisfy({$0.rings.mid?.opacity==1 && $0.rings.detail?.opacity==1})
            else {throw ShowcaseRendering.Issue.mappedSpectralWater}
        }
        func cityAerialVertices()throws->[Int:Int] {try admittedCityVertices(.mappedCityAerial)}
        func cityCurvatureVertices()throws->[Int:Int] {try admittedCityVertices(.mappedCityCurvature)}
        func cityShadowFocus()throws->[Int:SIMD3<Double>] {
            let counts=try admittedCityVertices(.mappedCityShadowFocus)
            var result=[Int:SIMD3<Double>]()
            for (cut,n) in counts where n>0 {
                guard let point=cutTerrain[cut]?.cityShadowFocus,
                      ancillary[cut]?.cityFocus==SIMD2(point.x,point.z),point.y.isFinite
                else {throw ShowcaseRendering.Issue.mappedCityShadowFocus}
                result[cut]=point
            }
            return result
        }
        func validateCityShadowCadence()throws {
            _=try cityShadowFocus()
            let closed=cutTerrain.keys.sorted()
            guard closed.first==0,closed.dropFirst().allSatisfy({frames.indices.contains($0) && frames[$0].director?.relocate==true})
            else {throw ShowcaseRendering.Issue.mappedCityShadowCadence}
        }
        func cityShrink()throws->[Int:Int] {
            let counts=try admittedCityVertices(.mappedCityShrink)
            var result=[Int:Int]()
            for (cut,all) in counts {
                guard let changed=ancillary[cut]?.shrunkVertices,(0...all).contains(changed),changed%3==0
                else {throw ShowcaseRendering.Issue.mappedCityShrink}
                result[cut]=changed
            }
            return result
        }
        func cityRestY()throws->[Int:[Float]] {
            let counts=try admittedCityVertices(.mappedCityShrink)
            var result=[Int:[Float]]()
            for (cut,all) in counts {
                guard let range=ancillary[cut]?.restYRange,range.count==(all>0 ? 2:0),
                      range.allSatisfy(\.isFinite)
                else {throw ShowcaseRendering.Issue.mappedCityShrink}
                result[cut]=range
            }
            return result
        }
        func cityGrounding()throws->[Int:LocalCaptureAncillary.GroundEvidence] {
            let counts=try admittedCityVertices(.mappedCityGround)
            var result=[Int:LocalCaptureAncillary.GroundEvidence]()
            for (cut,all) in counts {
                guard let proof=ancillary[cut]?.packedGround,proof.vertices==all,
                      (0...all).contains(proof.changedVertices),proof.changedVertices%3==0,
                      proof.groundRange.count==(all>0 ? 2:0),proof.groundRange.allSatisfy({$0.isFinite && $0>=0})
                else {throw ShowcaseRendering.Issue.mappedCityGround}
                result[cut]=proof
            }
            return result
        }
        func cityPriority()throws->[Int:LocalCaptureAncillary.PriorityEvidence] {
            let counts=try admittedCityVertices(.mappedCityPriority)
            var checked=[Int:LocalCaptureAncillary.PriorityEvidence]()
            for (cut,n) in counts {
                guard let item=ancillary[cut],let proof=item.cityPriority,
                      proof.vertices==n,(0...item.plan.cities.count).contains(proof.tiles),
                      (0...proof.tiles).contains(proof.truncatedTiles),
                      (0...proof.tiles*22_000).contains(proof.indexedVertices),
                      (proof.indexedVertices>0)==(proof.firstHeight != nil && proof.lastHeight != nil)
                else {throw ShowcaseRendering.Issue.mappedCityPriority}
                checked[cut]=proof
            }
            return checked
        }
        func cityRoofPlant()throws->[Int:LocalCaptureAncillary.RoofEvidence] {
            _=try cityPriority()
            _=try cityGrounding()
            _=try cityShrink()
            var result=[Int:LocalCaptureAncillary.RoofEvidence]()
            for (cut,item) in ancillary {
                guard let proof=item.roofPlant,(0...item.plan.cities.count*42).contains(proof.candidates),
                      (0...proof.candidates).contains(proof.roofs),proof.vertices<=item.city.count,
                      (proof.roofs*30...proof.roofs*120).contains(proof.vertices),proof.vertices%30==0,
                      proof.restYRange.count==(proof.vertices==0 ? 0:2),proof.restYRange.allSatisfy(\.isFinite)
                else {throw ShowcaseRendering.Issue.mappedCityRoofPlant}
                result[cut]=proof
            }
            return result
        }
        func cityManhattan()throws->[Int:LocalCaptureAncillary.ManhattanEvidence] {
            _=try cityGrounding()
            let allowed:Set<String>=["empire","oneWorld"]
            var checked=[Int:LocalCaptureAncillary.ManhattanEvidence]()
            for (cut,item) in ancillary {
                guard let proof=item.manhattan,Set(proof.verticesBySite.keys).isSubset(of:allowed),
                      proof.verticesBySite.values.allSatisfy({$0>0 && $0%3==0})
                else {throw ShowcaseRendering.Issue.mappedManhattanSites}
                let vertices=proof.verticesBySite.values.reduce(0,+)
                guard vertices<=item.city.count,(0...vertices).contains(proof.seaAnchoredVertices),
                      proof.excludedFootprints>=0 else {throw ShowcaseRendering.Issue.mappedManhattanSites}
                checked[cut]=proof
            }
            guard checked.values.contains(where:{!$0.verticesBySite.isEmpty})
            else {throw ShowcaseRendering.Issue.mappedManhattanSites}
            return checked
        }
        func cityManhattanMaterials()throws->[Int:Int] {
            let source=try cityManhattan()
            _=try cityStreetVertices()
            var checked=[Int:Int]()
            for (cut,proof) in source {
                guard let item=ancillary[cut] else {throw ShowcaseRendering.Issue.mappedManhattanMaterial}
                let original=try customCityMaterials(item,.mappedManhattanMaterial)
                for (site,n) in proof.verticesBySite where original[site]?.vertices != n {
                    throw ShowcaseRendering.Issue.mappedManhattanMaterial
                }
                checked[cut]=proof.verticesBySite.values.reduce(0,+)
            }
            return checked
        }
        private func customCityMaterials(_ item:LocalCaptureAncillary.Prepared,
                                         _ failure:ShowcaseRendering.Issue)throws->[String:LocalCaptureAncillary.MaterialEvidence] {
            let ordered=item.customVertexRanges.sorted {$0.value.lowerBound<$1.value.lowerBound}
            var result=[String:LocalCaptureAncillary.MaterialEvidence](),last=0,count=0
            for (id,span) in ordered {
                guard span.lowerBound>=last,span.upperBound<=item.city.count,!span.isEmpty,span.count%3==0
                else {throw failure}
                last=span.upperBound;count+=span.count
                var low=16_777_215,high=0,accented=0,sea=0
                for v in item.city[span] {
                    let m=v.material
                    guard m.z==5,(2...16_777_215).contains(m.x),m.x.rounded()==m.x,m.w.isFinite else {throw failure}
                    let paint=Int(m.x)
                    low=min(low,paint);high=max(high,paint)
                    if m.w < -1.5 {accented+=1}
                    if m.w == -1 || m.w == -3 {sea+=1}
                }
                result[id] = .init(vertices:span.count,accentedVertices:accented,seaDatumVertices:sea,paintRange:[low,high])
            }
            guard count==item.city.lazy.filter({$0.material.z==5}).count else {throw failure}
            return result
        }
        func cityAuthoredMaterials()throws->[Int:[String:LocalCaptureAncillary.MaterialEvidence]] {
            _=try cityStreetVertices()
            var result=[Int:[String:LocalCaptureAncillary.MaterialEvidence]]()
            for (cut,item) in ancillary {
                let all=try customCityMaterials(item,.mappedAuthoredCityMaterials)
                var expected=(item.coveredMonuments ?? [:]).mapValues(\.vertices)
                for (key,shape) in item.coveredBridges ?? [:] {expected[key]=shape.vertices}
                if let brooklyn=item.brooklyn,brooklyn.vertices>0 {expected["brooklyn"]=brooklyn.vertices}
                var receipts=[String:LocalCaptureAncillary.MaterialEvidence]()
                for (id,n) in expected {
                    guard let proof=all[id],proof.vertices==n else {throw ShowcaseRendering.Issue.mappedAuthoredCityMaterials}
                    receipts[id]=proof
                }
                for id in all.keys where expected[id]==nil && item.manhattan?.verticesBySite[id] != all[id]?.vertices {
                    throw ShowcaseRendering.Issue.mappedAuthoredCityMaterials
                }
                result[cut]=receipts
            }
            guard result.values.contains(where:{!$0.isEmpty}) else {throw ShowcaseRendering.Issue.mappedAuthoredCityMaterials}
            return result
        }
        func cityBrooklyn()throws->[Int:LocalCaptureAncillary.BrooklynEvidence] {
            _=try cityGrounding()
            var result=[Int:LocalCaptureAncillary.BrooklynEvidence]()
            for (cut,item) in ancillary {
                guard let proof=item.brooklyn,proof.vertices%3==0,proof.vertices<=item.city.count,
                      proof.vertices==proof.seaLevelVertices+proof.beacons,
                      proof.restYRange.count==(proof.vertices>0 ? 2:0),proof.restYRange.allSatisfy(\.isFinite)
                else {throw ShowcaseRendering.Issue.mappedBrooklynBridge}
                result[cut]=proof
            }
            guard result.values.contains(where:{$0.vertices>0}) else {throw ShowcaseRendering.Issue.mappedBrooklynBridge}
            return result
        }
        func cityBridges()throws->[Int:[String:LocalCaptureAncillary.BrooklynEvidence]] {
            _=try cityGrounding()
            let allowed=Set(BridgeLandmark.allCases.map(\.rawValue))
            var result=[Int:[String:LocalCaptureAncillary.BrooklynEvidence]]()
            for (cut,item) in ancillary {
                guard let group=item.coveredBridges,Set(group.keys).isSubset(of:allowed),
                      group.values.allSatisfy({$0.vertices>0 && $0.vertices%3==0 &&
                          $0.vertices==$0.seaLevelVertices+$0.beacons && $0.restYRange.count==2 &&
                          $0.restYRange.allSatisfy(\.isFinite) && $0.excludedFootprints>=0}),
                      group.values.reduce(0,{$0+$1.vertices})<=item.city.count,
                      group["gate"].map({$0.excludedFootprints==0}) ?? true
                else {throw ShowcaseRendering.Issue.mappedCoveredBridges}
                result[cut]=group
            }
            guard result.values.contains(where:{!$0.isEmpty}) else {throw ShowcaseRendering.Issue.mappedCoveredBridges}
            return result
        }
        func cityMonuments()throws->[Int:[String:LocalCaptureAncillary.MonumentEvidence]] {
            _=try cityGrounding()
            let allowed=Set(CityLandmark.allCases.map(\.rawValue))
            var result=[Int:[String:LocalCaptureAncillary.MonumentEvidence]]()
            for (cut,item) in ancillary {
                guard let group=item.coveredMonuments,Set(group.keys).isSubset(of:allowed),
                      group.values.allSatisfy({$0.vertices>0 && $0.vertices%3==0 &&
                          $0.vertices==$0.groundAnchoredVertices+$0.seaAnchoredVertices &&
                          $0.groundAnchoredVertices>=0 && $0.seaAnchoredVertices>=0 &&
                          $0.restYRange.count==2 && $0.restYRange.allSatisfy(\.isFinite) &&
                          $0.groundRange.count==2 && $0.groundRange.allSatisfy({$0.isFinite && $0>=0}) &&
                          $0.excludedFootprints>=0}),
                      group.values.reduce(0,{$0+$1.vertices})<=min(item.city.count,LocalCaptureAncillary.authoredVertexBudget)
                else {throw ShowcaseRendering.Issue.mappedCoveredMonuments}
                result[cut]=group
            }
            guard result.values.contains(where:{!$0.isEmpty}) else {throw ShowcaseRendering.Issue.mappedCoveredMonuments}
            return result
        }
        func cityIrradianceVertices()throws->[Int:Int] {try admittedCityVertices(.mappedCityIrradiance)}
        func cityRoofVertices()throws->[Int:Int] {
            guard cutTerrain.values.allSatisfy({$0.rings.mid?.opacity==1 && $0.rings.detail?.opacity==1})
            else {throw ShowcaseRendering.Issue.mappedCityRoofPhoto}
            return try admittedCityVertices(.mappedCityRoofPhoto)
        }
        func cityStreetVertices()throws->[Int:Int] {
            let counts=try admittedCityVertices(.mappedCityStreet)
            guard counts==((try? cityRoofVertices()) ?? [:]),
                  counts==((try? cityIrradianceVertices()) ?? [:]),
                  counts==((try? cityCurvatureVertices()) ?? [:])
            else {throw ShowcaseRendering.Issue.mappedCityStreet}
            return counts
        }
        func harborWetTiles()throws->[Int:Int] {
            guard !cutTerrain.isEmpty,Set(ancillary.keys)==Set(cutTerrain.keys)
            else {throw ShowcaseRendering.Issue.mappedHarborWetGate}
            var checked=[Int:Int]()
            for (cut,item) in ancillary {
                guard let wet=item.harborWetTiles,!item.plan.surface.isEmpty,(0...item.plan.surface.count).contains(wet)
                else {throw ShowcaseRendering.Issue.mappedHarborWetGate}
                checked[cut]=wet
            }
            return checked
        }
        func harborIrradianceVertices()throws->[Int:Int] {
            let cities=try cityIrradianceVertices(),wet=try harborWetTiles()
            guard Set(cities.keys)==Set(wet.keys) else {throw ShowcaseRendering.Issue.mappedHarborIrradiance}
            let reflected=Dictionary(uniqueKeysWithValues:cities.map {($0.key,wet[$0.key,default:0]>0 ? $0.value:0)})
            guard reflected.values.contains(where:{$0>0}) else {throw ShowcaseRendering.Issue.mappedHarborIrradiance}
            return reflected
        }
        func harborPhotoVertices()throws->[Int:Int] {
            let mirrors=try harborIrradianceVertices(),city=try cityStreetVertices()
            guard Set(mirrors.keys)==Set(city.keys),
                  mirrors.allSatisfy({$0.value==0 || $0.value==city[$0.key]})
            else {throw ShowcaseRendering.Issue.mappedHarborPhotography}
            return mirrors
        }
        func harborSolarVertices()throws->[Int:Int] {
            try validateCityShadowCadence()
            let mirrors=try harborPhotoVertices(),focus=try cityShadowFocus()
            guard mirrors.allSatisfy({$0.value==0 || focus[$0.key] != nil})
            else {throw ShowcaseRendering.Issue.mappedHarborSolar}
            return mirrors
        }
        func harborAerialVertices()throws->[Int:Int] {
            let mirrors=try harborPhotoVertices(),cities=try cityAerialVertices()
            guard Set(mirrors.keys)==Set(cities.keys),
                  mirrors.allSatisfy({$0.value==0 || $0.value==cities[$0.key]})
            else {throw ShowcaseRendering.Issue.mappedHarborAerial}
            return mirrors
        }
        func harborCloudVertices()throws->[Int:Int] {
            try validateCloudShadow(.original)
            let mirrors=try harborSolarVertices()
            guard !mirrors.isEmpty else {throw ShowcaseRendering.Issue.mappedHarborCloud}
            return mirrors
        }
        private func admittedCityVertices(_ issue:ShowcaseRendering.Issue)throws->[Int:Int] {
            guard !cutTerrain.isEmpty,Set(ancillary.keys)==Set(cutTerrain.keys),
                  !ancillary.values.allSatisfy({$0.city.isEmpty})
            else {throw issue}
            return ancillary.mapValues(\.city.count)
        }
        func validateCameraStartup()throws {
            guard let phase=cloudPhase?.first,
                  ShowcaseCameraCloud.admitsStartup(cues:phase.cameraCues,conditions:phase.conditions)
            else {throw ShowcaseCameraCloud.Issue.missingEvidence}
        }
    }
    struct Warmup {let flight:FixedWing;let elapsed,dt:Double}
    struct RenderFrame {
        let flight:FixedWing
        let camera:CameraInput
        var director:ShowcaseDirector.Frame?=nil
        var cockpitSnap:CameraInput?=nil
        var subject:SurveyCamera.Subject?=nil
        var warmup:[Warmup]=[]
    }

    static func make(plan:ShowcasePlan,catalog:LocalAtlas,input:LocalSurfaceInput,archive:URL?=nil) async throws -> Report {
        try await prepare(plan:plan,catalog:catalog,input:input,archive:archive).report
    }

    static func prepare(plan:ShowcasePlan,catalog:LocalAtlas,input:LocalSurfaceInput,archive:URL?=nil) async throws -> Take {
        guard plan.total<=7200 else {throw ShowcasePlan.Issue.plan}
        let timeline=try (0..<plan.total).map(plan.frame)
        let first=timeline[0]
        var profile:FlightAirframe = .light, weather:Weather?,id:String?,mode:LocalAtlas.Mode?,sun:SIMD2<Double>?
        for cue in first.cues {
            guard cue.shot==nil,cue.timeScale==nil else {throw ShowcasePlan.Issue.unsupported}
            let args=cue.args ?? []
            switch cue.call {
            case "setAircraft":
                guard id==nil,let aircraft=args.first?.string,["sr22t","a350-1000"].contains(aircraft)
                else {throw ShowcasePlan.Issue.unsupported}
                profile=aircraft=="sr22t" ? .light : .heavy
            case "overfly":
                guard id==nil,args.count==2,let lens=args.last?.number else {throw ShowcasePlan.Issue.unsupported}
                id=args.first?.string
                mode=lens==7 ? .formation : .survey
            case "setWeather": weather=args.first?.string.flatMap(Weather.init(rawValue:))
            case "setTimeOfDay":
                guard args.count==2,let y=args[0].number,let x=args[1].number else {throw ShowcasePlan.Issue.unsupported}
                sun=SIMD2(y,x)
            case nil: break
            default: throw ShowcasePlan.Issue.unsupported
            }
        }
        guard let id,let mode,let place=catalog.destinations.first(where:{$0.id==id}),
              timeline.dropFirst().allSatisfy({$0.cues.isEmpty}) else {throw ShowcasePlan.Issue.unsupported}
        let frame=try place.frame(profile,mode:mode)
        let at=try input.origin(SIMD2(frame.lat,frame.lon))
        let span=first.spanMeters ?? 24000
        let captured:LocalCaptureTerrain.Result?
        let surface:SurfaceStream.Snapshot
        let grid:GroundMesh
        if let archive {
            guard let target=frame.view?.target,let local=GeoAnchor(latitude:frame.lat,longitude:frame.lon),
                  let location=local.coordinates(at:SIMD2(target.x,target.z)),
                  let point=input.anchor.world(latitude:location.x,longitude:location.y) else {throw ShowcasePlan.Issue.detail}
            let epoch=CaptureTerrainEpoch(),token=await epoch.begin()
            let ready=try await LocalCaptureTerrain.prepare(archive,anchor:input.anchor,span:span,subject:point,epoch:epoch,token:token)
            captured=ready;surface=ready.rings.far.surface;grid=surface.mesh
        } else {
            guard input.detail != nil,input.detail != input.base else {throw ShowcasePlan.Issue.detail}
            let initial=try await input.initial(SIMD2(frame.lat,frame.lon),checkDetail:true)
            guard initial.status == .detail else {throw ShowcasePlan.Issue.detail}
            captured=nil;surface=initial.surface;grid=surface.mesh
            let extent=SIMD2<Double>(repeating:span/2)
            guard grid.height(at:at-extent) != nil,grid.height(at:at+extent) != nil else {throw ShowcasePlan.Issue.detail}
        }
        func height(_ p:SIMD2<Double>)->Double? {
            captured?.rings.height(at:p) ?? grid.height(at:p)
        }
        let start=try PreparedFlyby.make(frame,anchor:input.anchor,mesh:grid)
        guard let subject=start.subject,let ground=height(subject.point) else {throw ShowcasePlan.Issue.detail}
        let conditions=weather ?? start.weather
        let daylight=sun ?? start.sun
        var camera=CameraInput()
        camera.select(start.camera)
        if let orbit=start.orbit {camera.restoreFlyby(orbit,mode:start.camera)}
        var flight=FixedWing(tuning:profile.tuning,position:start.position,yaw:start.yaw,altitude:frame.altM)
        var pointer:SIMD2<Double>?
        var poses:[Pose]=[],render:[RenderFrame]=[]
        for item in timeline {
            try Task.checkCancellation()
            for event in item.pointer {
                let p=SIMD2(event.x,event.y)
                switch event.kind {
                case "down": pointer=p
                case "move":
                    if let prior=pointer {camera.drag(horizontal:p.x-prior.x,vertical:p.y-prior.y,subjectFOV:subject.fov)}
                    pointer=p
                case "up": pointer=nil
                case "wheel": camera.scroll(p.y,subjectFOV:subject.fov)
                default: throw ShowcasePlan.Issue.plan
                }
            }
            flight.step(FlightStep(dt:item.dt,elapsed:item.time+item.dt,weather:conditions),
                        ground:{x,z in height(SIMD2(x,z)) ?? .nan},
                        surroundingPeak:{x,z,yaw in TerrainLookahead.peak(at:SIMD2(x,z),yaw:yaw,
                            elevation:{height($0) ?? .nan},regionalMax:{grid.maximum(near:$0,radius:$1)})})
            let p=flight.position
            guard p.x.isFinite,p.y.isFinite,p.z.isFinite,grid.height(at:SIMD2(p.x,p.z)) != nil else {throw ShowcasePlan.Issue.detail}
            render.append(RenderFrame(flight:flight,camera:camera))
            poses.append(Pose(index:item.index,time:item.time+item.dt,position:[p.x,p.y,p.z],camera:camera.saved,
                              heading:flight.instruments.headingDegrees))
        }
        let level=captured?.rings.detail?.surface.level ?? surface.level
        let report=Report(destination:id,aircraft:frame.aircraft,weather:conditions.rawValue,shot:frame.shotId,
                      elevationZoom:level.dem,imageryZoom:level.color,spanMeters:span,sun:[daylight.x,daylight.y],
                      subject:[subject.point.x,subject.elevation ?? ground,subject.point.y,subject.fov],poses:poses,verifiedTiles:captured.map {[$0.plan.dem.count,$0.plan.imagery.count]})
        try await captured?.ensure()
        return Take(report:report,start:start,surface:surface,aircraft:profile,clock:plan.fps,frames:render,capturedTerrain:captured)
    }
}

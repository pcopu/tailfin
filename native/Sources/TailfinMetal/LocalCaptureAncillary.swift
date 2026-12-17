import Foundation
import TailfinCore

/// All assets are already an indexed local archive. Unlike live scenery this
/// path never calls a downloader, substitutes a stub, or retries a missing key.
enum LocalCaptureAncillary {
    struct Index:Decodable {let transportation:[String:Int]?;let surfaceFormat:String?}
    struct GroundEvidence:Encodable {
        let vertices,changedVertices:Int
        let groundRange:[Float]
    }
    struct PriorityEvidence:Encodable {
        let vertices,indexedVertices,tiles,truncatedTiles:Int
        let firstHeight,lastHeight:Double?
    }
    struct RoofEvidence:Encodable {
        let candidates,roofs,vertices:Int
        let restYRange:[Float]
    }
    private struct RoofCandidate {
        let ring:[VectorRoofPlant.Point],center:VectorRoofPlant.Point
        let height,seed,ground,legacyGround:Double
        let shrink:Float
    }
    struct ManhattanEvidence:Encodable {
        let verticesBySite:[String:Int]
        let excludedFootprints,seaAnchoredVertices:Int
    }
    struct BrooklynEvidence:Encodable {
        let vertices,seaLevelVertices,beacons,excludedFootprints:Int
        let restYRange:[Float]
    }
    struct MonumentEvidence:Encodable {
        let vertices,groundAnchoredVertices,seaAnchoredVertices,excludedFootprints:Int
        let groundRange,restYRange:[Float]
    }
    struct MaterialEvidence:Encodable {
        let vertices,accentedVertices,seaDatumVertices:Int
        let paintRange:[Int]
    }
    struct Prepared {
        let plan:CaptureAncillaryPlan,root:URL,city:[VectorBuildingMesh.Vertex]
        let cityFocus:SIMD2<Double>,transportation:[String:Int]
        let shrunkVertices:Int?,packedGround:GroundEvidence?,harborWetTiles:Int?,cityPriority:PriorityEvidence?,roofPlant:RoofEvidence?,manhattan:ManhattanEvidence?,brooklyn:BrooklynEvidence?,coveredBridges:[String:BrooklynEvidence]?,coveredMonuments:[String:MonumentEvidence]?
        let stamps:[LocalCaptureTerrain.Stamp]
        let surfacePBF:Bool
        let customVertexRanges:[String:Range<Int>]
        var counts:[Int] {[plan.surface.count,plan.cities.count,plan.night.count]}
        var restYRange:[Float]? {
            guard shrunkVertices != nil else {return nil}
            guard let first=city.first?.position.w else {return []}
            var low=first,high=first
            for v in city {low=min(low,v.position.w);high=max(high,v.position.w)}
            return [low,high]
        }
        func validate(_ candidate:CaptureAncillaryPlan,allowsDormantNight:Bool=false)throws {
            guard candidate.surface==plan.surface,candidate.cities.map(\.key)==plan.cities.map(\.key),
                  candidate.night==plan.night || (allowsDormantNight && candidate.night.isEmpty && !plan.night.isEmpty)
            else {throw ShowcasePlan.Issue.detail}
        }
        func ensure()throws {
            try Task.checkCancellation()
            for item in stamps where try LocalCaptureTerrain.Stamp(item.url) != item {throw RollingAtlasSource.Issue.stale}
        }
        func surfaceBytes(_ key:String)throws->Data {
            if surfacePBF {
                let source=try HangarFinishes.read(file("surface",key,"pbf"),cap:VectorSurfaceTile.limit-1)
                let result=try SurfaceMaskRaster.bake(source,key:key,meters:1/plan.tileScale)
                guard result.transportation==transportation[key] else {throw RollingAtlasSource.Issue.stale}
                return result.rgba
            }
            return try HangarFinishes.read(file("surface",key,"rgba"),cap:SurfaceMaskRaster.bytes)
        }
        func file(_ layer:String,_ key:String,_ ext:String)->URL {
            root.appendingPathComponent(layer).appendingPathComponent(key+"."+ext)
        }
    }
    static let authoredVertexBudget=160_000
    static func prepare(_ coverage:LocalCaptureTerrain.Result,altitude:Double,sunY:Double,reservesNight:Bool=false,sourceCityShrink:Bool=false,sourceCityGround:Bool=false,sourceHarborWetGate:Bool=false,sourceCityPriority:Bool=false,sourceCityRoofPlant:Bool=false,sourceCityManhattan:Bool=false,sourceCityManhattanMaterial:Bool=false,sourceCityBrooklyn:Bool=false,sourceCityBridges:Bool=false,sourceCityMonuments:Bool=false,sourceCityAuthoredMaterial:Bool=false)throws->Prepared {
        guard let focus=coverage.cityFocus else {throw ShowcasePlan.Issue.detail}
        let root=coverage.source.root.deletingLastPathComponent().appendingPathComponent("ancillary",isDirectory:true)
        var packed:[TerrainPackedDEM.CityGroundTier]?
        let samplePacked:((SIMD2<Float>)throws->Float?)? = sourceCityGround ? { site in
            if packed==nil {
                packed=try coverage.plan.windows.indices.map { tier in
                    let window=coverage.plan.windows[tier]
                    let key=try RollingAtlasSource.Key(captureTier:tier,window:window,level:coverage.plan.levels[tier])
                    let file=coverage.source.root.appendingPathComponent(key.demFilename)
                    guard let pinned=coverage.stamps.first(where:{$0.url==file}),try LocalCaptureTerrain.Stamp(file)==pinned
                    else {throw RollingAtlasSource.Issue.stale}
                    let grid=try TerrainPackedDEM.CityGroundTier(file:file,tier:tier,window:window)
                    guard try LocalCaptureTerrain.Stamp(file)==pinned else {throw RollingAtlasSource.Issue.stale}
                    return grid
                }
            }
            guard let packed else {throw ShowcaseRendering.Issue.mappedCityGround}
            return TerrainPackedDEM.cityGround(at:site,tiers:packed)
        }:nil
        return try prepare(root,anchor:coverage.anchor,focus:coverage.plan.windows[2].center,cityFocus:focus,
                           altitude:altitude,sunY:sunY,reservesNight:reservesNight,sourceCityShrink:sourceCityShrink,
                           samplePacked:samplePacked,sourceHarborWetGate:sourceHarborWetGate,sourceCityPriority:sourceCityPriority,sourceCityRoofPlant:sourceCityRoofPlant,sourceCityManhattan:sourceCityManhattan,sourceCityManhattanMaterial:sourceCityManhattanMaterial,sourceCityBrooklyn:sourceCityBrooklyn,sourceCityBridges:sourceCityBridges,sourceCityMonuments:sourceCityMonuments,sourceCityAuthoredMaterial:sourceCityAuthoredMaterial,height:{coverage.rings.height(at:$0)})
    }
    static func prepare(_ root:URL,anchor:GeoAnchor,focus:SIMD2<Double>,cityFocus:SIMD2<Double>,altitude:Double,sunY:Double,
                        reservesNight:Bool=false,sourceCityShrink:Bool=false,samplePacked:((SIMD2<Float>)throws->Float?)?=nil,sourceHarborWetGate:Bool=false,sourceCityPriority:Bool=false,sourceCityRoofPlant:Bool=false,sourceCityManhattan:Bool=false,sourceCityManhattanMaterial:Bool=false,sourceCityBrooklyn:Bool=false,sourceCityBridges:Bool=false,sourceCityMonuments:Bool=false,sourceCityAuthoredMaterial:Bool=false,
                        height:(SIMD2<Double>)->Double?)throws->Prepared {
        guard !sourceCityRoofPlant || (sourceCityPriority && sourceCityShrink && samplePacked != nil)
        else {throw ShowcaseRendering.Issue.mappedCityRoofPlant}
        guard !(sourceCityManhattan || sourceCityBrooklyn || sourceCityBridges || sourceCityMonuments) || (sourceCityPriority && sourceCityShrink && samplePacked != nil)
        else {throw ShowcaseRendering.Issue.mappedManhattanSites}
        guard !sourceCityManhattanMaterial || sourceCityManhattan else {throw ShowcaseRendering.Issue.mappedManhattanMaterial}
        let sites=CoveredManhattanSites.active(anchor:anchor,focus:cityFocus,towers:sourceCityManhattan,brooklyn:sourceCityBrooklyn,allBridges:sourceCityBridges,allMonuments:sourceCityMonuments)
        var siteCounts=[String:Int](),excluded=[String:Int](),seaAnchoredVertices=0
        var bridges=[String:BrooklynEvidence](),monuments=[String:MonumentEvidence](),customVertexRanges=[String:Range<Int>]()
        let index=root.appendingPathComponent("surface-index.json")
        let stamp=try LocalCaptureTerrain.Stamp(index)
        let info=try JSONDecoder().decode(Index.self,from:HangarFinishes.read(index,cap:16384))
        let format=info.surfaceFormat ?? "rgba"
        guard format=="rgba" || format=="pbf" else {throw ShowcasePlan.Issue.detail}
        let indexed=try CaptureAncillaryPlan(anchor:anchor,focus:focus,cityFocus:cityFocus,altitude:altitude,sunY:sunY,reservesNight:reservesNight,
                                             transportation:[:])
        var transportation=info.transportation ?? [:]
        if format=="rgba" {
            guard Set(transportation.keys)==Set(indexed.surface.map(\.key)),
                  transportation.values.allSatisfy({(0...100_000).contains($0)}) else {throw ShowcasePlan.Issue.detail}
        } else if info.transportation != nil {throw ShowcasePlan.Issue.detail}
        var stamps=[stamp],city=[VectorBuildingMesh.Vertex](),shrunkVertices=0,anchoredVertices=0,movedVertices=0,wetTiles=0
        var lowest=Float.infinity,highest = -Float.infinity
        var indexedTotal=0,rankedTiles=0,truncatedTiles=0
        var firstRankedHeight:Double?,lastRankedHeight:Double?
        var roofCandidates=0,roofModels=0,roofVertices=0
        var roofLow=Float.infinity,roofHigh = -Float.infinity
        func open(_ layer:String,_ key:String,_ ext:String,_ cap:Int)throws -> Data {
            try Task.checkCancellation()
            let f=root.appendingPathComponent(layer).appendingPathComponent(key+"."+ext)
            let snapshot=try LocalCaptureTerrain.Stamp(f),bytes=try HangarFinishes.read(f,cap:cap)
            guard try LocalCaptureTerrain.Stamp(f)==snapshot else {throw RollingAtlasSource.Issue.stale}
            stamps.append(snapshot)
            return bytes
        }
        for slot in indexed.surface {
            let size=SurfaceMaskRaster.bytes
            let raw:Data
            if format=="pbf" {
                let input=try open("surface",slot.key,"pbf",VectorSurfaceTile.limit-1)
                let baked=try SurfaceMaskRaster.bake(input,key:slot.key,meters:1/indexed.tileScale)
                raw=baked.rgba;transportation[slot.key]=baked.transportation
            } else {raw=try open("surface",slot.key,"rgba",size)}
            guard raw.count==size else {throw ShowcasePlan.Issue.detail}
            let valid=raw.withUnsafeBytes { (b:UnsafeRawBufferPointer) in stride(from:3,to:size,by:4).allSatisfy{b[$0]>=16}}
            guard valid else {throw ShowcasePlan.Issue.detail}
            if sourceHarborWetGate {
                guard let wet=SurfaceMaskRaster.originalHarborWetTile(raw) else {throw ShowcaseRendering.Issue.mappedHarborWetGate}
                if wet {wetTiles+=1}
            }
        }
        let plan=try CaptureAncillaryPlan(anchor:anchor,focus:focus,cityFocus:cityFocus,altitude:altitude,sunY:sunY,reservesNight:reservesNight,
                                          transportation:transportation)
        for tile in plan.cities {
            let data=try open("city",tile.key,"pbf",VectorSurfaceTile.limit-1)
            let shapes=try VectorSurfaceTile.decode(data)
            var logical=CityFootprintPriority.TileBudget()
            var queue=VectorRoofPlant.CoveredQueue(),plant=[RoofCandidate]()
            var truncated=false
            let ordered=sourceCityPriority ? CityFootprintPriority.order(shapes,meters:tile.meters):shapes
            let circles=CoveredManhattanSites.footprintExclusions(tile:tile,sites:sites)
            features: for shape in ordered {
                guard let tall=shape.buildingHeight,let bottom=shape.buildingBase,CityTileSeams.owner(shape.points) else {continue}
                if let id=CoveredManhattanSites.excludedSite(shape,metres:tile.meters,circles:circles) {
                    excluded[id,default:0]+=1;continue
                }
                let rings=shape.points.map {$0.map {tile.origin+$0*tile.meters}}
                guard let polygons=VectorBuildingMesh.polygons(rings) else {continue}
                for polygon in polygons {
                    let points=polygon.flatMap{$0}
                    if sourceCityPriority && !logical.fits(ringVertices:points.count) {
                        truncated=true;break features
                    }
                    let centroid=points.reduce(.zero,+)/Double(points.count)
                    guard let legacyGround=height(centroid) else {throw ShowcasePlan.Issue.detail}
                    // Match the original Float32 site, then add the tile transform.
                    let center=SIMD2<Float>(centroid-tile.origin)+SIMD2<Float>(tile.origin)
                    let ground:Double
                    if let samplePacked {
                        guard let value=try samplePacked(center),value.isFinite else {throw ShowcaseRendering.Issue.mappedCityGround}
                        ground=Double(value)
                    } else {ground=legacyGround}
                    let seed=VectorRoofPlant.seed(featureID:shape.featureID,height:tall)
                    let style=VectorFacade.style(shape.facadeColor,seed:seed)
                    var shrink:Float=1
                    if sourceCityShrink {
                        guard let value=VectorBuildingMesh.originalHeightScale(height:Float(tall),center:center,
                            focus:SIMD2<Float>(cityFocus),radius:Float(tile.meters*1.91),style:Float(style))
                        else {throw ShowcaseRendering.Issue.mappedCityShrink}
                        shrink=value
                    }
                    guard let vertices=VectorBuildingMesh.extrude(rings:polygon,bottom:bottom,height:tall,
                        ground:sourceCityShrink ? 0:ground,maxVertices:120_000-city.count) else {throw ShowcasePlan.Issue.detail}
                    if sourceCityPriority {
                        guard logical.include(ringVertices:points.count) else {throw ShowcaseRendering.Issue.mappedCityPriority}
                        if firstRankedHeight==nil {firstRankedHeight=tall}
                        lastRankedHeight=tall
                    }
                    if sourceCityRoofPlant,queue.reserve(base:bottom,height:tall,points:points.count,
                        holes:polygon.count-1,variation:seed) {
                        guard let ring=VectorRoofPlant.originalTileRing(polygon[0],shape:shape,origin:tile.origin,metres:tile.meters)
                        else {throw ShowcaseRendering.Issue.mappedCityRoofPlant}
                        let origin=ring.reduce(SIMD2<Double>.zero,+)/Double(ring.count)
                        plant.append(RoofCandidate(ring:ring,center:origin,height:tall,seed:seed,ground:ground,
                            legacyGround:legacyGround,shrink:shrink))
                    }
                    if shrink<1 {shrunkVertices+=vertices.count}
                    if samplePacked != nil {
                        anchoredVertices+=vertices.count
                        if Float(ground) != Float(legacyGround) {movedVertices+=vertices.count}
                        lowest=min(lowest,Float(ground));highest=max(highest,Float(ground))
                    }
                    city+=vertices.map { item in
                        var v=item
                        if sourceCityShrink {
                            // The source geometry node changes world height,
                            // but facade positionGeometry.y stays author-local.
                            v.position.y=Float(ground)+item.position.y*shrink
                            v.position.w=item.position.y
                        }
                        v.material=SIMD4(Float(style),Float(ground),2,Float(tall))
                        v.site=SIMD4(Float(tile.origin.x),Float(tile.origin.y),0,0);return v
                    }
                }
            }
            if sourceCityRoofPlant {
                roofCandidates+=queue.reserved
                try Task.checkCancellation()
                // The source adds plant after all of this tile's admitted shells.
                for candidate in plant {
                    let detail=VectorRoofPlant.build(ring:candidate.ring,center:candidate.center,roof:candidate.height,
                        variation:candidate.seed,maxVertices:120)
                    guard !detail.isEmpty else {continue}
                    guard detail.count<=120_000-city.count else {throw ShowcaseRendering.Issue.mappedCityRoofPlant}
                    roofModels+=1;roofVertices+=detail.count
                    if candidate.shrink<1 {shrunkVertices+=detail.count}
                    anchoredVertices+=detail.count
                    if Float(candidate.ground) != Float(candidate.legacyGround) {movedVertices+=detail.count}
                    for item in detail {roofLow=min(roofLow,item.position.y);roofHigh=max(roofHigh,item.position.y)}
                    city+=detail.map { item in
                        var v=item
                        v.position=SIMD4(item.position.x+Float(tile.origin.x),
                            Float(candidate.ground)+item.position.y*candidate.shrink,
                            item.position.z+Float(tile.origin.y),item.position.y)
                        v.material=SIMD4(item.material.x,Float(candidate.ground),4,Float(candidate.height))
                        v.site=SIMD4(Float(tile.origin.x),Float(tile.origin.y),Float(candidate.center.x),Float(candidate.center.y))
                        return v
                    }
                }
            }
            if sourceCityPriority {
                indexedTotal+=logical.indexedVertices
                if logical.indexedVertices>0 {rankedTiles+=1}
                if truncated {truncatedTiles+=1}
            }
        }
        // The browser draws these authored objects separately from its indexed
        // tile quota. Keep the existing ordinary city bound, and a separate,
        // finite append budget for this explicit all-monuments option.
        let beforeAuthored=city.count
        for site in sites {
            try Task.checkCancellation()
            let raw=site.model.localMesh(),bridge=site.model.isBridge
            let custom = (sourceCityManhattanMaterial && site.model.isManhattan) ||
                (sourceCityAuthoredMaterial && (bridge ? (sourceCityBridges || sourceCityBrooklyn) : sourceCityMonuments))
            let first=city.count
            let failure:ShowcaseRendering.Issue = bridge ? .mappedCoveredBridges :
                (sourceCityMonuments ? .mappedCoveredMonuments : .mappedManhattanSites)
            let remaining=sourceCityMonuments ? authoredVertexBudget-(city.count-beforeAuthored) : 120_000-city.count
            guard !raw.isEmpty,raw.count%3==0,raw.count<=remaining,let samplePacked
            else {throw failure}
            var datums=[SIMD2<Float>:SIMD2<Float>]()
            let origin=SIMD2<Float>(site.position)
            var bridgeVertices=0,bridgeBeacons=0,bridgeLow=Float.infinity,bridgeHigh = -Float.infinity
            var siteSea=0,siteRestLow=Float.infinity,siteRestHigh = -Float.infinity
            var siteGroundLow=Float.infinity,siteGroundHigh = -Float.infinity
            if bridge || sourceCityMonuments {
                // The solid span or authored footprint accepts no outside-grid continuation. Its authored y
                // stays at sea/beacon datum regardless of the admitted DEM samples.
                var checked=Set<SIMD2<Float>>()
                for item in raw {
                    let point=SIMD2(item.position.x+origin.x,item.position.z+origin.y)
                    if !checked.insert(point).inserted {continue}
                    guard let h=try samplePacked(point),h.isFinite
                    else {throw failure}
                }
            }
            for item in raw {
                let local=SIMD2(item.site.x,item.site.y)
                if datums[local] != nil {continue}
                let point=local+origin
                guard let current=try samplePacked(point),current.isFinite,
                      let legacy=height(SIMD2<Double>(point)),legacy.isFinite
                else {throw failure}
                datums[local]=SIMD2(max(0,current),max(0,Float(legacy)))
            }
            for item in raw {
                guard let datum=datums[SIMD2(item.site.x,item.site.y)] else {throw failure}
                let sea=item.material.y == -1 || item.material.y == -3
                let ground=sea ? Float(0):datum.x
                anchoredVertices+=1
                if !sea,datum.x != datum.y {movedVertices+=1}
                if bridge {
                    guard sea else {throw failure}
                    bridgeVertices+=1
                    if item.material.y == -3 {bridgeBeacons+=1}
                    bridgeLow=min(bridgeLow,item.position.y);bridgeHigh=max(bridgeHigh,item.position.y)
                } else {
                    if sea {siteSea+=1;if site.model.isManhattan {seaAnchoredVertices+=1}}
                    siteRestLow=min(siteRestLow,item.position.y);siteRestHigh=max(siteRestHigh,item.position.y)
                    siteGroundLow=min(siteGroundLow,ground);siteGroundHigh=max(siteGroundHigh,ground)
                }
                lowest=min(lowest,ground);highest=max(highest,ground)
                var v=item
                // Authored styles bypass the ordinary footprint falloff in the source.
                v.position=SIMD4(item.position.x+origin.x,item.position.y+ground,item.position.z+origin.y,item.position.y)
                v.site=SIMD4(origin.x,origin.y,item.site.x,item.site.y)
                if custom {
                    guard (2...16_777_215).contains(item.material.x),item.material.x.rounded()==item.material.x,item.material.y.isFinite
                    else {throw sourceCityAuthoredMaterial ? ShowcaseRendering.Issue.mappedAuthoredCityMaterials : ShowcaseRendering.Issue.mappedManhattanMaterial}
                    // Dedicated covered material tag. Preserve the raw authored datum
                    // (including floodlit/beacon markers), not the ground sample.
                    v.material.z=5;v.material.w=item.material.y
                }
                city.append(v)
            }
            if custom {customVertexRanges[site.id]=first..<city.count}
            if bridge {
                bridges[site.id]=BrooklynEvidence(vertices:bridgeVertices,seaLevelVertices:bridgeVertices-bridgeBeacons,
                    beacons:bridgeBeacons,excludedFootprints:excluded[site.id,default:0],
                    restYRange:bridgeVertices==0 ? []:[bridgeLow,bridgeHigh])
            } else {
                if site.model.isManhattan {siteCounts[site.id]=raw.count}
                if sourceCityMonuments {
                    monuments[site.id]=MonumentEvidence(vertices:raw.count,groundAnchoredVertices:raw.count-siteSea,
                        seaAnchoredVertices:siteSea,excludedFootprints:excluded[site.id,default:0],
                        groundRange:[siteGroundLow,siteGroundHigh],restYRange:[siteRestLow,siteRestHigh])
                }
            }
        }
        for tile in plan.night {
            guard try open("night",tile.key,"alpha",65536).count==65536 else {throw ShowcasePlan.Issue.detail}
        }
        let groundProof=samplePacked == nil ? nil:GroundEvidence(vertices:anchoredVertices,changedVertices:movedVertices,
            groundRange:anchoredVertices==0 ? []:[lowest,highest])
        let priority=sourceCityPriority ? PriorityEvidence(vertices:city.count,indexedVertices:indexedTotal,tiles:rankedTiles,
            truncatedTiles:truncatedTiles,firstHeight:firstRankedHeight,lastHeight:lastRankedHeight):nil
        let roof=sourceCityRoofPlant ? RoofEvidence(candidates:roofCandidates,roofs:roofModels,vertices:roofVertices,
            restYRange:roofVertices==0 ? []:[roofLow,roofHigh]):nil
        let manhattan=sourceCityManhattan ? ManhattanEvidence(verticesBySite:siteCounts,
            excludedFootprints:excluded["empire",default:0]+excluded["oneWorld",default:0],
            seaAnchoredVertices:seaAnchoredVertices):nil
        let inactiveBridge=BrooklynEvidence(vertices:0,seaLevelVertices:0,beacons:0,excludedFootprints:0,restYRange:[])
        let brooklyn=sourceCityBrooklyn ? (bridges["brooklyn"] ?? inactiveBridge):nil
        let ready=Prepared(plan:plan,root:root,city:city,cityFocus:cityFocus,transportation:transportation,shrunkVertices:sourceCityShrink ? shrunkVertices:nil,packedGround:groundProof,harborWetTiles:sourceHarborWetGate ? wetTiles:nil,cityPriority:priority,roofPlant:roof,manhattan:manhattan,brooklyn:brooklyn,coveredBridges:sourceCityBridges ? bridges:nil,coveredMonuments:sourceCityMonuments ? monuments:nil,stamps:stamps,surfacePBF:format=="pbf",customVertexRanges:customVertexRanges)
        try ready.ensure()
        return ready
    }
}

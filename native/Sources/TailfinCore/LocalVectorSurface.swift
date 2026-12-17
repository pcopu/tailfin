import Foundation

/// Local-only, transactional imagery tint from a complete shelf of raw OpenMapTiles PBF files.
public struct LocalVectorSurface: Sendable {
    public static let size=512
    public let root:URL
    public let zoom:Int
    private let sourceCityMeters:Double?
    private let originalCityBudget,originalCityExclusions,originalCityDeveloped:Bool
    public init(root:URL,zoom:Int,originalCityLatitude:Double?=nil,originalCityBudget:Bool=false,originalCityExclusions:Bool=false,originalCityDeveloped:Bool=false)throws {
        guard (0...18).contains(zoom),root.isFileURL,
              root.resolvingSymlinksInPath().path==root.path,
              (try? root.resourceValues(forKeys:[.isDirectoryKey]).isDirectory)==true
        else {throw VectorSurfaceTile.Issue.invalid}
        if let latitude=originalCityLatitude {
            guard zoom==CityFootprintPriority.zoom,let metres=CityFootprintPriority.tileMeters(latitude:latitude)
            else {throw VectorSurfaceTile.Issue.invalid}
            sourceCityMeters=metres
        } else {sourceCityMeters=nil}
        guard !(originalCityBudget || originalCityExclusions || originalCityDeveloped) || sourceCityMeters != nil else {throw VectorSurfaceTile.Issue.invalid}
        self.root=root;self.zoom=zoom;self.originalCityBudget=originalCityBudget;self.originalCityExclusions=originalCityExclusions;self.originalCityDeveloped=originalCityDeveloped
    }

    // Read the same immutable georeferenced shelf for fine shapes and the
    // explicitly supplied lower-resolution original developed classification.
    private func tileData(zoom:Int,x:Int,y:Int)->Data? {
        let folder=root.appendingPathComponent(String(zoom),isDirectory:true)
        let path=folder.appendingPathComponent("\(x)-\(y).pbf")
        guard folder.resolvingSymlinksInPath().path==folder.path,
              path.resolvingSymlinksInPath().path==path.path,
              FileManager.default.fileExists(atPath:path.path),
              let info=try? path.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              info.isRegularFile==true,info.isSymbolicLink != true,
              let count=info.fileSize,(1..<VectorSurfaceTile.limit).contains(count) else {return nil}
        do {
            let handle=try FileHandle(forReadingFrom:path);defer {try? handle.close()}
            let data=try handle.read(upToCount:count+1) ?? Data()
            return data.count==count ? data:nil
        } catch {return nil}
    }
    private struct Development {
        let zoom:Int,keys:Set<String>,origin,center:SIMD2<Double>,scale:Double
        func admits(_ world:SIMD2<Double>)->Bool {
            let cell=origin+world*scale
            let a=floor(cell.x),b=floor(cell.y)
            guard abs(a-center.x)<=1,abs(b-center.y)<=1 else {return false}
            let side=1<<zoom,x=(Int(a)%side+side)%side
            return keys.contains("\(zoom)/\(x)/\(Int(b))")
        }
    }
    private func admittedDevelopment(anchor:GeoAnchor,focus:SIMD2<Double>)throws->Development? {
        let plan=try CaptureAncillaryPlan(anchor:anchor,focus:focus,cityFocus:focus,
            altitude:0,sunY:1,land:false,transportation:[:])
        guard let first=plan.surface.first?.key,let zoom=Int(first.split(separator:"/")[0]) else {return nil}
        var ready=Set<String>()
        for tile in plan.surface {
            try Task.checkCancellation()
            let key=tile.key.split(separator:"/").compactMap{Int($0)}
            guard key.count==3,key[0]==zoom,let data=tileData(zoom:zoom,x:key[1],y:key[2]),
                  let decoded=try? VectorSurfaceTile.decodeSurface(data),decoded.transportation>68 else {continue}
            ready.insert(tile.key)
        }
        return Development(zoom:zoom,keys:ready,origin:plan.surfaceOrigin,center:plan.surfaceCenter,scale:plan.tileScale)
    }
    public func paint(anchor:GeoAnchor,mesh:GroundMesh,rgba:[UInt8],geometryOnly:Bool=false)throws->([UInt8],[VectorBuildingMesh.Vertex]) {
        func unresolved()throws->([UInt8],[VectorBuildingMesh.Vertex]) {
            // The combined input cannot admit half a scene. An explicitly
            // covered tile with no shapes is still a valid empty result.
            if geometryOnly {throw VectorSurfaceTile.Issue.invalid}
            return (rgba,[])
        }
        let end=mesh.origin+SIMD2(repeating:Double(mesh.count-1)*mesh.spacing)
        guard rgba.count==mesh.count*mesh.count*4 else {throw VectorSurfaceTile.Issue.invalid}
        guard let needed=try? TerrainStream.addresses(anchor:anchor,zoom:zoom,min:mesh.origin,max:end,limit:32),
              !needed.isEmpty else {return try unresolved()}
        let admittedBridges=BridgeLandmark.allCases.compactMap { bridge -> (BridgeLandmark,SIMD2<Double>)? in
            let placement=bridge.placement
            guard let site=anchor.world(latitude:placement.coordinates.x,longitude:placement.coordinates.y),
                  mesh.height(at:site-SIMD2(repeating:placement.padding)) != nil,
                  mesh.height(at:site+SIMD2(repeating:placement.padding)) != nil else {return nil}
            return (bridge,site)
        }
        let bridge=admittedBridges.flatMap {$0.0.mesh(origin:$0.1)}
        let sites=CityLandmark.allCases.compactMap { landmark -> (SIMD2<Double>,Double,[VectorBuildingMesh.Vertex],String)? in
            guard let (point,vertices)=landmark.stage(anchor:anchor,mesh:mesh) else {return nil}
            return (point,landmark.exclusionRadius,vertices,landmark.rawValue)
        }
        let landmarkVertices=sites.flatMap {$0.2}
        let stockSites:[CoveredManhattanSites.Site]
        if originalCityExclusions {
            var installed=Dictionary(uniqueKeysWithValues:sites.map {($0.3,$0.0)})
            for (bridge,center) in admittedBridges {installed[bridge.rawValue]=center}
            stockSites=CoveredManhattanSites.Model.allCases.compactMap { model in
                installed[model.rawValue].map {CoveredManhattanSites.Site(model:model,position:$0)}
            }
        } else {stockSites=[]}
        // The source keeps authored landmarks independent from the streamed city budget.
        guard bridge.count+landmarkVertices.count<=180_000 else {return try unresolved()}
        let development=originalCityDeveloped ? try admittedDevelopment(anchor:anchor,focus:(mesh.origin+end)/2):nil
        let buildingBudget=60_000
        var buildings=[VectorBuildingMesh.Vertex](),roofChecks=0
        var masks=[TerrainStream.Address:([UInt8],[UInt8])]()
        for address in needed {
            try Task.checkCancellation()
            guard let data=tileData(zoom:zoom,x:address.x,y:address.y) else {return try unresolved()}
            let latitude=atan(sinh(Double.pi*(1-2*(Double(address.y)+0.5)/Double(1<<zoom))))
            let meters=40_075_016.68557849*cos(latitude)/Double(1<<zoom)
            guard let shapes=try? VectorSurfaceTile.decode(data) else {return try unresolved()}
            if !geometryOnly {
                guard let mask=try? VectorSurfaceTile.mask(shapes:shapes,meters:meters,size:Self.size)
                else {return try unresolved()}
                let red=stride(from:0,to:mask.count,by:3).map {mask[$0]}
                guard let shore=try? VectorShoreDistance.encode(red:red,size:Self.size,meters:meters) else {return try unresolved()}
                masks[address]=(mask,shore)
            }
            let n=1<<zoom
            guard let center=anchor.tileFraction(world:(mesh.origin+end)/2,zoom:zoom),
                  let bounds=anchor.worldBounds(tileX:address.x+Int(((center.x-Double(address.x))/Double(n)).rounded())*n,
                                                tileY:address.y,zoom:zoom) else {return try unresolved()}
            // Missing, malformed or unresolved lower tiles never borrow
            // an adjacent developed bit. The fine surface mask above stays.
            if originalCityDeveloped && development?.admits((bounds.min+bounds.max)/2) != true {continue}
            var roofPlants=[VectorBuildingMesh.Vertex](),roofCount=0
            var logicalBudget=CityFootprintPriority.TileBudget()
            let buildingsInView=sourceCityMeters.map {CityFootprintPriority.order(shapes,meters:$0)} ?? shapes
            let exclusionMeters=sourceCityMeters ?? 0
            let excludes=originalCityExclusions && exclusionMeters>0 ?
                CoveredManhattanSites.footprintExclusions(tile:.init(key:"\(zoom)/\(address.x)/\(address.y)",origin:bounds.min,meters:exclusionMeters),sites:stockSites):[]
            tileBuildings: for shape in buildingsInView {
                guard let height=shape.buildingHeight,let base=shape.buildingBase else {continue}
                if originalCityExclusions,
                   CoveredManhattanSites.excludedSite(shape,metres:exclusionMeters,circles:excludes) != nil {continue}
                let count=shape.points.reduce(0) {$0+$1.count}
                guard CityTileSeams.owner(shape.points)
                else {continue}
                let cost=count*count
                guard cost<=1_000_000-roofChecks else {continue}
                roofChecks+=cost
                let rings=shape.points.map {$0.map {bounds.min+$0*(bounds.max-bounds.min)}}
                let points=rings.flatMap {$0}
                let centre=SIMD2((points.map(\.x).min()!+points.map(\.x).max()!)*0.5,
                                 (points.map(\.y).min()!+points.map(\.y).max()!)*0.5)
                if !originalCityExclusions && sites.contains(where:{hypot(centre.x-$0.0.x,centre.y-$0.0.y)<$0.1}) {continue}
                guard let polygons=VectorBuildingMesh.polygons(rings) else {continue}
                for polygon in polygons {
                    let points=polygon.flatMap {$0}
                    let point=points.reduce(.zero,+)/Double(points.count)
                    if originalCityBudget && !logicalBudget.fits(ringVertices:points.count) {break tileBuildings}
                    guard points.allSatisfy({mesh.height(at:$0) != nil}),
                          let ground=mesh.height(at:point),
                          let triangles=VectorBuildingMesh.extrude(rings:polygon,bottom:base,height:height,
                                                                  ground:ground,maxVertices:buildingBudget-buildings.count)
                    else {continue}
                    if originalCityBudget {logicalBudget.include(ringVertices:points.count)}
                    let seed=VectorRoofPlant.seed(featureID:shape.featureID,height:height)
                    let style=VectorFacade.style(shape.facadeColor,seed:seed)
                    let site=SIMD4(Float(bounds.min.x),Float(bounds.min.y),Float(point.x-bounds.min.x),Float(point.y-bounds.min.y))
                    buildings+=triangles.map {
                        var v=$0
                        v.material=SIMD4(Float(style),Float(ground),2,Float(height))
                        v.site=site
                        return v
                    }
                    if base==0,height>=46,polygon.count==1,roofCount<42 {
                        let result=VectorRoofPlant.build(ring:polygon[0],center:point,roof:ground+height,
                            variation:seed,
                            maxVertices:buildingBudget-buildings.count-roofPlants.count)
                        if !result.isEmpty {
                            roofPlants+=result.map {
                                var v=$0
                                v.material=SIMD4(v.material.x,Float(ground),3,Float(height))
                                v.site=site
                                return v
                            }
                            roofCount+=1
                        }
                    }
                }
            }
            if roofPlants.count<=buildingBudget-buildings.count {buildings+=roofPlants}
        }
        buildings+=bridge
        buildings+=landmarkVertices
        // The independent classifier owns alpha; vector geometry cannot tint the photograph.
        if geometryOnly {return (rgba,buildings)}
        var output=rgba
        let tiles=Double(1<<zoom),size=Self.size
        for y in 0..<mesh.count {
            try Task.checkCancellation()
            for x in 0..<mesh.count {
                let point=mesh.origin+SIMD2(Double(x),Double(y))*mesh.spacing
                guard let p=anchor.tileFraction(world:point,zoom:zoom),p.x.isFinite,p.y.isFinite,(0..<tiles).contains(p.y)
                else {return try unresolved()}
                let wrapped=p.x.truncatingRemainder(dividingBy:tiles)
                let xx=wrapped<0 ? wrapped+tiles:wrapped
                let column=min(Int(xx),Int(tiles)-1),row=Int(p.y)
                let px=min(size-1,max(0,Int((xx-Double(column))*Double(size))))
                let py=min(size-1,max(0,Int((p.y-Double(row))*Double(size))))
                guard let (mask,distance)=masks[.init(zoom:zoom,x:column,y:row)] else {return try unresolved()}
                let i=(py*size+px)*3, j=(y*mesh.count+x)*4
                // Ground-color preview only. Do not change geometry, true water depth or physics.
                let underBridge=admittedBridges.contains { $0.0.coversDeck(point-$0.1) }
                let water=mask[i]>0,bridge=mask[i+2]>0 && !underBridge,road=mask[i+1]>0 && !underBridge
                let color:[Int],mix:Int
                if bridge {color=[113,108,101];mix=57}
                else if road {color=[68,65,61];mix=18+Int(mask[i+1])/4}
                else if water {
                    let bank=max(0,Int(distance[py*size+px])-Int(VectorShoreDistance.land))
                    let shore=max(0,24-bank)
                    color=[30+shore/2,77+shore,94+shore/2];mix=57
                }
                else {continue}
                for c in 0..<3 {output[j+c]=UInt8((Int(rgba[j+c])*(100-mix)+color[c]*mix+50)/100)}
            }
        }
        return (output,buildings)
    }
}

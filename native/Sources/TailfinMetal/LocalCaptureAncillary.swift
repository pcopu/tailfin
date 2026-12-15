import Foundation
import TailfinCore

/// All assets are already an indexed local archive. Unlike live scenery this
/// path never calls a downloader, substitutes a stub, or retries a missing key.
enum LocalCaptureAncillary {
    struct Index:Decodable {let transportation:[String:Int]}
    struct Prepared {
        let plan:CaptureAncillaryPlan,root:URL,city:[VectorBuildingMesh.Vertex]
        let cityFocus:SIMD2<Double>,transportation:[String:Int]
        let stamps:[LocalCaptureTerrain.Stamp]
        var counts:[Int] {[plan.surface.count,plan.cities.count,plan.night.count]}
        func validate(_ candidate:CaptureAncillaryPlan)throws {
            guard candidate.surface==plan.surface,candidate.cities.map(\.key)==plan.cities.map(\.key),candidate.night==plan.night
            else {throw ShowcasePlan.Issue.detail}
        }
        func ensure()throws {
            try Task.checkCancellation()
            for item in stamps where try LocalCaptureTerrain.Stamp(item.url) != item {throw RollingAtlasSource.Issue.stale}
        }
        func file(_ layer:String,_ key:String,_ ext:String)->URL {
            root.appendingPathComponent(layer).appendingPathComponent(key+"."+ext)
        }
    }
    static func prepare(_ coverage:LocalCaptureTerrain.Result,altitude:Double,sunY:Double)throws->Prepared {
        guard let focus=coverage.cityFocus else {throw ShowcasePlan.Issue.detail}
        let root=coverage.source.root.deletingLastPathComponent().appendingPathComponent("ancillary",isDirectory:true)
        return try prepare(root,anchor:coverage.anchor,focus:coverage.plan.windows[2].center,cityFocus:focus,
                           altitude:altitude,sunY:sunY,height:{coverage.rings.height(at:$0)})
    }
    static func prepare(_ root:URL,anchor:GeoAnchor,focus:SIMD2<Double>,cityFocus:SIMD2<Double>,altitude:Double,sunY:Double,
                        height:(SIMD2<Double>)->Double?)throws->Prepared {
        let index=root.appendingPathComponent("surface-index.json")
        let stamp=try LocalCaptureTerrain.Stamp(index)
        let info=try JSONDecoder().decode(Index.self,from:HangarFinishes.read(index,cap:16384))
        let plan=try CaptureAncillaryPlan(anchor:anchor,focus:focus,cityFocus:cityFocus,altitude:altitude,sunY:sunY,
                                          transportation:info.transportation)
        guard Set(info.transportation.keys)==Set(plan.surface.map(\.key)),
              info.transportation.values.allSatisfy({(0...100_000).contains($0)}) else {throw ShowcasePlan.Issue.detail}
        var stamps=[stamp],city=[VectorBuildingMesh.Vertex]()
        func open(_ layer:String,_ key:String,_ ext:String,_ cap:Int)throws -> Data {
            try Task.checkCancellation()
            let f=root.appendingPathComponent(layer).appendingPathComponent(key+"."+ext)
            let snapshot=try LocalCaptureTerrain.Stamp(f),bytes=try HangarFinishes.read(f,cap:cap)
            guard try LocalCaptureTerrain.Stamp(f)==snapshot else {throw RollingAtlasSource.Issue.stale}
            stamps.append(snapshot)
            return bytes
        }
        for slot in plan.surface {
            let size=1024*1024*4,raw=try open("surface",slot.key,"rgba",size)
            guard raw.count==size else {throw ShowcasePlan.Issue.detail}
            let valid=raw.withUnsafeBytes { (b:UnsafeRawBufferPointer) in stride(from:3,to:size,by:4).allSatisfy{b[$0]>=16}}
            guard valid else {throw ShowcasePlan.Issue.detail}
        }
        for tile in plan.cities {
            let data=try open("city",tile.key,"pbf",VectorSurfaceTile.limit-1)
            let shapes=try VectorSurfaceTile.decode(data)
            for shape in shapes {
                guard let tall=shape.buildingHeight,let bottom=shape.buildingBase,CityTileSeams.owner(shape.points) else {continue}
                let rings=shape.points.map {$0.map {tile.origin+$0*tile.meters}}
                guard let polygons=VectorBuildingMesh.polygons(rings) else {continue}
                for polygon in polygons {
                    let points=polygon.flatMap{$0}
                    guard let ground=height(points.reduce(.zero,+)/Double(points.count)) else {throw ShowcasePlan.Issue.detail}
                    guard let vertices=VectorBuildingMesh.extrude(rings:polygon,bottom:bottom,height:tall,ground:ground,
                                                                  maxVertices:120_000-city.count)
                    else {throw ShowcasePlan.Issue.detail}
                    let seed=VectorRoofPlant.seed(featureID:shape.featureID,height:tall)
                    let style=VectorFacade.style(shape.facadeColor,seed:seed)
                    city+=vertices.map { item in
                        var v=item;v.material=SIMD4(Float(style),Float(ground),2,Float(tall))
                        v.site=SIMD4(Float(tile.origin.x),Float(tile.origin.y),0,0);return v
                    }
                }
            }
        }
        for tile in plan.night {
            guard try open("night",tile.key,"alpha",65536).count==65536 else {throw ShowcasePlan.Issue.detail}
        }
        let ready=Prepared(plan:plan,root:root,city:city,cityFocus:cityFocus,transportation:info.transportation,stamps:stamps)
        try ready.ensure()
        return ready
    }
}

import Foundation
import TailfinCore

struct LocalLandmarkFlyby {
    let id,label,region,code:String
    let frame:FlightPlaceCode.Frame

    init(_ raw:String,atlas:LocalAtlas,aircraft:FlightAirframe)throws {
        guard let id=FlightPlaceCode.landmarkID(raw),let match=atlas.destinations.first(where:{$0.id==id}),
              let code=FlightPlaceCode.landmarkCode(id) else {throw LocalAtlas.Issue.invalid}
        self.id=id;label=match.label;region=match.localizedRegion;self.code=code
        frame=try match.frame(aircraft,mode:.formation)
    }

    func prepare(anchor:GeoAnchor,mesh:GroundMesh)throws -> PreparedFlyby {
        let ready=try PreparedFlyby.make(frame,anchor:anchor,mesh:mesh)
        guard let subject=ready.subject,mesh.height(at:subject.point) != nil else {throw LocalAtlas.Issue.terrain}
        return ready
    }

    struct Report:Encodable {
        let id,label,region,code,coverage:String
        let frame:FlightPlaceCode.Frame
        let pose:PreparedFlyby.Report?
    }
    func report(_ prepared:PreparedFlyby?=nil,coverage:String="not-checked")->Report {
        Report(id:id,label:label,region:region,code:code,coverage:coverage,frame:frame,pose:prepared?.report(frame))
    }

}

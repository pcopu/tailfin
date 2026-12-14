import Foundation
import TailfinCore

/// Same local Atlas frame as preflight. In flight, do not swap provider or suspend a
/// covered position for asynchronous tile work: both launch and look target must
/// fit the already admitted snapshot.
enum LiveAtlasPreflight {
    static func prepare(_ frame:FlightPlaceCode.Frame,profile:FlightAirframe,
                        anchor:GeoAnchor,mesh:GroundMesh)throws -> PreparedFlyby {
        guard frame.airframe==profile else {throw LocalAtlas.Issue.invalid}
        let plan=try PreparedFlyby.make(frame,anchor:anchor,mesh:mesh)
        if let subject=plan.subject,mesh.height(at:subject.point)==nil {throw LocalAtlas.Issue.terrain}
        return plan
    }
}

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

extension LiveAtlasPreflight {
    struct Move:Sendable {
        let destination:PreparedFlyby
        let terrain:SurfaceStream.Result
        let staged:LocalSurfaceInput
    }
    /// A distant region is staged from the same user-supplied provider in an independent actor.
    /// No missing data may replace the displayed terrain or change the flight.
    static func stage(_ frame:FlightPlaceCode.Frame,profile:FlightAirframe,from input:LocalSurfaceInput)async throws->Move {
        guard frame.airframe==profile else {throw LocalAtlas.Issue.invalid}
        try Task.checkCancellation()
        let staged=try await input.stagingFork()
        let location=SIMD2(frame.lat,frame.lon)
        let terrain:SurfaceStream.Result
        if staged.acceptsFramingWindow,let target=try PreparedFlyby.subjectPoint(frame,anchor:staged.anchor) {
            let start=try staged.origin(location)
            guard let paired=try await staged.framingWindow(around:start,subject:target,detail:staged.detail)
            else {throw LocalAtlas.Issue.terrain}
            terrain=paired
        } else {terrain=try await staged.initial(location,checkDetail:true)}
        try Task.checkCancellation()
        guard terrain.status != .retained else {throw LocalAtlas.Issue.terrain}
        let destination=try prepare(frame,profile:profile,anchor:staged.anchor,mesh:terrain.surface.mesh)
        return Move(destination:destination,terrain:terrain,staged:staged)
    }
}

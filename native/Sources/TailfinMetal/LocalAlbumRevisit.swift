import Foundation
import TailfinCore

/// A saved photo's exact view is not a rounded public FlightPlaceCode.
/// Retain the archival pose and condition fields through local staging.
enum LocalAlbumRevisit {
    struct Candidate:Sendable {
        let viewed:FlightAlbum.Revisit
        let surface:SurfaceStream.Result
        let staged:LocalSurfaceInput
        let aircraft:LocalHangar.Board?
    }

    static func prepare(_ photo:FlightAlbum.Photo,anchor:GeoAnchor,mesh:GroundMesh,
                        profile:FlightAirframe)throws->FlightAlbum.Revisit {
        let result=try FlightAlbum.revisit(photo,anchor:anchor,mesh:mesh,aircraft:profile)
        if let subject=result.subject,mesh.height(at:subject.point)==nil {throw LocalAtlas.Issue.terrain}
        return result
    }

    static func needsBoard(_ photo:FlightAlbum.Photo,current:FlightAirframe,appearance:FlightAlbum.Appearance?)->Bool {
        photo.frame.aircraft != current.rawValue || (photo.frame.appearance != nil && photo.frame.appearance != appearance)
    }

    static func board(_ photo:FlightAlbum.Photo,current:FlightAirframe,appearance:FlightAlbum.Appearance?,
                      hangar:LocalHangar?,finishes:HangarFinishes,optics:Bool)async throws->LocalHangar.Board? {
        try Task.checkCancellation()
        guard needsBoard(photo,current:current,appearance:appearance) else {return nil}
        guard let model=FlightAirframe(rawValue:photo.frame.aircraft),let hangar else {throw LocalHangar.Issue.unavailable}
        return try await CrossAircraftAtlas.selectedBoard(for:model,in:hangar,finishes:finishes,optics:optics,
                                                           appearance:photo.frame.appearance)
    }

    static func stage(_ photo:FlightAlbum.Photo,current:FlightAirframe,appearance:FlightAlbum.Appearance?=nil,
                      input:LocalSurfaceInput,hangar:LocalHangar?,finishes:HangarFinishes,optics:Bool)async throws->Candidate {
        try Task.checkCancellation()
        guard let model=FlightAirframe(rawValue:photo.frame.aircraft),let lat=photo.frame.lat,let lon=photo.frame.lon
        else {throw FlightAlbum.Issue.badFrame}
        let next=try await board(photo,current:current,appearance:appearance,hangar:hangar,finishes:finishes,optics:optics)
        let staged=try await input.stagingFork()
        let surface=try await staged.initial(SIMD2(lat,lon),checkDetail:true)
        try Task.checkCancellation()
        guard surface.status != .retained else {throw LocalAtlas.Issue.terrain}
        return Candidate(viewed:try prepare(photo,anchor:staged.anchor,mesh:surface.surface.mesh,profile:model),
                         surface:surface,staged:staged,aircraft:next)
    }
}

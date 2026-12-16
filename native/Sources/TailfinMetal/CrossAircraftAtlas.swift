import Foundation
import TailfinCore

/// The two independent resources are staged privately. A caller can only
/// publish when both are admitted and its live generation is still current.
enum CrossAircraftAtlas {
    struct Candidate:Sendable {
        let aircraft:LocalHangar.Board
        let move:LiveAtlasPreflight.Move
    }

    static func stage(frame:FlightPlaceCode.Frame,from current:FlightAirframe,hangar:LocalHangar,
                      finishes:HangarFinishes,optics:Bool,surface:LocalSurfaceInput)async throws->Candidate {
        try Task.checkCancellation()
        let model=frame.airframe
        guard model != current else {throw LocalAtlas.Issue.invalid}
        let board=try await selectedBoard(for:model,in:hangar,finishes:finishes,optics:optics)
        let move=try await LiveAtlasPreflight.stage(frame,profile:model,from:surface)
        try Task.checkCancellation()
        return Candidate(aircraft:board,move:move)
    }

    static func selectedBoard(for model:FlightAirframe,in hangar:LocalHangar,finishes:HangarFinishes,
                              optics:Bool,appearance:FlightAlbum.Appearance?=nil)async throws->LocalHangar.Board {
        try Task.checkCancellation()
        let work=Task.detached(priority:.userInitiated) {
            try Task.checkCancellation()
            if let appearance {return try hangar.archivedBoard(model,appearance:appearance,optics:optics)}
            let inventory=try hangar.inventory(finishes)
            guard let choice=inventory.first(where:{$0.profile==model})?.selected else {
                throw LocalHangar.Issue.unavailable
            }
            return try hangar.switching(to:model,id:choice,optics:optics)
        }
        let board=try await withTaskCancellationHandler(operation:{try await work.value},onCancel:{work.cancel()})
        try Task.checkCancellation()
        return board
    }
}

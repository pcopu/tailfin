import Foundation
import TailfinCore

/// Local paired scenery uses its fixed provider chart for tile addresses and
/// one relocatable render chart for imagery, elevation, masks and aircraft.
struct PairedRollingFlight:Sendable {
    enum Issue:LocalizedError {
        case configuration,stale,overlap
        var errorDescription:String? {
            switch self {
            case .configuration: "Paired rebasing requires local --world-surface terrain without Atlas, album, capture, night imagery or custom harbor."
            case .stale: "A newer paired terrain transaction replaced this one."
            case .overlap: "The next paired terrain window does not overlap the active flight."
            }
        }
    }
    struct Request:Sendable {
        let point:SIMD2<Double>
        fileprivate let epoch:UInt64
    }
    struct Staged:Sendable {
        let rolling:PairedRollingFlight
        let transition:SurfaceTransition
    }
    struct Rebase:Sendable {
        let rolling:PairedRollingFlight
        let flight:FixedWing
        let shift:TerrainOriginRebase
    }

    private(set) var anchor:GeoAnchor
    private(set) var basis=TerrainRenderBasis()
    private(set) var snapshot:SurfaceStream.Snapshot
    private var source:SurfaceStream.Snapshot,epoch:UInt64=0

    init(anchor:GeoAnchor,initial:SurfaceStream.Snapshot) {
        self.anchor=anchor;source=initial;snapshot=initial
    }

    mutating func reset(anchor:GeoAnchor,initial:SurfaceStream.Snapshot) {
        epoch &+= 1
        self.anchor=anchor;source=initial;snapshot=initial;basis=TerrainRenderBasis()
    }

    mutating func begin(at point:SIMD2<Double>)->Request {
        epoch &+= 1
        return Request(point:basis.source(point),epoch:epoch)
    }

    func stage(_ result:SurfaceStream.Result,for request:Request,at point:SIMD2<Double>)throws->Staged? {
        try Task.checkCancellation()
        guard request.epoch==epoch else {throw Issue.stale}
        guard result.status != .retained, result.surface.generation != source.generation else {return nil}
        guard result.surface.generation > source.generation else {throw Issue.stale}
        let candidate=try basis.convert(result.surface)
        guard result.surface.mesh.height(at:request.point) != nil,snapshot.mesh.height(at:point) != nil,
              candidate.mesh.height(at:point) != nil,let transition=SurfaceTransition.reproject(from:snapshot,to:candidate),
              transition.height(at:point,elapsed:0) != nil else {throw Issue.overlap}
        var next=self
        next.source=result.surface;next.snapshot=candidate
        return Staged(rolling:next,transition:transition)
    }

    /// Rebuild metadata from the unreprojected source, not from the previous
    /// render spacing: exact vertex spacing stays consistent for later fades.
    func rebase(_ flight:FixedWing)throws->Rebase? {
        try Task.checkCancellation()
        let at=SIMD2(flight.position.x,flight.position.z)
        guard let shift=anchor.rebase(at:at) else {return nil}
        var next=self,aircraft=flight
        next.basis.shift(shift)
        let moved=try next.basis.convert(source)
        guard let before=snapshot.mesh.height(at:at),let after=moved.mesh.height(at:.zero),abs(before-after)<1e-6
        else {throw Issue.overlap}
        next.epoch &+= 1;next.anchor=shift.anchor;next.snapshot=moved
        aircraft.shiftOrigin(shift)
        return Rebase(rolling:next,flight:aircraft,shift:shift)
    }

    static func validate(enabled:Bool,local:Bool,pairedOnly:Bool)throws {
        if enabled && !(local && pairedOnly) {throw Issue.configuration}
    }
}

import Foundation
import TailfinCore

/// The elevation provider stays in its launch chart. Stage the rebased render
/// mesh and flight together, and convert each later source window before upload.
struct MapzenRollingFlight:Sendable {
    enum Issue:LocalizedError {
        case configuration,stale,overlap
        var errorDescription:String? {
            switch self {
            case .configuration: "Mapzen rebasing requires an elevation-only Mapzen flight, without Atlas, album, captures or night imagery."
            case .stale: "A newer terrain transaction replaced this one."
            case .overlap: "The next Mapzen window does not preserve active terrain."
            }
        }
    }
    struct Request:Sendable {
        let point:SIMD2<Double>
        fileprivate let epoch:UInt64
    }
    struct Rebase:Sendable {
        let rolling:MapzenRollingFlight
        let flight:FixedWing
        let shift:TerrainOriginRebase
    }

    private(set) var anchor:GeoAnchor
    private(set) var mesh:GroundMesh
    private(set) var basis=TerrainRenderBasis()
    private var epoch:UInt64=0
    private var admittedSource:UInt64?

    init(anchor:GeoAnchor,mesh:GroundMesh) {(self.anchor,self.mesh)=(anchor,mesh)}

    mutating func reset(anchor:GeoAnchor,mesh:GroundMesh) {
        epoch &+= 1
        self.anchor=anchor;self.mesh=mesh;basis=TerrainRenderBasis();admittedSource=nil
    }

    mutating func begin(at point:SIMD2<Double>)->Request {
        epoch &+= 1
        return Request(point:basis.source(point),epoch:epoch)
    }

    func admit(_ window:TerrainStream.Window,for request:Request,at point:SIMD2<Double>)throws->Self {
        try Task.checkCancellation()
        guard request.epoch==epoch,admittedSource.map({window.generation >= $0}) ?? true else {throw Issue.stale}
        guard window.mesh.height(at:request.point) != nil,
              let converted=basis.convert(window.mesh),let old=mesh.height(at:point),
              let new=converted.height(at:point),abs(old-new)<1e-6 else {throw Issue.overlap}
        var next=self
        next.mesh=converted;next.admittedSource=window.generation
        return next
    }

    /// Like the original 30 km gate, preserve the visible terrain and plane
    /// when relocating the origin. The height buffer needs no reupload: the
    /// lattice moves, not its elevation data. No state is changed on refusal.
    func rebase(_ flight:FixedWing)throws->Rebase? {
        try Task.checkCancellation()
        let at=SIMD2(flight.position.x,flight.position.z)
        guard let shift=anchor.rebase(at:at) else {return nil}
        guard let before=mesh.height(at:at),let moved=shift.stage(mesh),
              let after=moved.height(at:.zero),abs(before-after)<1e-6 else {throw Issue.overlap}
        var next=self,aircraft=flight
        next.epoch &+= 1;next.anchor=shift.anchor;next.mesh=moved;next.basis.shift(shift)
        aircraft.shiftOrigin(shift)
        return Rebase(rolling:next,flight:aircraft,shift:shift)
    }

    static func validate(enabled:Bool,mapzen:Bool,sceneryOnly:Bool)throws {
        if enabled && !(mapzen && sceneryOnly) {throw Issue.configuration}
    }
}

import Foundation

/// Re-express a complete paired window in the new local Mercator basis.
public struct TerrainOriginRebase:Sendable {
    public let anchor:GeoAnchor
    public let origin,latLon:SIMD2<Double>
    public let scale:Double

    public func point(_ previous:SIMD2<Double>)->SIMD2<Double> {(previous-origin)*scale}
    public func previous(_ next:SIMD2<Double>)->SIMD2<Double> {next/scale+origin}

    public func stage(_ previous:TerrainCascade)throws->TerrainCascade {
        func move(_ old:TerrainCascade.Ring)throws->TerrainCascade.Ring {
            // City and other anchored geometry need their own complete transaction.
            guard old.surface.buildings.isEmpty,
                  let mesh=old.mesh.rebased(origin:point(old.mesh.origin),scale:scale),
                  let ring=TerrainCascade.Ring(SurfaceStream.Snapshot(mesh:mesh,rgba:old.surface.rgba,
                     level:old.surface.level,generation:old.surface.generation),opacity:old.opacity)
            else {throw TerrainCascade.Issue.invalid}
            return ring
        }
        return try TerrainCascade(far:move(previous.far),mid:previous.mid.map(move),detail:previous.detail.map(move))
    }
}

import Foundation

/// Re-express a complete paired window in the new local Mercator basis.
public struct TerrainOriginRebase:Sendable {
    public let anchor:GeoAnchor
    public let origin,latLon:SIMD2<Double>
    public let scale:Double

    public func point(_ previous:SIMD2<Double>)->SIMD2<Double> {(previous-origin)*scale}
    public func previous(_ next:SIMD2<Double>)->SIMD2<Double> {next/scale+origin}

    public func translated(_ position:SIMD3<Double>)->SIMD3<Double> {
        position-SIMD3(origin.x,0,origin.y)
    }

    public func stage(_ mesh:GroundMesh)->GroundMesh? {
        mesh.rebased(origin:point(mesh.origin),scale:scale)
    }

    public func stage(_ previous:TerrainCascade)throws->TerrainCascade {
        try Self.convert(previous,origin:origin,scale:scale)
    }

    /// Stable provider coordinates are never mutated by a live-origin change.
    public static func convert(_ previous:TerrainCascade,origin:SIMD2<Double>,scale:Double)throws->TerrainCascade {
        guard origin.x.isFinite,origin.y.isFinite,scale.isFinite,scale>0 else {throw TerrainCascade.Issue.invalid}
        func move(_ old:TerrainCascade.Ring)throws->TerrainCascade.Ring {
            let buildings=old.surface.buildings.map { item in
                var item=item
                item.position.x=Float((Double(item.position.x)-origin.x)*scale)
                item.position.z=Float((Double(item.position.z)-origin.y)*scale)
                item.site.x *= Float(scale);item.site.y *= Float(scale)
                return item
            }
            guard buildings.allSatisfy({$0.position.x.isFinite && $0.position.z.isFinite}),
                  let mesh=old.mesh.rebased(origin:(old.mesh.origin-origin)*scale,scale:scale),
                  let ring=TerrainCascade.Ring(SurfaceStream.Snapshot(mesh:mesh,rgba:old.surface.rgba,
                     buildings:buildings,level:old.surface.level,generation:old.surface.generation,mixedLevels:old.surface.mixedLevels),opacity:old.opacity)
            else {throw TerrainCascade.Issue.invalid}
            return ring
        }
        return try TerrainCascade(far:move(previous.far),mid:previous.mid.map(move),detail:previous.detail.map(move))
    }
}

/// Composed transform from the fixed tile-provider basis to the current view basis.
public struct TerrainRenderBasis: Sendable {
    public private(set) var origin=SIMD2<Double>.zero,scale=1.0
    public init() {}
    public func source(_ point:SIMD2<Double>)->SIMD2<Double> {point/scale+origin}
    public func view(_ point:SIMD2<Double>)->SIMD2<Double> {(point-origin)*scale}
    public func convert(_ mesh:GroundMesh)->GroundMesh? {
        mesh.rebased(origin:view(mesh.origin),scale:scale)
    }
    public mutating func shift(_ next:TerrainOriginRebase) {
        origin=source(next.origin);scale *= next.scale
    }
    public func convert(_ rings:TerrainCascade)throws->TerrainCascade {
        if origin == .zero && scale == 1 {return rings}
        return try TerrainOriginRebase.convert(rings,origin:origin,scale:scale)
    }
}

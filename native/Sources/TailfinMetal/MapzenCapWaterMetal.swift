import TailfinCore

/// Select only the complete analytic Arctic tuple already committed by the
/// wide Mapzen handoff, never a measured/mixed raster or an Antarctic cap.
enum MapzenCapWaterMetal {
    static let heightBytes=PolarSurface.side*PolarSurface.side*MemoryLayout<Float>.stride

    static func admits(kind:PolarSurface?,rings:TerrainCascade?)->Bool {
        guard kind == .arctic,let rings,let mid=rings.mid,let near=rings.detail else {return false}
        return band(rings.far,spacing:PolarSurface.Wide.farSpan/Double(PolarSurface.side-1)) &&
               band(mid,spacing:PolarSurface.Wide.midSpan/Double(PolarSurface.side-1)) &&
               band(near,spacing:PolarSurface.step)
    }

    private static func band(_ ring:TerrainCascade.Ring,spacing:Double)->Bool {
        guard ring.opacity==1,ring.mesh.count==PolarSurface.side,ring.mesh.spacing==spacing else {return false}
        let source=ring.surface
        return source.level.dem==0 && source.level.color==0 && source.mixedLevels==nil && source.buildings.isEmpty
    }
}

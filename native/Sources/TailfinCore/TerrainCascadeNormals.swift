import Foundation

/// Stage all original half-float X/Z fields on the sealed source lattice.
/// An affine change of display chart relocates the current textures without
/// altering their bits, as the original shifts the current active atlas.
public enum TerrainCascadeNormals {
    public struct Plane:Sendable {
        public let side:Int
        public let words:[UInt16]
    }
    static func complete(_ rings:TerrainCascade)throws->[TerrainCascade.Ring] {
        guard let mid=rings.mid,let detail=rings.detail else {throw TerrainCascade.Issue.invalid}
        let complete=[rings.far,mid,detail]
        guard complete.allSatisfy({$0.opacity==1 && ($0.mesh.count==129 || $0.mesh.count==257)})
        else {throw TerrainCascade.Issue.invalid}
        return complete
    }
    public static func pack(_ basis:TerrainCascade)throws->[Plane] {
        try complete(basis).map { ring in
            try Task.checkCancellation()
            let side=ring.mesh.count
            return Plane(side:side,words:try TerrainPackedDEM.pack(ring.mesh.heights,size:side,span:ring.span))
        }
    }
    /// Geometry, color and tier state must still be exactly the same source
    /// data. Placement/spacing may change together in an affine relocation.
    public static func canRelocate(_ from:TerrainCascade,to new:TerrainCascade)->Bool {
        guard let a=try? complete(from),let b=try? complete(new) else {return false}
        let scale=b[0].mesh.spacing/a[0].mesh.spacing
        guard scale.isFinite,scale>0 else {return false}
        let translation=b[0].mesh.origin-a[0].mesh.origin*scale
        return zip(a,b).allSatisfy { previous,next in
            let expected=previous.mesh.origin*scale+translation
            return next.mesh.count==previous.mesh.count && abs(next.mesh.spacing-previous.mesh.spacing*scale)<1e-8 &&
                abs(next.mesh.origin.x-expected.x)<1e-6 && abs(next.mesh.origin.y-expected.y)<1e-6 &&
                next.surface.generation==previous.surface.generation && next.surface.level==previous.surface.level &&
                next.mesh.heights==previous.mesh.heights && next.surface.rgba==previous.surface.rgba
        }
    }
}

import TailfinCore

/// Resource reuse is narrower than equal visual coverage: the same analytic
/// allocation must retain its generation, footprint and every input byte.
enum PolarBandReuse {
    struct Plan {
        let far,mid,near:Bool
        var slots:[Bool] {[far,mid,near]}
    }

    static func plan(from old:TerrainCascade?,to next:TerrainCascade,newChart:Bool=false)->Plan {
        guard !newChart,let old,let oldMid=old.mid,let oldNear=old.detail,oldMid.opacity==1,oldNear.opacity==1,
              let mid=next.mid,let near=next.detail else {return Plan(far:false,mid:false,near:false)}
        return Plan(far:matches(old.far.surface,ring:next.far),
                    mid:matches(oldMid.surface,ring:mid),near:matches(oldNear.surface,ring:near))
    }

    static func matches(_ saved:SurfaceStream.Snapshot,ring next:TerrainCascade.Ring)->Bool {
        let current=next.surface,a=saved.mesh,b=current.mesh
        guard a.count==PolarSurface.side,b.count==a.count,a.origin==b.origin,a.spacing==b.spacing,
              saved.generation==current.generation,next.opacity==1,
              saved.level.dem==0,saved.level.color==0,current.level==saved.level,
              saved.mixedLevels==nil,current.mixedLevels==nil,
              saved.buildings.isEmpty,current.buildings.isEmpty
        else {return false}
        // Swift Float equality treats signed zeros as equal; do not reuse
        // a different encoded height. Shared retained arrays take the fast path.
        let sameHeight=a.heights.withUnsafeBytes { lhs in
            b.heights.withUnsafeBytes { rhs in exact(lhs,rhs) }
        }
        return sameHeight && saved.rgba.withUnsafeBytes { lhs in
            current.rgba.withUnsafeBytes { rhs in exact(lhs,rhs) }
        }
    }

    static func exact(_ lhs:UnsafeRawBufferPointer,_ rhs:UnsafeRawBufferPointer)->Bool {
        lhs.count==rhs.count && (lhs.baseAddress==rhs.baseAddress || lhs.elementsEqual(rhs))
    }
}

#if os(macOS)
import Metal
import TailfinCore

struct TerrainCascadeMetal {
    struct Placement {var mid,detail:SIMD4<Float>}
    let rings:TerrainCascade
    let mid,detail:SurfaceMetal?
    init(_ rings:TerrainCascade,gpu:MTLDevice,sourcePhotography:Bool=false)throws {
        self.rings=rings
        mid=try rings.mid.map {try SurfaceMetal($0.surface,gpu:gpu,sourcePhotography:sourcePhotography)}
        detail=try rings.detail.map {try SurfaceMetal($0.surface,gpu:gpu,sourcePhotography:sourcePhotography)}
    }
    var placement:Placement {
        func bounds(_ ring:TerrainCascade.Ring?)->SIMD4<Float> {
            guard let ring else {return .zero}
            return SIMD4(Float(ring.mesh.origin.x),Float(ring.mesh.origin.y),Float(1/ring.span),Float(ring.mesh.count))
        }
        return Placement(mid:bounds(rings.mid),detail:bounds(rings.detail))
    }
}
#endif

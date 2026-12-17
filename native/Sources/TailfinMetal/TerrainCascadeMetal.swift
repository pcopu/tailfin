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
    static func fixedNormalTextures(_ rings:TerrainCascade,gpu:MTLDevice)throws->[MTLTexture] {
        guard let mid=rings.mid,let detail=rings.detail else {throw TerrainCascade.Issue.invalid}
        return try [rings.far,mid,detail].map { ring in
            let n=ring.mesh.count
            guard n==129 || n==257 else {throw TerrainCascade.Issue.invalid}
            let bits=try TerrainPackedDEM.pack(ring.mesh.heights,size:n,span:ring.span)
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:n,height:n,mipmapped:false)
            d.storageMode = .shared;d.usage = .shaderRead
            guard let t=gpu.makeTexture(descriptor:d),bits.count==n*n*4 else {throw TerrainCascade.Issue.invalid}
            bits.withUnsafeBytes {ptr in
                t.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:ptr.baseAddress!,bytesPerRow:n*8)
            }
            return t
        }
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

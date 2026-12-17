#if os(macOS)
import Metal
import TailfinCore

struct TerrainCascadeMetal {
    struct Placement {var mid,detail:SIMD4<Float>}
    let rings:TerrainCascade
    let mid,detail:SurfaceMetal?
    let sourceNormalTextures:[MTLTexture]?
    init(_ rings:TerrainCascade,gpu:MTLDevice,sourcePhotography:Bool=false,
         sourceNormals:TerrainCascade?=nil,relocatedFrom:TerrainCascadeMetal?=nil)throws {
        self.rings=rings
        guard sourceNormals==nil || relocatedFrom==nil else {throw TerrainCascade.Issue.invalid}
        if let from=relocatedFrom {
            guard TerrainCascadeNormals.canRelocate(from.rings,to:rings),
                  from.sourceNormalTextures != nil || sourcePhotography,
                  let nextMid=rings.mid,let nextDetail=rings.detail,
                  let oldMid=from.mid,let oldDetail=from.detail,
                  !sourcePhotography || (oldMid.photography != nil && oldDetail.photography != nil)
            else {throw TerrainCascade.Issue.invalid}
            sourceNormalTextures=from.sourceNormalTextures
            mid=try oldMid.relocated(nextMid.surface,gpu:gpu)
            detail=try oldDetail.relocated(nextDetail.surface,gpu:gpu)
            return
        } else if let sourceNormals {
            guard TerrainCascadeNormals.canRelocate(sourceNormals,to:rings) else {throw TerrainCascade.Issue.invalid}
            sourceNormalTextures=try Self.normalTextures(TerrainCascadeNormals.pack(sourceNormals),gpu:gpu)
        } else {sourceNormalTextures=nil}
        mid=try rings.mid.map {try SurfaceMetal($0.surface,gpu:gpu,sourcePhotography:sourcePhotography)}
        detail=try rings.detail.map {try SurfaceMetal($0.surface,gpu:gpu,sourcePhotography:sourcePhotography)}
    }
    /// A native procedural cap only has paired RGB and elevation. Use
    /// the retained, byte-validated resources for the translated holdover.
    init(relocatingPolar old:TerrainCascadeMetal,to rings:TerrainCascade,gpu:MTLDevice)throws {
        guard old.sourceNormalTextures==nil,let fromMid=old.mid,let fromDetail=old.detail,
              fromMid.photography==nil,fromDetail.photography==nil,
              let nextMid=rings.mid,let nextDetail=rings.detail,
              [rings.far,nextMid,nextDetail].allSatisfy({$0.mesh.count==PolarSurface.side && $0.opacity==1})
        else {throw TerrainCascade.Issue.invalid}
        self.rings=rings;sourceNormalTextures=nil
        mid=try fromMid.relocated(nextMid.surface,gpu:gpu)
        detail=try fromDetail.relocated(nextDetail.surface,gpu:gpu)
    }

    private static func normalTextures(_ packed:[TerrainCascadeNormals.Plane],gpu:MTLDevice)throws->[MTLTexture] {
        try packed.map { data in
            let n=data.side,bits=data.words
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

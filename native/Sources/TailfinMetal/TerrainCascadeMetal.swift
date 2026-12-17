#if os(macOS)
import Metal
import TailfinCore

struct TerrainCascadeMetal {
    struct Placement {var mid,detail:SIMD4<Float>}
    let rings:TerrainCascade
    let mid,detail:SurfaceMetal?
    let sourceNormalTextures:[MTLTexture]?
    init(_ rings:TerrainCascade,gpu:MTLDevice,sourcePhotography:Bool=false,
         sourceNormals:TerrainCascade?=nil,relocatedFrom:TerrainCascadeMetal?=nil,polarNormals:Bool=false)throws {
        self.rings=rings
        guard sourceNormals==nil || relocatedFrom==nil else {throw TerrainCascade.Issue.invalid}
        guard !polarNormals || (sourceNormals==nil && relocatedFrom==nil && !sourcePhotography)
        else {throw TerrainCascade.Issue.invalid}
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
            let planes=try TerrainCascadeNormals.pack(sourceNormals)
            sourceNormalTextures=try Self.normalTextures(planes.map {($0.side,$0.words)},gpu:gpu)
        } else if polarNormals {
            let planes=try PolarMacroNormalMetal.pack(rings)
            sourceNormalTextures=try Self.normalTextures(planes.map {(PolarSurface.side,$0)},gpu:gpu)
        } else {sourceNormalTextures=nil}
        mid=try rings.mid.map {try SurfaceMetal($0.surface,gpu:gpu,sourcePhotography:sourcePhotography)}
        detail=try rings.detail.map {try SurfaceMetal($0.surface,gpu:gpu,sourcePhotography:sourcePhotography)}
    }
    /// Keep the exact paired RGB, height and optional macro slope of the
    /// byte-validated, purely translated polar holdover.
    init(relocatingPolar old:TerrainCascadeMetal,to rings:TerrainCascade,gpu:MTLDevice)throws {
        guard let fromMid=old.mid,let fromDetail=old.detail,
              fromMid.photography==nil,fromDetail.photography==nil,
              let nextMid=rings.mid,let nextDetail=rings.detail,
              [rings.far,nextMid,nextDetail].allSatisfy({$0.mesh.count==PolarSurface.side && $0.opacity==1})
        else {throw TerrainCascade.Issue.invalid}
        if let normals=old.sourceNormalTextures {
            guard normals.count==3,normals.allSatisfy({$0.pixelFormat == .rgba16Float &&
                $0.width==PolarSurface.side && $0.height==PolarSurface.side}) else {throw TerrainCascade.Issue.invalid}
        }
        self.rings=rings;sourceNormalTextures=old.sourceNormalTextures
        mid=try fromMid.relocated(nextMid.surface,gpu:gpu)
        detail=try fromDetail.relocated(nextDetail.surface,gpu:gpu)
    }

    private static func normalTextures(_ packed:[(side:Int,words:[UInt16])],gpu:MTLDevice)throws->[MTLTexture] {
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

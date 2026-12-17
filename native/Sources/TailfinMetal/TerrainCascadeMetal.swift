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

    /// This is only an ordinary refresh in the current analytic chart.
    /// Stage each altered payload and then commit the complete tuple in FlightView.
    init(refreshingPolar old:TerrainCascadeMetal,to rings:TerrainCascade,gpu:MTLDevice,polarNormals:Bool)throws {
        guard let nextMid=rings.mid,let nextNear=rings.detail else {throw TerrainCascade.Issue.invalid}
        let reuse=PolarBandReuse.plan(from:old.rings,to:rings)
        let keepMid=reuse.mid ? Self.retainedPolarSurface(old.mid,for:nextMid,gpu:gpu):nil
        let keepNear=reuse.near ? Self.retainedPolarSurface(old.detail,for:nextNear,gpu:gpu):nil
        self.rings=rings
        mid=try keepMid ?? SurfaceMetal(nextMid.surface,gpu:gpu)
        detail=try keepNear ?? SurfaceMetal(nextNear.surface,gpu:gpu)
        if polarNormals {
            let prior=old.sourceNormalTextures,flags=reuse.slots
            var staged=[MTLTexture]()
            for (i,band) in [rings.far,nextMid,nextNear].enumerated() {
                if flags[i],let prior,prior.count==3,Self.reusablePolarNormal(prior[i],gpu:gpu) {
                    staged.append(prior[i])
                } else {
                    let words=try PolarMacroNormalMetal.packBand(band)
                    staged.append(try Self.normalTexture(side:PolarSurface.side,words:words,gpu:gpu))
                }
            }
            sourceNormalTextures=staged
        } else {sourceNormalTextures=nil}
    }

    static func retainedPolarSurface(_ old:SurfaceMetal?,for band:TerrainCascade.Ring,gpu:MTLDevice)->SurfaceMetal? {
        let n=PolarSurface.side
        guard let old,old.heights.device === gpu,old.color.device === gpu,
              old.heights.length==n*n*MemoryLayout<Float>.stride,
              old.color.width==n,old.color.height==n,old.color.mipmapLevelCount==1,
              old.color.pixelFormat == .rgba8Unorm_srgb,old.photography==nil,old.buildingVertices==nil,
              PolarBandReuse.matches(old.snapshot,ring:band)
        else {return nil}
        return old
    }

    private static func reusablePolarNormal(_ normal:MTLTexture,gpu:MTLDevice)->Bool {
        normal.device === gpu && normal.textureType == .type2D && normal.pixelFormat == .rgba16Float &&
            normal.width==PolarSurface.side && normal.height==PolarSurface.side && normal.mipmapLevelCount==1
    }

    private static func normalTextures(_ packed:[(side:Int,words:[UInt16])],gpu:MTLDevice)throws->[MTLTexture] {
        try packed.map {try normalTexture(side:$0.side,words:$0.words,gpu:gpu)}
    }

    private static func normalTexture(side n:Int,words bits:[UInt16],gpu:MTLDevice)throws->MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:n,height:n,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        guard let t=gpu.makeTexture(descriptor:d),bits.count==n*n*4 else {throw TerrainCascade.Issue.invalid}
        bits.withUnsafeBytes {ptr in
            t.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:ptr.baseAddress!,bytesPerRow:n*8)
        }
        return t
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

#if os(macOS)
import Metal
import TailfinCore

struct PolarPackedMidMetal {
    let kind:PolarSurface
    private let source:SurfaceStream.Snapshot
    let texture:MTLTexture

    init(_ input:PolarPackedMidBand,gpu:MTLDevice)throws {
        let n=PolarPackedMidBand.side
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:n,height:n,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        guard input.words.count==n*n*4,let texture=gpu.makeTexture(descriptor:d) else {throw TerrainCascade.Issue.invalid}
        input.words.withUnsafeBytes { bytes in
            texture.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:bytes.baseAddress!,bytesPerRow:n*8)
        }
        kind=input.kind;source=input.source;self.texture=texture
    }

    private init(holding old:Self,source:SurfaceStream.Snapshot) {
        kind=old.kind;texture=old.texture;self.source=source
    }

    func carrying(_ kind:PolarSurface,seal:PolarPackedTranslation,gpu:MTLDevice)throws->Self {
        let old=seal.old,held=seal.held
        guard let before=old.rings.mid,let after=held.rings.mid,matches(kind:kind,mid:before,gpu:gpu)
        else {throw TerrainCascade.Issue.invalid}
        let resource=Self(holding:self,source:after.surface)
        guard resource.matches(kind:kind,mid:after,gpu:gpu) else {throw TerrainCascade.Issue.invalid}
        return resource
    }

    func matches(kind expected:PolarSurface,mid:TerrainCascade.Ring,gpu:MTLDevice)->Bool {
        let n=PolarPackedMidBand.side
        return kind==expected && texture.device === gpu && texture.width==n && texture.height==n &&
            texture.pixelFormat == .rgba16Float && PolarBandReuse.matches(source,ring:mid)
    }
}
#endif

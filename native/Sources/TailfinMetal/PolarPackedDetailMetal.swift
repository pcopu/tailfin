#if os(macOS)
import Metal
import TailfinCore

struct PolarPackedDetailMetal {
    let kind:PolarSurface
    private let profile:SurfaceDetail.Profile
    private let source:SurfaceStream.Snapshot
    let texture:MTLTexture

    init(_ input:PolarPackedDetailBand,gpu:MTLDevice)throws {
        let n=PolarPackedDetailBand.side
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:n,height:n,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        guard input.words.count==n*n*4,let texture=gpu.makeTexture(descriptor:d) else {throw TerrainCascade.Issue.invalid}
        input.words.withUnsafeBytes { bytes in
            texture.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:bytes.baseAddress!,bytesPerRow:n*8)
        }
        kind=input.kind;profile=input.profile;source=input.source;self.texture=texture
    }

    private init(holding old:Self,source:SurfaceStream.Snapshot) {
        kind=old.kind;texture=old.texture;profile=old.profile;self.source=source
    }

    func carrying(_ kind:PolarSurface,seal:PolarPackedTranslation,gpu:MTLDevice)throws->Self {
        let old=seal.old,held=seal.held
        guard let detail=held.rings.detail,matches(kind,coverage:old,gpu:gpu) else {throw TerrainCascade.Issue.invalid}
        let resource=Self(holding:self,source:detail.surface)
        guard resource.matches(kind,coverage:held,gpu:gpu) else {throw TerrainCascade.Issue.invalid}
        return resource
    }

    func matches(_ kind:PolarSurface,coverage:PolarSurface.Wide,gpu:MTLDevice)->Bool {
        let n=PolarPackedDetailBand.side
        guard kind==self.kind,profile==coverage.nearProfile,let ring=coverage.rings.detail,
              PolarPackedMidBand.admits(ring,span:Double(profile.window)) else {return false}
        return texture.device === gpu && texture.width==n && texture.height==n &&
            texture.pixelFormat == .rgba16Float && PolarBandReuse.matches(source,ring:ring)
    }
}
#endif

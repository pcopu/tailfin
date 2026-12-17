import Foundation
import TailfinCore

/// One bounded replacement for the existing strict dry land photo taps.
/// The existing whole-domain dry mask is a producer assertion, not a
/// classification of the RGB bytes or a grant of source rights.
struct StrictDryOpeningPhoto:Sendable {
    struct PackedGrid:Equatable,Sendable {
        let bits:SIMD4<UInt32>
        init?(grid:SIMD4<Float>,pair:StrictOfflineDryMaterial.Pair) {
            guard pair.origin.count==2,pair.columns==129 || pair.columns==257,
                  grid.x.isFinite,grid.y.isFinite,grid.z.isFinite,grid.z>0,grid.w==Float(pair.columns),
                  grid.x==Float(pair.origin[0]),grid.y==Float(pair.origin[1]),grid.z==Float(pair.spacing)
            else {return nil}
            let span=Double(pair.columns-1)*pair.spacing,packedSpan=grid.z*(grid.w-1)
            let eps=Double(Float.ulpOfOne),error=abs(Double(packedSpan)-span)+4*eps*Double(packedSpan)
            // The existing four-tap mask gate is inset by half a mask texel.
            // Reserve half of that inset for packing and Float reconstruction.
            let inset=span/Double(4*StrictOfflineDryMaterial.dimension)
            guard span.isFinite,span>0,packedSpan.isFinite,
                  abs(Double(grid.x)-pair.origin[0])+error<inset,
                  abs(Double(grid.y)-pair.origin[1])+error<inset else {return nil}
            bits=SIMD4(grid.x.bitPattern,grid.y.bitPattern,grid.z.bitPattern,grid.w.bitPattern)
        }
    }

    struct Identity:Equatable,Sendable {
        let stream:ObjectIdentifier
        let anchor:GeoAnchor
        let generation:UInt64
        let reset:Int
        let grid:PackedGrid
        func admits(_ current:Self,rebased:Bool,transitioning:Bool)->Bool {
            self==current && reset==0 && !rebased && !transitioning
        }
    }

    let identity:Identity
    let pair:StrictOfflineDryMaterial.Pair
    private let rgba:[UInt8]

    static func packed(_ mesh:GroundMesh)->SIMD4<Float> {
        SIMD4(Float(mesh.origin.x),Float(mesh.origin.y),Float(mesh.spacing),Float(mesh.count))
    }

    init?(_ source:SurfaceStream.OpeningRGB,_ dry:StrictOfflineDryMaterial,stream:SurfaceStream,
          anchor:GeoAnchor,snapshot:SurfaceStream.Snapshot) {
        guard StrictDryPhotoFootprint.whollyObserved(dry.mask),
              let actual=StrictOfflineDryMaterial.Pair(anchor:anchor,snapshot:snapshot),actual==dry.pair,
              let grid=PackedGrid(grid:Self.packed(snapshot.mesh),pair:actual),
              let rgba=source.areaRGBA(stream:stream,anchor:anchor,snapshot:snapshot)
        else {return nil}
        identity=Identity(stream:ObjectIdentifier(stream),anchor:anchor,generation:snapshot.generation,reset:0,grid:grid)
        pair=actual;self.rgba=rgba
    }

    func levels()->[PairedPhotographyFootprint.Level]? {PairedPhotographyFootprint.opaqueOpeningChain(rgba)}
}

#if os(macOS)
import Metal

extension StrictDryOpeningPhoto {
    struct Immutable {
        private let staged:Identity
        private let pair:StrictOfflineDryMaterial.Pair
        private let image:MTLTexture
        private let source:MTLTexture
        private let heights:MTLBuffer
        private let mask:MTLTexture

        init?(_ photo:StrictDryOpeningPhoto,dry:StrictOfflineDryMaterial,stream:SurfaceStream,anchor:GeoAnchor,
              surface:SurfaceMetal,mask:MTLTexture,gpu:MTLDevice) {
            let side=SurfaceStream.OpeningRGB.side
            guard dry.pair==photo.pair,photo.identity.stream==ObjectIdentifier(stream),photo.identity.anchor==anchor,
                  photo.identity.generation==surface.snapshot.generation,surface.snapshot.mixedLevels==nil,
                  dry.pair.matchesGrid(anchor:anchor,mesh:surface.snapshot.mesh),
                  surface.color.device === gpu,surface.heights.device === gpu,mask.device === gpu,
                  mask.pixelFormat == .rg8Unorm,mask.width==StrictOfflineDryMaterial.dimension,
                  mask.height==mask.width,mask.mipmapLevelCount==1,let levels=photo.levels() else {return nil}
            let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,
                                                                      width:side,height:side,mipmapped:true)
            descriptor.storageMode = .shared;descriptor.usage = .shaderRead
            let allocation=gpu.heapTextureSizeAndAlign(descriptor:descriptor).size
            guard (546_120...1_048_576).contains(allocation),
                  let texture=gpu.makeTexture(descriptor:descriptor),texture.mipmapLevelCount==levels.count,
                  (546_120...1_048_576).contains(texture.allocatedSize) else {return nil}
            for (index,level) in levels.enumerated() {
                let size=side>>index
                guard level.side==size,level.rgba.count==size*size*4 else {return nil}
                level.rgba.withUnsafeBytes {
                    texture.replace(region:MTLRegionMake2D(0,0,size,size),mipmapLevel:index,
                                    withBytes:$0.baseAddress!,bytesPerRow:size*4)
                }
            }
            staged=photo.identity;pair=photo.pair;image=texture
            source=surface.color;heights=surface.heights;self.mask=mask
        }

        func matched(surface:SurfaceMetal,stream:SurfaceStream,anchor:GeoAnchor,grid:SIMD4<Float>,samples:MTLBuffer,
                     mask:MTLTexture,device:MTLDevice,reset:Int,rebased:Bool,transitioning:Bool)->MTLTexture? {
            guard source === surface.color,heights === surface.heights,heights === samples,self.mask === mask,
                  source.device === device,heights.device === device,mask.device === device,image.device === device,
                  image !== source,image !== mask,image.pixelFormat == .rgba8Unorm_srgb,
                  image.width==SurfaceStream.OpeningRGB.side,image.height==image.width,image.mipmapLevelCount==9,
                  surface.snapshot.mixedLevels==nil,pair.matchesGrid(anchor:anchor,mesh:surface.snapshot.mesh),
                  let words=PackedGrid(grid:grid,pair:pair),
                  staged.admits(.init(stream:ObjectIdentifier(stream),anchor:anchor,
                                      generation:surface.snapshot.generation,reset:reset,grid:words),
                                rebased:rebased,transitioning:transitioning)
            else {return nil}
            return image
        }
    }

    struct Pipelines {
        let base:MTLRenderPipelineState
        let aerial,cloud,cloudAerial:MTLRenderPipelineState?
    }
}
#endif

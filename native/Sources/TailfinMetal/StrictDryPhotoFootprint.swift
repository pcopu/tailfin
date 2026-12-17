import Foundation
import TailfinCore

/// RGB-only mips for one exact sealed all-positive local observation domain.
/// No wet vote, acquisition, source inference, physics, or height changes.
enum StrictDryPhotoFootprint {
    static let textureSlot=29

    static func whollyObserved(_ mask:Data)->Bool {
        let size=StrictOfflineDryMaterial.dimension
        guard mask.count==size*size*2 else {return false}
        return mask.withUnsafeBytes { (bytes:UnsafeRawBufferPointer) in
            for i in stride(from:0,to:bytes.count,by:2) {
                if bytes[i] != 0 || bytes[i+1] != 255 {return false}
            }
            return true
        }
    }

    static func levels(_ dry:StrictOfflineDryMaterial,anchor:GeoAnchor,snapshot:SurfaceStream.Snapshot)
        ->[PairedPhotographyFootprint.Level]? {
        guard snapshot.mixedLevels==nil,whollyObserved(dry.mask),
              let actual=StrictOfflineDryMaterial.Pair(anchor:anchor,snapshot:snapshot),actual==dry.pair
        else {return nil}
        // Every clamped mip sample descends solely from this exact bound
        // RGB raster, including both edges of odd-sized levels. No other
        // material or wet/classification channel consumes these bytes.
        return PairedPhotographyFootprint.levels(side:actual.columns,rgba:snapshot.rgba)
    }

    static func expectedLevels(side:Int)->Int? {
        guard side==129 || side==257 else {return nil}
        return Int.bitWidth-side.leadingZeroBitCount
    }
}

#if os(macOS)
import Metal

extension StrictDryPhotoFootprint {
    struct Immutable {
        let texture:MTLTexture
        private let source:MTLTexture
        private let heights:MTLBuffer

        init?(_ dry:StrictOfflineDryMaterial,anchor:GeoAnchor,surface:SurfaceMetal,gpu:MTLDevice) {
            let count=surface.snapshot.mesh.count
            guard let levels=StrictDryPhotoFootprint.levels(dry,anchor:anchor,snapshot:surface.snapshot),
                  let expected=StrictDryPhotoFootprint.expectedLevels(side:count),levels.count==expected,
                  surface.color.width==count,surface.color.height==count,surface.color.mipmapLevelCount==1,
                  surface.color.pixelFormat == .rgba8Unorm_srgb,
                  surface.color.device === gpu,surface.heights.device === gpu else {return nil}
            let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,
                width:count,height:count,mipmapped:true)
            desc.storageMode = .shared;desc.usage = .shaderRead
            guard let value=gpu.makeTexture(descriptor:desc),value.mipmapLevelCount==expected else {return nil}
            for (index,level) in levels.enumerated() {
                let width=max(count>>index,1)
                guard level.side==width,level.rgba.count==width*width*4 else {return nil}
                level.rgba.withUnsafeBytes {
                    value.replace(region:MTLRegionMake2D(0,0,width,width),mipmapLevel:index,
                        withBytes:$0.baseAddress!,bytesPerRow:width*4)
                }
            }
            texture=value;source=surface.color;heights=surface.heights
        }

        func matched(_ surface:SurfaceMetal,samples:MTLBuffer,device:MTLDevice)->MTLTexture? {
            let count=surface.snapshot.mesh.count
            guard source === surface.color,heights === surface.heights,heights === samples,
                  surface.snapshot.mixedLevels==nil,
                  texture !== source,texture.device === device,
                  texture.pixelFormat == .rgba8Unorm_srgb,texture.width==count,texture.height==count,
                  texture.mipmapLevelCount==StrictDryPhotoFootprint.expectedLevels(side:count) else {return nil}
            return texture
        }
    }
}
#endif

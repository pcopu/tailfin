#if os(macOS)
import ImageIO
import MetalKit
import TailfinCore
import UniformTypeIdentifiers

@MainActor enum AirframePaintMetal {
    struct Draw {
        let start,count:Int
        let decal:Bool
        let texture:MTLTexture
        let sampler:MTLSamplerState
        let emissionMap:MTLTexture
        let emissionSampler:MTLSamplerState
        let optics:AirframeOptics.Binding
        let center:SIMD3<Float>
        /// texture-present and cutoff (negative means opaque).
        let options:SIMD2<Float>
    }

    static func draws(gpu:MTLDevice,model:AirframeMesh?,count:Int)throws -> [Draw] {
        func address(_ gltf:Int)->MTLSamplerAddressMode {
            switch gltf {case 33071: .clampToEdge;case 33648: .mirrorRepeat;default: .repeat}
        }
        let descriptor=MTLSamplerDescriptor()
        descriptor.minFilter = .linear;descriptor.magFilter = .linear
        guard let whiteSampler=gpu.makeSamplerState(descriptor:descriptor) else {throw AirframeMesh.Issue.format}
        let whiteDesc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:1,height:1,mipmapped:false)
        whiteDesc.storageMode = .shared;whiteDesc.usage = .shaderRead
        guard let white=gpu.makeTexture(descriptor:whiteDesc) else {throw AirframeMesh.Issue.limits}
        let pixel:[UInt8]=[255,255,255,255]
        pixel.withUnsafeBytes {white.replace(region:MTLRegionMake2D(0,0,1,1),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:4)}
        guard let model else {
            return [Draw(start:0,count:count,decal:false,texture:white,sampler:whiteSampler,emissionMap:white,
                         emissionSampler:whiteSampler,optics:.inert,center:.zero,options:SIMD2(0,-1))]
        }

        let driver=MTKTextureLoader(device:gpu)
        var totalPixels=0,images=[(MTLTexture,MTLSamplerState)]()
        for paint in model.paints {
            let expected=(paint.mime=="image/png" ? UTType.png : UTType.jpeg).identifier
            guard let source=CGImageSourceCreateWithData(paint.bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
                  let sourceType=CGImageSourceGetType(source),(sourceType as String)==expected,CGImageSourceGetCount(source)==1,
                  let metadata=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any],
                  let width=metadata[kCGImagePropertyPixelWidth as String] as? Int,let height=metadata[kCGImagePropertyPixelHeight as String] as? Int,
                  (1...4096).contains(width),(1...4096).contains(height)
            else {throw AirframeMesh.Issue.format}
            totalPixels+=width*height
            guard totalPixels<=25_165_824 else {throw AirframeMesh.Issue.limits}
            let d=MTLSamplerDescriptor(),s=paint.sampler
            d.magFilter=s.mag==9728 ? .nearest : .linear
            d.minFilter=[9728,9984,9986].contains(s.min) ? .nearest : .linear
            d.mipFilter=[9984,9985].contains(s.min) ? .nearest : [9986,9987].contains(s.min) ? .linear : .notMipmapped
            d.sAddressMode=address(s.wrapS);d.tAddressMode=address(s.wrapT)
            guard let sampler=gpu.makeSamplerState(descriptor:d) else {throw AirframeMesh.Issue.format}
            let tex=try driver.newTexture(data:paint.bytes,options:[.SRGB:true,.origin:MTKTextureLoader.Origin.topLeft.rawValue,
                    .generateMipmaps:d.mipFilter != .notMipmapped])
            guard tex.width==width,tex.height==height else {throw AirframeMesh.Issue.format}
            images.append((tex,sampler))
        }
        return model.surfaces.map { surface in
            let selected=surface.paint.map {images[$0]}
            let emission=surface.optics.emissionMap.map {images[$0]}
            var center=SIMD3<Float>.zero
            if surface.optics.prop != .none && surface.count>0 {
                var lo=model.vertices[surface.start].position,hi=lo
                for i in surface.start..<(surface.start+surface.count) {
                    let p=model.vertices[i].position
                    lo=SIMD3(min(lo.x,p.x),min(lo.y,p.y),min(lo.z,p.z))
                    hi=SIMD3(max(hi.x,p.x),max(hi.y,p.y),max(hi.z,p.z))
                }
                center=(lo+hi)*0.5
            }
            return Draw(start:surface.start,count:surface.count,decal:surface.decal,texture:selected?.0 ?? white,sampler:selected?.1 ?? whiteSampler,
                        emissionMap:emission?.0 ?? white,emissionSampler:emission?.1 ?? whiteSampler,optics:surface.optics,center:center,
                        options:SIMD2(selected == nil ? 0 : 1,surface.decal ? -2 : surface.cutoff ?? -1))
        }
    }
}
#endif

#if os(macOS)
import Metal
import TailfinCore

@MainActor struct AirbusPanesMetal {
    private var atlas=AirbusPanes(),texture:MTLTexture?
    mutating func update(gpu:MTLDevice,elapsed:Double,frame:AirbusPanes.Frame)->MTLTexture? {
        guard let pixels=atlas.update(elapsed:elapsed,frame) else {return texture}
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:AirbusPanes.width,
            height:AirbusPanes.height,mipmapped:false)
        d.storageMode = .shared
        d.usage = .shaderRead
        guard let image=gpu.makeTexture(descriptor:d) else {return texture}
        pixels.withUnsafeBytes {
            image.replace(region:MTLRegionMake2D(0,0,d.width,d.height),mipmapLevel:0,
                          withBytes:$0.baseAddress!,bytesPerRow:d.width*4)
        }
        texture=image
        return image
    }
}
#endif

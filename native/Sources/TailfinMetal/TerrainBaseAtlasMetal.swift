#if os(macOS)
import Metal
import TailfinCore

enum TerrainBaseAtlasMetal {
    static func upload(_ data:Data,device:MTLDevice,fine:Bool=false)throws->MTLTexture {
        let n=fine ? TerrainFineAtlas.side:TerrainBaseAtlas.side
        let levels=fine ? TerrainFineAtlas.levels:TerrainBaseAtlas.levels
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:n,height:n,mipmapped:true)
        descriptor.storageMode = .private
        descriptor.usage = .shaderRead
        guard data.count==n*n*4,
              let staging=data.withUnsafeBytes({device.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)}),
              let texture=device.makeTexture(descriptor:descriptor),texture.mipmapLevelCount==levels,
              let queue=device.makeCommandQueue(),let command=queue.makeCommandBuffer(),let blit=command.makeBlitCommandEncoder()
        else {throw TerrainBaseAtlas.Issue.layout}
        blit.copy(from:staging,sourceOffset:0,sourceBytesPerRow:n*4,sourceBytesPerImage:data.count,
                  sourceSize:MTLSize(width:n,height:n,depth:1),to:texture,destinationSlice:0,destinationLevel:0,
                  destinationOrigin:MTLOrigin(x:0,y:0,z:0))
        blit.generateMipmaps(for:texture)
        blit.endEncoding();command.commit();command.waitUntilCompleted()
        guard command.status == .completed else {throw TerrainBaseAtlas.Issue.layout}
        return texture
    }
}
#endif

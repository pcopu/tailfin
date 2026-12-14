#if os(macOS)
import Metal
import TailfinCore

@MainActor struct AirbusReadoutMetal {
    private var cadence=AirbusReadout(),texture:MTLTexture?
    mutating func update(gpu:MTLDevice,elapsed:Double,state:FlightInstruments,selectedMeters:Double,autopilot:Bool)->MTLTexture? {
        guard cadence.shouldRefresh(elapsed) || texture==nil else {return texture}
        guard let readout=AirbusReadout.values(heading:state.headingDegrees,ias:state.indicatedKnots,
                   selectedMeters:selectedMeters,verticalFeet:state.verticalFeetPerMinute),
              let pixels=AirbusReadout.render(values:readout,autopilot:autopilot) else {return nil}
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:AirbusReadout.width,
            height:AirbusReadout.height,mipmapped:false)
        d.storageMode = .shared
        d.usage = .shaderRead
        guard let image=gpu.makeTexture(descriptor:d) else {return texture}
        pixels.withUnsafeBytes {
            image.replace(region:MTLRegionMake2D(0,0,d.width,d.height),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:d.width*4)
        }
        texture=image
        return image
    }
}
#endif

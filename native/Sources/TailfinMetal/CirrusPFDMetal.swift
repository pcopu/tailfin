#if os(macOS)
import Metal
import TailfinCore

/// Each refresh uploads to an immutable generation, so queued GPU work never reads overwritten bytes.
@MainActor struct CirrusPFDMetal {
    private var schedule=CirrusAvionics()
    private var texture:MTLTexture?
    mutating func update(gpu:MTLDevice,dt:Double,cockpit:Bool,instruments:FlightInstruments)->MTLTexture? {
        let refresh=schedule.update(dt:dt,cockpit:cockpit,roll:instruments.rollDegrees,
            pitch:instruments.pitchDegrees,station:nil,radio:nil)
        guard refresh.pfd || texture==nil else {return texture}
        guard let pixels=CirrusPFD.render(.init(instruments,ocean:false)) else {return nil}
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,
            width:CirrusPFD.width,height:CirrusPFD.height,mipmapped:false)
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let updated=gpu.makeTexture(descriptor:d) else {return texture}
        pixels.withUnsafeBytes { bytes in
            updated.replace(region:MTLRegionMake2D(0,0,d.width,d.height),mipmapLevel:0,
                withBytes:bytes.baseAddress!,bytesPerRow:4*d.width)
        }
        texture=updated
        return updated
    }
}
#endif

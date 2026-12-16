import Foundation
import TailfinCore

/// Off-default, preflighted photo layer for the existing finite paired Lofoten surface.
struct PairedPhotoRaster:Sendable {
    struct Evidence:Decodable,Encodable,Sendable {
        let version,width,height:Int
        let heightSHA256,rgbaSHA256,sourceSHA256,mipSHA256:String
    }
    let evidence:Evidence
    private let pixels:Data
    static let side=2048
    static let mipLevels=12
    static let byteCount=((side*side*4-1)/3)*4
    private static let sourceDigest="8580342fce9ca6e84c1f505224281e44f105f42016913b34bec471686bba122d"
    private static let mipDigest="17c0f4b8a3f64e3b456c6d3897d703ec87258ec1488af1d4caf3489df81c2ed4"
    static let textureSlot=27

    static func open(_ path:URL,for snapshot:SurfaceStream.Snapshot)throws->Self {
        let error=FramedCapture.Issue("The photo raster must be the bounded sRGB mip chain for this exact classified Lofoten pair.")
        guard PairedWaterSunMetal.admits(snapshot) else {throw error}
        let root=path.standardizedFileURL
        guard root.resolvingSymlinksInPath().path==root.path,
              try root.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true else {throw error}
        func read(_ name:String,limit:Int)throws->Data {
            let file=root.appendingPathComponent(name)
            let v=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,let size=v.fileSize,(1...limit).contains(size) else {throw error}
            let handle=try FileHandle(forReadingFrom:file)
            defer {try? handle.close()}
            let data=try handle.read(upToCount:size+1) ?? Data()
            guard data.count==size else {throw error}
            return data
        }
        let description=try read("terrain-photo.json",limit:2048)
        let e=try JSONDecoder().decode(Evidence.self,from:description)
        guard let keys=try JSONSerialization.jsonObject(with:description) as? [String:Any],
              Set(keys.keys)==["version","width","height","heightSHA256","rgbaSHA256","sourceSHA256","mipSHA256"],
              e.version==1,e.width==side,e.height==side,e.sourceSHA256==sourceDigest,
              e.heightSHA256==FramedMotion.heightDigest,e.rgbaSHA256==FramedMotion.rgbaDigest,
              e.mipSHA256==mipDigest else {throw error}
        let bytes=try read("terrain-photo.rgba8",limit:byteCount)
        guard bytes.count==byteCount,LocalDigest.sha256(bytes)==e.mipSHA256,
              bytes.withUnsafeBytes({ (raw:UnsafeRawBufferPointer) in
                  stride(from:3,to:raw.count,by:4).allSatisfy {raw[$0]==255}
              }) else {throw error}
        return Self(evidence:e,pixels:bytes)
    }

    static let shader="""
    #define PAIRED_PHOTO_ARGS ,texture2d<float> pairedPhotoRaster [[texture(27)]]
    float3 samplePairedPhotoRaster(float2 world,float4 terrain,texture2d<float> raster) {
        constexpr sampler picture(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        // Area-centered texels, unlike the (node-centered) geometry alpha mask.
        const float2 uv=(world-terrain.xy)/(terrain.z*(terrain.w-1.f));
        return raster.sample(picture,uv,gradient2d(dfdx(uv),dfdy(uv))).rgb;
    }
    #define RESOLVE_PAIRED_PHOTO(regular,world,grid) samplePairedPhotoRaster(world,grid,pairedPhotoRaster)
    """
    static let disabled="""
    #define PAIRED_PHOTO_ARGS
    #define RESOLVE_PAIRED_PHOTO(regular,world,grid) regular
    """
}

#if os(macOS)
import Metal
extension PairedPhotoRaster {
    func upload(_ gpu:MTLDevice)throws->MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,
            width:Self.side,height:Self.side,mipmapped:true)
        d.storageMode = .shared; d.usage = .shaderRead
        guard let texture=gpu.makeTexture(descriptor:d),texture.mipmapLevelCount==Self.mipLevels else {
            throw SurfaceStream.Issue.invalid
        }
        pixels.withUnsafeBytes { raw in
            var offset=0,side=Self.side
            for level in 0..<Self.mipLevels {
                texture.replace(region:MTLRegionMake2D(0,0,side,side),mipmapLevel:level,
                    withBytes:raw.baseAddress!.advanced(by:offset),bytesPerRow:side*4)
                offset+=side*side*4;side/=2
            }
        }
        return texture
    }
}
#endif

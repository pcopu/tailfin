import Foundation
import TailfinCore

/// Color-only sealed upgrade for the finite real outer ring. Its base water,
/// shoreline flags, photo for wet surfaces, and geometry all stay on the old atlas.
struct SceneryOuterPhoto:Sendable {
    struct Evidence:Codable,Sendable {
        let version,width,height,mipLevels:Int
        let mipSHA256,outerSHA256,baseColorSHA256,sourceSHA256,sclSHA256:String
        let texelAreaOriginMetres:[Double]
        let texelScaleMetres:Double
    }
    static let manifest="b623eae4230c7e4f14e5b9fedbc8d14f9164ad9d51cf1e2ba88e554081f770dd"
    static let mip="376c3c3c8f5c5c03ef466d84d417529e1d568ba942f8e4fa03f28139041e29e1"
    static let bytes=8_388_604,width=1536,height=1024,levels=11
    let pixels:Data
    let evidence:Evidence

    static func open(_ path:URL,ring:SceneryOuterRing)throws->Self {
        let error=FramedCapture.Issue("The sharper exterior photo requires its exact admitted local ring, footprint, and private photo files.")
        let dir=path.standardizedFileURL
        guard dir.path==dir.resolvingSymlinksInPath().path,
              try dir.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true else {throw error}
        func read(_ name:String,_ maxBytes:Int)throws->Data {
            let file=dir.appendingPathComponent(name)
            let v=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,let size=v.fileSize,(1...maxBytes).contains(size) else {throw error}
            let f=try FileHandle(forReadingFrom:file)
            defer {try? f.close()}
            let data=try f.read(upToCount:size+1) ?? Data()
            guard data.count==size else {throw error}
            return data
        }
        let descriptor=try read("terrain-outer-photo.json",4096)
        guard LocalDigest.sha256(descriptor)==manifest else {throw error}
        let m=try JSONDecoder().decode(Evidence.self,from:descriptor)
        guard m.version==1,m.width==width,m.height==height,m.mipLevels==levels,m.mipSHA256==mip,
              m.outerSHA256==ring.evidence.manifestSHA256,m.baseColorSHA256==ring.evidence.atlasColorSHA256,
              m.texelAreaOriginMetres.count==2,Float(m.texelAreaOriginMetres[0])==ring.atlasFootprint.x,
              Float(m.texelAreaOriginMetres[1])==ring.atlasFootprint.y,
              Float(1/(m.texelScaleMetres*Double(width)))==ring.atlasFootprint.z,
              Float(1/(m.texelScaleMetres*Double(height)))==ring.atlasFootprint.w else {throw error}
        let bytes=try read("terrain-outer-photo.rgba8",Self.bytes)
        guard bytes.count==Self.bytes,LocalDigest.sha256(bytes)==m.mipSHA256,
              bytes.withUnsafeBytes({ (p:UnsafeRawBufferPointer) in stride(from:3,to:p.count,by:4).allSatisfy {p[$0]==255} })
        else {throw error}
        return Self(pixels:bytes,evidence:m)
    }
}

#if os(macOS)
import Metal
extension SceneryOuterPhoto {
    func upload(_ gpu:MTLDevice)throws->MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:Self.width,
                                                     height:Self.height,mipmapped:true)
        d.storageMode = .shared;d.usage = .shaderRead
        guard let texture=gpu.makeTexture(descriptor:d),texture.mipmapLevelCount==Self.levels
        else {throw CloudRenderGraph.Issue.layout}
        pixels.withUnsafeBytes { p in
            var offset=0,w=Self.width,h=Self.height
            for level in 0..<Self.levels {
                texture.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:level,
                                withBytes:p.baseAddress!.advanced(by:offset),bytesPerRow:w*4)
                offset+=w*h*4;w=max(1,w/2);h=max(1,h/2)
            }
        }
        return texture
    }
}
#endif

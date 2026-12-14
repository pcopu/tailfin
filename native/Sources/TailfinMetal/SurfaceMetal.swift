#if os(macOS)
import Metal
import TailfinCore

struct SurfaceMetal {
    let snapshot:SurfaceStream.Snapshot
    let heights:MTLBuffer
    let color:MTLTexture
    let buildingVertices:MTLBuffer?
    let admitsOcean:Bool
    init(_ snapshot:SurfaceStream.Snapshot,gpu:MTLDevice)throws {
        self.snapshot=snapshot
        let size=snapshot.mesh.count
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:size,height:size,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        let buffer=snapshot.mesh.heights.withUnsafeBytes {
            gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }
        guard snapshot.rgba.count==size*size*4,let t=gpu.makeTexture(descriptor:d),let buffer
        else {throw SurfaceStream.Issue.invalid}
        snapshot.rgba.withUnsafeBytes { p in
            t.replace(region:MTLRegionMake2D(0,0,size,size),mipmapLevel:0,withBytes:p.baseAddress!,bytesPerRow:size*4)
        }
        let vertices=snapshot.buildings
        if vertices.isEmpty {buildingVertices=nil}
        else {
            guard let b=vertices.withUnsafeBytes({
                gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
            }) else {throw SurfaceStream.Issue.invalid}
            buildingVertices=b
        }
        heights=buffer;color=t;admitsOcean=OceanHorizon.admits(snapshot.mesh)
    }
}
#endif

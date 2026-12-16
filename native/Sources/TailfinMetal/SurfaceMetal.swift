#if os(macOS)
import Metal
import TailfinCore

struct SurfaceMetal {
    let snapshot:SurfaceStream.Snapshot
    let heights:MTLBuffer
    let color:MTLTexture
    let photography:MTLTexture?
    let buildingVertices:MTLBuffer?
    let admitsOcean:Bool
    let classifiedOceanSegments:[UInt16]
    init(_ snapshot:SurfaceStream.Snapshot,gpu:MTLDevice,sourcePhotography:Bool=false)throws {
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
        let photography:MTLTexture?
        if sourcePhotography {
            let p=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,width:size,height:size,mipmapped:true)
            p.storageMode = .shared;p.usage = .shaderRead
            guard let levels=PairedPhotographyFootprint.levels(side:size,rgba:snapshot.rgba),
                  let mip=gpu.makeTexture(descriptor:p),mip.mipmapLevelCount==levels.count
            else {throw SurfaceStream.Issue.invalid}
            for (index,level) in levels.enumerated() {
                level.rgba.withUnsafeBytes { q in
                    mip.replace(region:MTLRegionMake2D(0,0,level.side,level.side),mipmapLevel:index,
                                withBytes:q.baseAddress!,bytesPerRow:level.side*4)
                }
            }
            photography=mip
        } else {photography=nil}
        self=Self(snapshot:snapshot,heights:buffer,color:t,photography:photography,vertices:try Self.uploadBuildings(snapshot,gpu:gpu))
    }

    /// Moving the footprint does not resample or reupload the raster/DEM; the
    /// GPU handles are retained as one pair. Only changed vector placements upload.
    func relocated(_ next:SurfaceStream.Snapshot,gpu:MTLDevice)throws->Self {
        guard next.generation==snapshot.generation,next.mesh.count==snapshot.mesh.count,
              next.mesh.heights==snapshot.mesh.heights,next.rgba==snapshot.rgba else {throw SurfaceStream.Issue.invalid}
        return Self(snapshot:next,heights:heights,color:color,photography:photography,vertices:try Self.uploadBuildings(next,gpu:gpu))
    }

    private init(snapshot:SurfaceStream.Snapshot,heights:MTLBuffer,color:MTLTexture,photography:MTLTexture?,vertices:MTLBuffer?) {
        self.snapshot=snapshot;self.heights=heights;self.color=color;self.photography=photography;buildingVertices=vertices
        admitsOcean=OceanHorizon.admits(snapshot.mesh)
        classifiedOceanSegments=OceanHorizon.classifiedSegments(snapshot.mesh,rgba:snapshot.rgba)
    }

    private static func uploadBuildings(_ snapshot:SurfaceStream.Snapshot,gpu:MTLDevice)throws->MTLBuffer? {
        let vertices=snapshot.buildings
        if vertices.isEmpty {return nil}
        guard let b=vertices.withUnsafeBytes({
            gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }) else {throw SurfaceStream.Issue.invalid}
        return b
    }
}
#endif

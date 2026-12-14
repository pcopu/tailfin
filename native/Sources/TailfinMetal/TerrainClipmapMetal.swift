#if os(macOS)
import Metal
import TailfinCore

struct TerrainClipmapMetal {
    let grid,meta,indices:MTLBuffer
    let count:Int
    init(gpu:MTLDevice)throws {
        let mesh=TerrainClipmap()
        func make<T>(_ array:[T])->MTLBuffer? {
            array.withUnsafeBytes {gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)}
        }
        guard let grid=make(mesh.grid),let meta=make(mesh.meta),let indices=make(mesh.indices) else {throw TerrainCascade.Issue.invalid}
        self.grid=grid;self.meta=meta;self.indices=indices;count=mesh.indices.count
    }
}
#endif

// Staged depth-to-linear pass for the app's native infinite reverse-Z camera.
enum SceneDistanceMetal {
    static let source = """
kernel void tailfinLinearSceneDistance(depth2d<float,access::sample> reversedDepth [[texture(0)]],
                                       texture2d<float,access::write> output [[texture(1)]],
                                       constant float4 &lens [[buffer(0)]],
                                       uint2 i [[thread_position_in_grid]]) {
    if(any(i>=uint2(output.get_width(),output.get_height()))) return;
    constexpr sampler nearest(coord::normalized,address::clamp_to_edge,filter::nearest);
    const float2 uv=(float2(i)+0.5f)/float2(output.get_width(),output.get_height());
    const float d=reversedDepth.sample(nearest,uv,level(0.0f));
    const float2 slope=float2(uv.x*2-1,1-uv.y*2)/lens.xy;
    const float distance=d>0 ? min(lens.w,lens.z/d*sqrt(1+dot(slope,slope))) : lens.w;
    output.write(float4(distance,0,0,0),i);
}
"""
}

#if os(macOS)
import Metal

struct SceneDistanceEncoder {
    private let pipeline:MTLComputePipelineState
    enum Issue:Error {case invalidTexture, pipeline, encoder}
    init(gpu:MTLDevice) throws {
        let library=try gpu.makeLibrary(source:"#include <metal_stdlib>\nusing namespace metal;\n"+SceneDistanceMetal.source,options:nil)
        guard let f=library.makeFunction(name:"tailfinLinearSceneDistance") else { throw Issue.pipeline }
        pipeline=try gpu.makeComputePipelineState(function:f)
    }
    func encode(command:MTLCommandBuffer,depth:MTLTexture,distance:MTLTexture,lens:SIMD2<Float>,
                near:Float=0.08,clip:Float=115000) throws {
        guard depth.pixelFormat == .depth32Float,depth.usage.contains(.shaderRead),
              distance.pixelFormat == .r32Float,distance.usage.contains(.shaderWrite),
              depth.width==distance.width,depth.height==distance.height,depth.sampleCount==1,
              lens.x.isFinite,lens.y.isFinite,lens.x>0,lens.y>0,near.isFinite,near>0,clip.isFinite,clip>0
        else {throw Issue.invalidTexture}
        guard let e=command.makeComputeCommandEncoder() else {throw Issue.encoder}
        var packed=SIMD4(lens.x,lens.y,near,clip)
        e.setComputePipelineState(pipeline)
        e.setTexture(depth,index:0);e.setTexture(distance,index:1)
        e.setBytes(&packed,length:MemoryLayout<SIMD4<Float>>.stride,index:0)
        let x=min(distance.width,pipeline.threadExecutionWidth)
        let y=max(1,min(8,pipeline.maxTotalThreadsPerThreadgroup/x))
        e.dispatchThreads(.init(width:distance.width,height:distance.height,depth:1),threadsPerThreadgroup:.init(width:x,height:y,depth:1))
        e.endEncoding()
    }
}
#endif

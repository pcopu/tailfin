// Bloom arithmetic translated from Three.js r187 BloomNode; see THREE-NOTICE.txt.
enum FlightBloomMetal {
    static let arithmetic = """
inline float3 tailfinBloomBright(float3 rgb, float2 threshold) {
    const float luminance = dot(rgb, float3(0.2126f, 0.7152f, 0.0722f));
    return rgb * smoothstep(threshold.x, threshold.x + threshold.y, luminance);
}
inline float3 tailfinBloomBlend(float3 a, float3 b, float3 c, float3 d, float3 e,
                                float4 weights, float2 final) {
    return (a*weights.x+b*weights.y+c*weights.z+d*weights.w+e*final.x)*final.y;
}
"""
    static let kernels = """
#include <metal_stdlib>
using namespace metal;
\(arithmetic)

kernel void tailfinBloomExtract(texture2d<float,access::sample> source [[texture(0)]],
                                texture2d<float,access::write> dest [[texture(1)]],
                                constant float2 &threshold [[buffer(0)]],
                                uint2 index [[thread_position_in_grid]]) {
    const uint2 size = uint2(dest.get_width(),dest.get_height());
    if (any(index >= size)) return;
    constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
    const float2 uv = (float2(index) + 0.5f) / float2(size);
    dest.write(float4(tailfinBloomBright(source.sample(linear, uv, level(0.0f)).rgb,threshold),1.0f),index);
}

kernel void tailfinBloomBlur(texture2d<float,access::sample> source [[texture(0)]],
                             texture2d<float,access::write> dest [[texture(1)]],
                             constant uint &vertical [[buffer(0)]],
                             constant float *taps [[buffer(1)]],
                             uint2 index [[thread_position_in_grid]]) {
    const uint2 size = uint2(dest.get_width(),dest.get_height());
    if (any(index >= size)) return;
    constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
    const float2 uv = (float2(index) + 0.5f) / float2(size);
    const float2 direction = (vertical != 0 ? float2(0.0f,1.0f) : float2(1.0f,0.0f)) / float2(size);
    float3 sum = source.sample(linear, uv, level(0.0f)).rgb * taps[0];
    for (uint i=0; i<uint(taps[1]); ++i) {
        const float2 offset = direction*taps[2+i*2];
        const float3 lo = source.sample(linear, uv-offset, level(0.0f)).rgb;
        const float3 hi = source.sample(linear, uv+offset, level(0.0f)).rgb;
        sum += (lo+hi)*taps[3+i*2];
    }
    dest.write(float4(sum,1.0f),index);
}

kernel void tailfinBloomCombine(texture2d<float,access::sample> a [[texture(0)]],
                                texture2d<float,access::sample> b [[texture(1)]],
                                texture2d<float,access::sample> c [[texture(2)]],
                                texture2d<float,access::sample> d [[texture(3)]],
                                texture2d<float,access::sample> e [[texture(4)]],
                                texture2d<float,access::write> dest [[texture(5)]],
                                constant float4 &weights [[buffer(0)]],
                                constant float2 &final [[buffer(1)]],
                                uint2 index [[thread_position_in_grid]]) {
    const uint2 size=uint2(dest.get_width(),dest.get_height());
    if (any(index >= size)) return;
    constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
    const float2 uv=(float2(index)+0.5f)/float2(size);
    const float3 sum=tailfinBloomBlend(a.sample(linear,uv,level(0.0f)).rgb,
                                      b.sample(linear,uv,level(0.0f)).rgb,
                                      c.sample(linear,uv,level(0.0f)).rgb,
                                      d.sample(linear,uv,level(0.0f)).rgb,
                                      e.sample(linear,uv,level(0.0f)).rgb, weights, final);
    dest.write(float4(sum,1.0f),index);
}
"""
}

#if os(macOS)
import Metal
import TailfinCore

@MainActor final class FlightBloomEncoder {
    enum Issue: Error {case layout,texture,pipeline,encoder}
    private struct Targets {
        let plan: FlightBloomPlan
        let bright: MTLTexture
        let horizontal, vertical: [MTLTexture]
    }
    struct Encoded {
        let image: MTLTexture
        let mipSizes: [SIMD2<Int>]
    }
    private var targets: Targets?
    private let gpu: MTLDevice
    private let extract, blur, combine: MTLComputePipelineState

    init(gpu: MTLDevice) throws {
        self.gpu = gpu
        let library = try gpu.makeLibrary(source: FlightBloomMetal.kernels, options: nil)
        func kernel(_ name: String) throws -> MTLComputePipelineState {
            guard let function = library.makeFunction(name: name) else {throw Issue.pipeline}
            return try gpu.makeComputePipelineState(function: function)
        }
        extract = try kernel("tailfinBloomExtract")
        blur = try kernel("tailfinBloomBlur")
        combine = try kernel("tailfinBloomCombine")
    }

    private func allocate(width: Int, height: Int) throws -> Targets {
        if let targets, targets.plan.drawable == SIMD2(width,height) {return targets}
        guard let plan = FlightBloomPlan(width: width, height: height) else {throw Issue.layout}
        func image(_ size: SIMD2<Int>, _ label: String) throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float,
                width: size.x, height: size.y, mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.shaderRead,.shaderWrite]
            guard let texture = gpu.makeTexture(descriptor: descriptor) else {throw Issue.texture}
            texture.label = label
            return texture
        }
        let bright = try image(plan.levels[0].size, "Tailfin/Bloom high pass")
        let h = try plan.levels.enumerated().map {try image($0.element.size, "Tailfin/Bloom H\($0.offset)")}
        let v = try plan.levels.enumerated().map {try image($0.element.size, "Tailfin/Bloom V\($0.offset)")}
        let set = Targets(plan: plan, bright: bright, horizontal: h, vertical: v)
        targets = set
        return set
    }
    func encode(command: MTLCommandBuffer, image: MTLTexture, drawable: MTLTexture) throws -> Encoded {
        guard image.width==drawable.width,image.height==drawable.height,image.pixelFormat == .rgba16Float
        else {throw Issue.layout}
        let t = try allocate(width: drawable.width, height: drawable.height)
        func pass(_ state: MTLComputePipelineState, _ sources: [MTLTexture], _ destination: MTLTexture,
                  _ uniforms: (MTLComputeCommandEncoder) -> Void) throws {
            guard let e = command.makeComputeCommandEncoder() else {throw Issue.encoder}
            e.label = destination.label
            e.setComputePipelineState(state)
            for (index, texture) in sources.enumerated() {e.setTexture(texture,index:index)}
            e.setTexture(destination,index:sources.count)
            uniforms(e)
            let side = 8
            e.dispatchThreadgroups(MTLSize(width:(destination.width+side-1)/side,height:(destination.height+side-1)/side,depth:1),
                                   threadsPerThreadgroup:MTLSize(width:side,height:side,depth:1))
            e.endEncoding()
        }
        try pass(extract,[image],t.bright) {e in
            var threshold = SIMD2<Float>(Float(FlightBloomPlan.threshold),Float(FlightBloomPlan.width))
            e.setBytes(&threshold,length:MemoryLayout<SIMD2<Float>>.stride,index:0)
        }
        var input = t.bright
        for (i, level) in t.plan.levels.enumerated() {
            for vertical in [false,true] {
                let output = vertical ? t.vertical[i] : t.horizontal[i]
                try pass(blur,[input],output) {e in
                    var axis:UInt32 = vertical ? 1 : 0
                    e.setBytes(&axis,length:MemoryLayout<UInt32>.stride,index:0)
                    level.taps.withUnsafeBytes {data in
                        e.setBytes(data.baseAddress!,length:data.count,index:1)
                    }
                }
                input = output
            }
        }
        let result = t.horizontal[0]
        try pass(combine,t.vertical,result) {e in
            let factors = FlightBloomPlan.blend
            var weights = SIMD4(factors[0],factors[1],factors[2],factors[3])
            var final = SIMD2(factors[4],Float(FlightBloomPlan.strength))
            e.setBytes(&weights,length:MemoryLayout<SIMD4<Float>>.stride,index:0)
            e.setBytes(&final,length:MemoryLayout<SIMD2<Float>>.stride,index:1)
        }
        return Encoded(image:result,mipSizes:t.vertical.map {SIMD2($0.width,$0.height)})
    }
}
#endif

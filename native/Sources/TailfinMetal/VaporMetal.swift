#if os(macOS)
import Metal
import TailfinCore

@MainActor final class VaporMetal {
    private let pipeline:MTLRenderPipelineState,depth:MTLDepthStencilState,particles:MTLBuffer
    struct Uniforms {var eye,right,up,forward,lens,scroll,velocity,base,top,sun,port,starboard,nearCloud,origin:SIMD4<Float>}
    init(gpu:MTLDevice)throws {
        let seeds=(0..<FlightPrecipitation.shreds).map(FlightPrecipitation.shred)
        guard let particles=seeds.withUnsafeBytes({gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)})
        else {throw CloudRenderGraph.Issue.texture}
        self.particles=particles
        let lib=try gpu.makeLibrary(source:Self.source,options:nil)
        let p=MTLRenderPipelineDescriptor()
        p.vertexFunction=lib.makeFunction(name:"vaporVertex");p.fragmentFunction=lib.makeFunction(name:"vaporFragment")
        let c=p.colorAttachments[0]!
        c.pixelFormat = .rgba16Float;c.isBlendingEnabled=true
        c.sourceRGBBlendFactor = .sourceAlpha;c.destinationRGBBlendFactor = .oneMinusSourceAlpha
        c.sourceAlphaBlendFactor = .one;c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        p.depthAttachmentPixelFormat = .depth32Float
        pipeline=try gpu.makeRenderPipelineState(descriptor:p)
        let d=MTLDepthStencilDescriptor();d.depthCompareFunction = .greaterEqual;d.isDepthWriteEnabled=false
        guard let state=gpu.makeDepthStencilState(descriptor:d) else {throw CloudRenderGraph.Issue.pipeline}
        depth=state
    }
    func encode(_ encoder:MTLRenderCommandEncoder,_ values:Uniforms) {
        guard values.base.w>0 else {return}
        var u=values
        encoder.setRenderPipelineState(pipeline);encoder.setDepthStencilState(depth)
        encoder.setCullMode(.none)
        encoder.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.setVertexBuffer(particles,offset:0,index:1)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:FlightPrecipitation.shreds)
    }
    private static let source="""
    #include <metal_stdlib>
    using namespace metal;
    struct Vapor {float4 eye,right,up,forward,lens,scroll,velocity,base,top,sun,port,starboard,nearCloud,origin;};
    struct Seed {float4 seed,style;};
    struct Wisp {float4 clip [[position]];float2 uv;float dist;float4 seed;float3 world;};
    uint rot(uint x,uint bits) {return (x<<bits)|(x>>(32u-bits));}
    uint vaporHash(int3 p) {
        constexpr uint seed=0xdeadbeefu+12u+13u;
        uint a=seed+uint(p.x),b=seed+uint(p.y),c=seed+uint(p.z);
        c=(c^b)-rot(b,14u);a=(a^c)-rot(c,11u);b=(b^a)-rot(a,25u);
        c=(c^b)-rot(b,16u);a=(a^c)-rot(c,4u);b=(b^a)-rot(a,14u);
        return (c^b)-rot(b,24u);
    }
    float vaporGrad(int3 p,float3 f) {
        const uint h=vaporHash(p)&15u;
        const float a=h<8u ? f.x : f.y,b=h<4u ? f.y : (h==12u || h==14u ? f.x : f.z);
        return ((h&1u)!=0u ? -a : a)+((h&2u)!=0u ? -b : b);
    }
    float vaporNoise(float3 p) {
        const int3 i=int3(floor(p));
        const float3 f=fract(p),a=f*f*f*(f*(f*6.f-15.f)+10.f);
        const float low=mix(mix(vaporGrad(i,f),vaporGrad(i+int3(1,0,0),f-float3(1,0,0)),a.x),
            mix(vaporGrad(i+int3(0,1,0),f-float3(0,1,0)),vaporGrad(i+int3(1,1,0),f-float3(1,1,0)),a.x),a.y);
        const float high=mix(mix(vaporGrad(i+int3(0,0,1),f-float3(0,0,1)),vaporGrad(i+int3(1,0,1),f-float3(1,0,1)),a.x),
            mix(vaporGrad(i+int3(0,1,1),f-float3(0,1,1)),vaporGrad(i+int3(1,1,1),f-float3(1,1,1)),a.x),a.y);
        return mix(low,high,a.z)*.982f;
    }
    vertex Wisp vaporVertex(uint v [[vertex_id]],uint id [[instance_id]],constant Vapor &u [[buffer(0)]],
                            device const Seed *particles [[buffer(1)]]) {
        constexpr float2 uv[6]={float2(0,0),float2(1,0),float2(1,1),float2(0,0),float2(1,1),float2(0,1)};
        constexpr float3 box=float3(64,38,72);
        const Seed seed=particles[id];
        const float3 origin=float3(u.origin.x,0.f,u.origin.y);
        const float3 rel=(fract((seed.seed.xyz*box+u.scroll.xyz*seed.style.y-u.eye.xyz-origin)/box+.5f)-.5f)*box;
        const float speed=max(length(u.velocity.xyz),4.f);
        const float3 vel=u.velocity.xyz/speed,toCam=normalize(-rel+float3(.0001f,.0002f,.0001f));
        const float3 side=normalize(cross(vel,toCam)+float3(.0001f,0,.0001f));
        const float2 p=uv[v]-.5f;
        const float width=mix(2.4f,7.4f,seed.style.x),len=mix(8.5f,21.f,seed.style.x)*clamp(speed/85.f,.7f,1.45f);
        const float3 delta=rel+side*(p.x*width)+vel*(p.y*len);
        return {float4(dot(delta,u.right.xyz)*u.lens.x,dot(delta,u.up.xyz)*u.lens.y,.08f,dot(delta,u.forward.xyz)),uv[v],length(rel),seed.seed,u.eye.xyz+delta};
    }
    fragment half4 vaporFragment(Wisp i [[stage_in]],constant Vapor &u [[buffer(0)]]) {
        const float2 p=(i.uv-.5f)*2.f;
        const float soft=1.f-smoothstep(.04f,1.f,dot(p,p));
        const float a=vaporNoise(float3(i.uv.x*3.6f+i.seed.x*12.f,i.uv.y*2.4f+u.scroll.w*2.2f,i.seed.z*9.f))*.5f+.5f;
        const float b=vaporNoise(float3(i.uv.x*7.8f-i.seed.y*15.f,i.uv.y*5.2f-u.scroll.w*3.4f,i.seed.x*6.f))*.5f+.5f;
        const float shred=smoothstep(.24f,.84f,a*.62f+b*.38f);
        const float nearFade=smoothstep(u.lens.z,u.lens.z+3.8f,i.dist);
        const float farFade=1.f-smoothstep(u.lens.z+12.f,u.lens.z+24.5f,i.dist);
        const float alpha=clamp(soft*shred*nearFade*farFade*u.base.w*.36f,0.f,.38f);
        if(alpha<.008f) discard_fragment();
        const float3 storm=mix(float3(.014f,.024f,.042f),float3(.095f,.132f,.175f),clamp(a*.68f+i.seed.w*.32f,0.f,1.f));
        const float3 day=mix(u.base.xyz*.75f,u.top.xyz*1.08f,a)+u.sun.xyz*(u.sun.w*.18f);
        float3 color=mix(day,storm,u.top.w*.82f);
        if(u.starboard.w>.5f) {
            const float3 p=i.world-u.port.xyz,s=i.world-u.starboard.xyz;
            const float dp=dot(p,p),ds=dot(s,s);
            const float glow=(exp(-.018f*dp)+exp(-.018f*ds))*u.port.w*2.6f;
            const float3 nav=float3(1.f,.16f,.12f)*(exp(-.18f*dp)*.28f)+float3(.12f,1.f,.38f)*(exp(-.18f*ds)*.28f);
            color+=nav*u.nearCloud.x+float3(.88f,.95f,1.f)*glow;
        }
        return half4(half3(color),half(alpha));
    }
    """
}
#endif

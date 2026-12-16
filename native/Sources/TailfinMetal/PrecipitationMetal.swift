#if os(macOS)
import Metal
import TailfinCore

@MainActor final class PrecipitationMetal {
    private let pipeline:MTLRenderPipelineState,depth:MTLDepthStencilState
    private let seeds:MTLBuffer
    struct Uniforms {
        var eye,right,up,forward,lens,scroll,apparent,color,port,starboard,origin:SIMD4<Float>
    }
    init(gpu:MTLDevice)throws {
        // Upload the audited Float32 words so compiler contraction cannot move a
        // near-integer PCG seed across its uint conversion boundary.
        let source=(0..<FlightPrecipitation.streaks).map(FlightPrecipitation.seeds)
        let seedBuffer=source.withUnsafeBytes {
            gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }
        guard let seedBuffer else {throw CloudRenderGraph.Issue.texture}
        seeds=seedBuffer
        let lib=try gpu.makeLibrary(source:Self.source,options:nil)
        let p=MTLRenderPipelineDescriptor()
        p.vertexFunction=lib.makeFunction(name:"exteriorRainVertex");p.fragmentFunction=lib.makeFunction(name:"exteriorRainFragment")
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
        guard values.color.w>0 else {return}
        var u=values
        encoder.setRenderPipelineState(pipeline);encoder.setDepthStencilState(depth)
        encoder.setCullMode(.none)
        encoder.setVertexBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.setVertexBuffer(seeds,offset:0,index:1)
        encoder.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:FlightPrecipitation.streaks)
    }
    private static let source="""
    #include <metal_stdlib>
    using namespace metal;
    struct Rain {float4 eye,right,up,forward,lens,scroll,apparent,color,port,starboard,origin;};
    struct Drop {float4 clip [[position]];float2 uv;float dist,widthRatio;float3 world;};
    vertex Drop exteriorRainVertex(uint v [[vertex_id]],uint instance [[instance_id]],constant Rain &u [[buffer(0)]],
                                  device const float4 *seeds [[buffer(1)]]) {
        constexpr float2 corners[6]={float2(0,0),float2(1,0),float2(1,1),float2(0,0),float2(1,1),float2(0,1)};
        constexpr float3 box=float3(48,24,48);
        const float3 seed=seeds[instance].xyz;
        const float scale=seeds[instance].w;
        const float3 origin=float3(u.origin.x,0.f,u.origin.y);
        const float3 relative=(fract((seed*box+u.scroll.xyz*scale-u.eye.xyz-origin)/box+.5f)-.5f)*box;
        const float dist=length(relative),len=max(length(u.apparent.xyz),2.f);
        const float3 vel=u.apparent.xyz/len,toCamera=normalize(-relative+float3(.0001f,.0002f,.0001f));
        const float3 side=normalize(cross(vel,toCamera)+float3(.00002f,.00003f,.00002f));
        const float streakLen=clamp(len*scale/210.f,.09f,.76f);
        const float width=max(.01f,dist*u.lens.z*1.25f);
        const float2 uv=corners[v],p=uv-.5f;
        const float3 delta=relative+side*(p.x*width)+vel*(p.y*streakLen);
        return {float4(dot(delta,u.right.xyz)*u.lens.x,dot(delta,u.up.xyz)*u.lens.y,.08f,dot(delta,u.forward.xyz)),
                uv,dist,.01f/width,u.eye.xyz+delta};
    }
    fragment half4 exteriorRainFragment(Drop d [[stage_in]],constant Rain &u [[buffer(0)]]) {
        const float axial=pow(smoothstep(0.f,.92f,d.uv.y),1.6f)*(1.f-smoothstep(.92f,1.f,d.uv.y));
        const float radial=smoothstep(0.f,.48f,(.5f-abs(d.uv.x-.5f))*2.f);
        const float nearFade=smoothstep(u.lens.w,u.lens.w+1.2f,d.dist);
        const float farFade=1.f-smoothstep(14.f,22.f,d.dist);
        const float alpha=clamp(axial*radial*nearFade*farFade*pow(d.widthRatio,.65f)*u.color.w*.88f,0.f,.55f);
        if(alpha<.003f) discard_fragment();
        float3 lit=u.color.xyz;
        if(u.port.w>0.f) {
            const float3 p=d.world-u.port.xyz,s=d.world-u.starboard.xyz;
            const float pulse=(exp(-.022f*dot(p,p))+exp(-.022f*dot(s,s)))*u.port.w*1.8f;
            lit+=float3(.84f,.92f,1.f)*pulse+float3(.75f,.85f,1.f)*(u.port.w*u.starboard.w*.28f);
        }
        return half4(half3(lit),half(alpha));
    }
    """
}
#endif

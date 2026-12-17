#if os(macOS)
import Metal
import TailfinCore

/// Shared source-form projection for height-atlas rasterization and receivers.
final class CityShadowMetal {
    struct Params:Sendable {
        var origin:SIMD4<Float>
        var incline,curvedEye:SIMD4<Float>
        init(_ state:CityShadowProjection?=nil,curvedEye:SIMD2<Float>?=nil) {
            origin=state.map {SIMD4(SIMD3<Float>($0.origin),$0.active ? 1:0)} ?? .zero
            incline=state.map {SIMD4(Float($0.incline.x),Float($0.incline.y),0,0)} ?? .zero
            self.curvedEye=curvedEye.map {SIMD4($0.x,$0.y,1,0)} ?? .zero
        }
    }
    let atlas:MTLTexture
    private let depth:MTLTexture
    private let pipeline:MTLRenderPipelineState
    private let test:MTLDepthStencilState
    init(_ gpu:MTLDevice)throws {
        let edge=Int(CityShadowProjection.pixels)
        let color=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r16Float,width:edge,height:edge,mipmapped:false)
        color.storageMode = .private;color.usage=[.renderTarget,.shaderRead]
        let depth=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.depth32Float,width:edge,height:edge,mipmapped:false)
        depth.storageMode = .private;depth.usage = .renderTarget
        let ds=MTLDepthStencilDescriptor();ds.depthCompareFunction = .less;ds.isDepthWriteEnabled=true
        guard let atlas=gpu.makeTexture(descriptor:color),let depthMap=gpu.makeTexture(descriptor:depth),
              let test=gpu.makeDepthStencilState(descriptor:ds) else {throw CloudRenderGraph.Issue.encoder}
        self.atlas=atlas;self.depth=depthMap;self.test=test
        let library=try gpu.makeLibrary(source:"#include <metal_stdlib>\nusing namespace metal;\n"+Self.receiver+Self.caster,options:nil)
        let desc=MTLRenderPipelineDescriptor()
        desc.colorAttachments[0].pixelFormat = .r16Float;desc.depthAttachmentPixelFormat = .depth32Float
        desc.vertexFunction=library.makeFunction(name:"cityShadowVertex");desc.fragmentFunction=library.makeFunction(name:"cityShadowHeight")
        pipeline=try gpu.makeRenderPipelineState(descriptor:desc)
    }
    func encode(command:MTLCommandBuffer,positions:MTLBuffer,count:Int,first:Int=0,params:Params)->Bool {
        let limit=positions.length/MemoryLayout<VectorBuildingMesh.Vertex>.stride
        guard first>=0,first%3==0,first<=limit,count>0,count%3==0,count<=limit-first else {return false}
        let pass=MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture=atlas;pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,0);pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture=depth;pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth=1;pass.depthAttachment.storeAction = .dontCare
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else {return false}
        var data=params
        encoder.setRenderPipelineState(pipeline);encoder.setDepthStencilState(test);encoder.setCullMode(.none)
        encoder.setVertexBuffer(positions,offset:0,index:0)
        encoder.setVertexBytes(&data,length:MemoryLayout<Params>.stride,index:1)
        encoder.drawPrimitives(type:.triangle,vertexStart:first,vertexCount:count)
        encoder.endEncoding();return true
    }
    static let receiver="""

    struct CityShadowParams {float4 origin, incline, curvedEye;};
    float2 cityShadowUV(float3 p,constant CityShadowParams &map) {
        float3 q=p-map.origin.xyz;
        return (q.xz-map.incline.xy*q.y)/12288.f+0.5f;
    }
    float cityShadowAmount(float3 p,constant CityShadowParams &map,texture2d<float> atlas) {
        if(map.origin.w<0.5f) return 1.f;
        constexpr sampler nearest(coord::normalized,address::clamp_to_edge,filter::nearest);
        float2 uv=cityShadowUV(p,map),edge=abs(uv-.5f);
        float valid=1.f-smoothstep(.42f,.495f,max(edge.x,edge.y));
        constexpr float2 offsets[4]={float2(.55f,.19f),float2(-.19f,.55f),float2(-.55f,-.19f),float2(.19f,-.55f)};
        float sum=0.f;
        for (uint i=0;i<4;i++) sum+=smoothstep(4.f,15.f,atlas.sample(nearest,uv+offsets[i]/2048.f,level(0.f)).r-p.y);
        return clamp(1.f-sum*valid*.206f,.15f,1.f);
    }

    """
    private static let caster="""
    struct CityCasterVertex {float4 position,normal,material,site;};
    struct CityCasterPixel {float4 position [[position]];float height;};
    vertex CityCasterPixel cityShadowVertex(uint index [[vertex_id]],
        const device CityCasterVertex *vertices [[buffer(0)]],constant CityShadowParams &map [[buffer(1)]]) {
        float3 p=vertices[index].position.xyz;
        if(map.curvedEye.z>.5f) {
            const float2 d=p.xz-map.curvedEye.xy;
            p.y-=dot(d,d)/(2.f*6371000.f);
        }
        float2 uv=cityShadowUV(p,map);
        return {float4(2.f*uv.x-1.f,1.f-2.f*uv.y,clamp((12000.f-p.y)/21000.f,0.f,.99999f),1.f),p.y};
    }
    fragment half cityShadowHeight(CityCasterPixel p [[stage_in]]) {return half(max(0.f,p.height));}
    """
}
#endif

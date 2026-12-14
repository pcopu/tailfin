#if os(macOS)
import Metal
import TailfinCore

@MainActor final class LightningMetal {
    struct Frame {
        let cell:LightningChannel.Cell
        let flash:FlightThunder.Flash
        let reduced,imc:Bool
        let density:(SIMD3<Double>)->Double
        var intensity:Double {LightningChannel.visual(flash,enabled:true,reduced:reduced).intensity}
        var energy:Double {LightningChannel.visual(flash,enabled:true,reduced:reduced).energy}
    }
    private struct Uniforms {
        var eyeAndIntensity,rightAndLensX,upAndLensY,forwardAndEnergy,center:SIMD4<Float>
    }
    private let gpu:MTLDevice,arcState:MTLRenderPipelineState,blendState:MTLComputePipelineState,indices:MTLBuffer
    private var target,arcs:MTLTexture?
    init(gpu:MTLDevice)throws {
        self.gpu=gpu
        let lib=try gpu.makeLibrary(source:Self.source,options:nil)
        let d=MTLRenderPipelineDescriptor()
        d.vertexFunction=lib.makeFunction(name:"lightningVertex")
        d.fragmentFunction=lib.makeFunction(name:"lightningArc")
        let a=d.colorAttachments[0]!
        a.pixelFormat = .rgba16Float
        a.isBlendingEnabled=true;a.rgbBlendOperation = .max;a.alphaBlendOperation = .max
        a.sourceRGBBlendFactor = .one;a.destinationRGBBlendFactor = .one
        a.sourceAlphaBlendFactor = .one;a.destinationAlphaBlendFactor = .one
        arcState=try gpu.makeRenderPipelineState(descriptor:d)
        guard let f=lib.makeFunction(name:"lightningAfterClouds") else {throw CloudRenderGraph.Issue.pipeline}
        blendState=try gpu.makeComputePipelineState(function:f)
        let idx=(0..<LightningChannel.capacity).flatMap { i -> [UInt16] in
            let j=UInt16(i*4);return [j,j+1,j+2,j+2,j+1,j+3]
        }
        guard let made=idx.withUnsafeBytes({gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)})
        else {throw CloudRenderGraph.Issue.texture}
        indices=made
    }

    func encode(_ command:MTLCommandBuffer,image:MTLTexture,distance:MTLTexture,view:NativeCloudCamera,frame:Frame)throws -> MTLTexture {
        guard frame.intensity>0.0005 else {return image}
        guard image.width==distance.width,image.height==distance.height,
              let size=LightningChannel.size(width:image.width,height:image.height) else {throw CloudRenderGraph.Issue.layout}
        func texture(_ previous:MTLTexture?,_ w:Int,_ h:Int,_ use:MTLTextureUsage)throws -> MTLTexture {
            if let previous,previous.width==w,previous.height==h {return previous}
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:w,height:h,mipmapped:false)
            d.storageMode = .private;d.usage=use
            guard let made=gpu.makeTexture(descriptor:d) else {throw CloudRenderGraph.Issue.texture}
            return made
        }
        let want=frame.energy>0.002 ? size : SIMD2(1,1)
        let arcs=try texture(self.arcs,want.x,want.y,[.renderTarget,.shaderRead])
        let out=try texture(target,image.width,image.height,[.shaderRead,.shaderWrite])
        self.arcs=arcs;target=out
        func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double{a.x*b.x+a.y*b.y+a.z*b.z}
        var vertices:[LightningChannel.Vertex]=[]
        if frame.energy>0.002 {
            vertices=LightningChannel.project(frame.cell,age:frame.flash.age,width:want.x,height:want.y,camera:view.eye,imc:frame.imc,clip:{ p in
                let delta=p-view.eye,z=dot(delta,view.forward)
                guard z>view.near else {return SIMD3(0,0,2)}
                return SIMD3(dot(delta,view.right)*view.lens.x/z,dot(delta,view.up)*view.lens.y/z,view.near/z)
            },sample:frame.density)
        }
        let pass=MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture=arcs
        pass.colorAttachments[0].loadAction = .clear;pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor=MTLClearColor(red:0,green:0,blue:0,alpha:0)
        guard let e=command.makeRenderCommandEncoder(descriptor:pass) else {throw CloudRenderGraph.Issue.encoder}
        if !vertices.isEmpty {
            let buffer=vertices.withUnsafeBytes {gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)}
            guard let buffer else {e.endEncoding();throw CloudRenderGraph.Issue.texture}
            e.setRenderPipelineState(arcState);e.setCullMode(.none)
            e.setVertexBuffer(buffer,offset:0,index:0)
            e.drawIndexedPrimitives(type:.triangle,indexCount:vertices.count/4*6,indexType:.uint16,indexBuffer:indices,indexBufferOffset:0)
        }
        e.endEncoding()
        guard let c=command.makeComputeCommandEncoder() else {throw CloudRenderGraph.Issue.encoder}
        func vec(_ x:SIMD3<Double>,_ w:Double)->SIMD4<Float> {SIMD4(Float(x.x),Float(x.y),Float(x.z),Float(w))}
        var u=Uniforms(eyeAndIntensity:vec(view.eye,frame.intensity),rightAndLensX:vec(view.right,view.lens.x),
            upAndLensY:vec(view.up,view.lens.y),forwardAndEnergy:vec(view.forward,frame.energy),center:vec(frame.cell.center,0))
        c.setComputePipelineState(blendState);c.setBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0)
        for (i,t) in [image,distance,arcs,out].enumerated() {c.setTexture(t,index:i)}
        let x=min(16,blendState.threadExecutionWidth),y=max(1,min(8,blendState.maxTotalThreadsPerThreadgroup/x))
        c.dispatchThreads(.init(width:out.width,height:out.height,depth:1),threadsPerThreadgroup:.init(width:x,height:y,depth:1))
        c.endEncoding()
        return out
    }

    private static let source="""
    #include <metal_stdlib>
    using namespace metal;
    struct ArcVertex {float4 corner,profile;};
    struct ArcVaryings {float4 position [[position]]; float distance; float4 profile;};
    vertex ArcVaryings lightningVertex(uint i [[vertex_id]],constant ArcVertex* vertices [[buffer(0)]]) {
        const ArcVertex v=vertices[i];
        return {float4(v.corner.xy,0.5f,1.f),v.corner.z,v.profile};
    }
    fragment half4 lightningArc(ArcVaryings v [[stage_in]]) {
        float r=length(float2(v.profile.x,max(abs(v.profile.y)-v.profile.z,0.f)));
        float core=exp(r*r*-1.52f)*v.profile.w*11.f;
        float aura=exp(r*-0.36f)*v.profile.w*0.69f;
        return half4(half(core),half(aura),half(v.distance),1.0h);
    }
    struct Flash {float4 eyeAndIntensity,rightAndLensX,upAndLensY,forwardAndEnergy,center;};
    kernel void lightningAfterClouds(texture2d<float,access::read> image [[texture(0)]],
                                    texture2d<float,access::read> range [[texture(1)]],
                                    texture2d<float,access::sample> radiance [[texture(2)]],
                                    texture2d<float,access::write> output [[texture(3)]],
                                    constant Flash &u [[buffer(0)]],uint2 px [[thread_position_in_grid]]) {
        uint2 size=uint2(output.get_width(),output.get_height());
        if(any(px>=size)) return;
        float4 color=image.read(px);
        float sceneDist=range.read(px).r;
        if(sceneDist>124.f && u.eyeAndIntensity.w>0.0005f) {
            constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
            float2 uv=(float2(px)+0.5f)/float2(size);
            float2 ndc=float2(uv.x*2.f-1.f,1.f-2.f*uv.y);
            float3 direction=normalize(u.forwardAndEnergy.xyz+ndc.x*u.rightAndLensX.xyz/u.rightAndLensX.w
                                     +ndc.y*u.upAndLensY.xyz/u.upAndLensY.w);
            float3 delta=u.center.xyz-u.eyeAndIntensity.xyz;
            float d=max(length(delta),1e-5f);
            float angle=max(dot(direction,delta/d),0.f),path=clamp(sceneDist/d,0.f,1.f);
            float haze=pow(angle,7.f)*0.057f+pow(angle,195.f)*0.028f;
            color.rgb+=float3(0.54f,0.54f,1.f)*(haze*u.eyeAndIntensity.w*path);
            if(u.forwardAndEnergy.w>0.002f) {
                float4 arc=radiance.sample(s,uv,level(0.f));
                float visible=smoothstep(arc.b*1000.f-15.f,arc.b*1000.f+15.f,sceneDist);
                float3 spark=float3(0.79f,0.88f,1.f)*arc.r+float3(0.41f,0.48f,1.f)*arc.g;
                color.rgb+=spark*visible*u.forwardAndEnergy.w;
            }
        }
        output.write(color,px);
    }
    """
}
#endif

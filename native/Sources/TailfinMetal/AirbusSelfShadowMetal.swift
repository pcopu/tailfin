#if os(macOS)
import Metal
import TailfinCore

/// Same-command depth target dedicated to admitted opaque A350 exterior draws.
final class AirbusSelfShadowMetal {
    struct Inputs {
        let anchor,right,up,key,bias:SIMD4<Float>
        init(_ p:AirbusSelfShadow) {
            anchor=SIMD4(SIMD3<Float>(p.anchor),Float(p.depthCenter))
            right=SIMD4(SIMD3<Float>(p.right)/Float(AirbusSelfShadow.half),Float(p.lateralCenter.x))
            up=SIMD4(SIMD3<Float>(p.up)/Float(AirbusSelfShadow.half),Float(p.lateralCenter.y))
            key=SIMD4(SIMD3<Float>(p.key)/Float(AirbusSelfShadow.far-AirbusSelfShadow.near),1)
            bias=SIMD4(Float(AirbusSelfShadow.normalBias),Float(AirbusSelfShadow.bias),0,0)
        }
        static let disabled=Inputs(anchor:.zero,right:.zero,up:.zero,key:.zero,bias:.zero)
        private init(anchor:SIMD4<Float>,right:SIMD4<Float>,up:SIMD4<Float>,key:SIMD4<Float>,bias:SIMD4<Float>) {
            self.anchor=anchor;self.right=right;self.up=up;self.key=key;self.bias=bias
        }
    }
    let map:MTLTexture
    private let pipeline:MTLRenderPipelineState,state:MTLDepthStencilState
    init(device:MTLDevice,library:MTLLibrary)throws {
        let size=AirbusSelfShadow.size
        let texture=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.depth32Float,width:size,height:size,mipmapped:false)
        texture.storageMode = .private
        texture.usage = [.renderTarget,.shaderRead]
        let d=MTLDepthStencilDescriptor()
        d.depthCompareFunction = .lessEqual;d.isDepthWriteEnabled=true
        guard let target=device.makeTexture(descriptor:texture),let state=device.makeDepthStencilState(descriptor:d),
              let vertex=library.makeFunction(name:"airbusShadowVertex") else {throw CloudRenderGraph.Issue.pipeline}
        map=target;self.state=state
        let p=MTLRenderPipelineDescriptor()
        p.label="A350 exterior shadow caster";p.vertexFunction=vertex;p.depthAttachmentPixelFormat = .depth32Float
        pipeline=try device.makeRenderPipelineState(descriptor:p)
    }
    func encode(_ command:MTLCommandBuffer,draws:(MTLRenderCommandEncoder)->Void)throws {
        let p=MTLRenderPassDescriptor()
        p.depthAttachment.texture=map;p.depthAttachment.loadAction = .clear;p.depthAttachment.clearDepth=1
        p.depthAttachment.storeAction = .store
        guard let e=command.makeRenderCommandEncoder(descriptor:p) else {throw CloudRenderGraph.Issue.encoder}
        e.label="A350 exterior self-shadow";e.setRenderPipelineState(pipeline);e.setDepthStencilState(state)
        e.setFrontFacing(.counterClockwise)
        draws(e);e.endEncoding()
    }

    // Keep source taps math independently portable; sampling is the actual comparison sampler.
    static let source="""
    #define TAILFIN_AIRBUS_SELF_SHADOW 1
    struct AirbusShadowInputs {float4 anchor,right,up,key,bias;};
    float3 airbusShadowProject(float3 delta,constant AirbusShadowInputs &shadow) {
        return float3(shadow.right.w+dot(delta,shadow.right.xyz),shadow.up.w+dot(delta,shadow.up.xyz),shadow.anchor.w-dot(delta,shadow.key.xyz));
    }
    float2 airbusShadowTap(float2 screen,uint tap) {
        const float phi=fract(52.9829189f*fract(dot(screen,float2(.06711056f,.00583715f))))*6.28318530718f;
        const float theta=float(tap)*2.399963229728653f+phi;
        const float r=sqrt((float(tap)+.5f)*.2f)*(1.6f/2048.f);
        return float2(cos(theta),sin(theta))*r;
    }
    float airbusShadowReceive(float2 pixel,float3 relative,float3 normal,constant AirbusShadowInputs &shadow,depth2d<float> map) {
        if(shadow.key.w<.5f) return 1.f;
        const float3 clip=airbusShadowProject(relative+normal*shadow.bias.x,shadow);
        const float3 uvz=float3(clip.x*.5f+.5f,.5f-clip.y*.5f,clip.z+shadow.bias.y);
        if(any(uvz.xy<0.f) || any(uvz.xy>1.f) || uvz.z>1.f) return 1.f;
        constexpr sampler depthCompare(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::less_equal);
        float total=0.f;
        for(uint i=0;i<5;i++) total+=map.sample_compare(depthCompare,uvz.xy+airbusShadowTap(pixel,i),uvz.z);
        return total*.2f;
    }
    """
}
#endif

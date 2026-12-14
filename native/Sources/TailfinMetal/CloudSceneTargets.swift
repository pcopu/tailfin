#if os(macOS)
import Metal

/// Staged render-target owner for the native cloud flight path. The current
/// app doesn't allocate this unless a future native integration opts in.
@MainActor final class CloudSceneTargets {
    struct Set {
        let scene,depth,distance,composed:MTLTexture
        var width:Int {scene.width}
        var height:Int {scene.height}
        func pass(clear:MTLClearColor)->MTLRenderPassDescriptor {
            let p=MTLRenderPassDescriptor()
            p.colorAttachments[0].texture=scene
            p.colorAttachments[0].clearColor=clear
            p.colorAttachments[0].loadAction = .clear
            p.colorAttachments[0].storeAction = .store
            p.depthAttachment.texture=depth
            p.depthAttachment.clearDepth=0
            p.depthAttachment.loadAction = .clear
            p.depthAttachment.storeAction = .store
            return p
        }
    }
    enum Issue:Error {case texture,unsupportedSize,pipeline,encoder}
    private let gpu:MTLDevice
    private let presentPipeline:MTLRenderPipelineState
    private(set) var allocated:Set?
    init(gpu:MTLDevice,drawableFormat:MTLPixelFormat)throws {
        self.gpu=gpu
        let shader="""
            #include <metal_stdlib>
            using namespace metal;
            struct TailfinPresentVertex { float4 position [[position]]; float2 uv; };
            vertex TailfinPresentVertex tailfinPresentVertex(uint i [[vertex_id]]) {
                float2 p=float2(float((i<<1)&2),float(i&2));
                return {float4(p*float2(2.0f,-2.0f)+float2(-1.0f,1.0f),0,1),p};
            }
            fragment half4 tailfinPresentColor(TailfinPresentVertex v [[stage_in]],
                                               texture2d<half,access::sample> image [[texture(0)]],
                                               constant uint &scaled [[buffer(0)]]) {
                constexpr sampler samplePixels(coord::normalized,address::clamp_to_edge,filter::nearest);
                constexpr sampler interpolate(coord::normalized,address::clamp_to_edge,filter::linear);
                const float3 linear=clamp(float3((scaled != 0 ? image.sample(interpolate,v.uv) : image.sample(samplePixels,v.uv)).rgb),0.0,1.0);
                const float3 display=select(1.055*pow(linear,float3(1.0/2.4))-0.055,12.92*linear,linear<=0.0031308);
                return half4(half3(display),1);
            }
            """
        let lib=try gpu.makeLibrary(source:shader,options:nil)
        guard let v=lib.makeFunction(name:"tailfinPresentVertex"),let f=lib.makeFunction(name:"tailfinPresentColor")
        else {throw Issue.pipeline}
        let d=MTLRenderPipelineDescriptor()
        d.vertexFunction=v;d.fragmentFunction=f;d.colorAttachments[0].pixelFormat=drawableFormat
        presentPipeline=try gpu.makeRenderPipelineState(descriptor:d)
    }
    /// Cap total image storage before touching Metal: 8+4+4+8 bytes per pixel.
    func match(width:Int,height:Int,pixelBudget:Int)throws -> Set {
        guard width>0,height>0,pixelBudget>0,width<=pixelBudget/height else {throw Issue.unsupportedSize}
        if let a=allocated,a.width==width,a.height==height {return a}
        func make(_ format:MTLPixelFormat,_ usage:MTLTextureUsage)throws->MTLTexture {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:width,height:height,mipmapped:false)
            d.storageMode = .private;d.usage=usage
            guard let t=gpu.makeTexture(descriptor:d) else {throw Issue.texture}
            return t
        }
        let a=try Set(scene:make(.rgba16Float,[.renderTarget,.shaderRead]),
                      depth:make(.depth32Float,[.renderTarget,.shaderRead]),
                      distance:make(.r32Float,[.shaderWrite,.shaderRead]),
                      composed:make(.rgba16Float,[.shaderWrite,.shaderRead]))
        allocated=a
        return a
    }
    func encodeDisplay(command:MTLCommandBuffer,image:MTLTexture,drawable:MTLTexture)throws {
        guard image !== drawable else {throw Issue.texture}
        let pass=MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture=drawable;pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let e=command.makeRenderCommandEncoder(descriptor:pass) else {throw Issue.encoder}
        e.setRenderPipelineState(presentPipeline)
        e.setFragmentTexture(image,index:0)
        var scaled:UInt32=(image.width != drawable.width || image.height != drawable.height) ? 1 : 0
        e.setFragmentBytes(&scaled,length:MemoryLayout<UInt32>.stride,index:0)
        e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        e.endEncoding()
    }
}
#endif

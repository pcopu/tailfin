#if os(macOS)
import Metal
import TailfinCore

/// A facade-only copy of the current local raster. Never mutate the terrain
/// texture, provider, or staged snapshot; pending/failed copies draw old materials.
@MainActor
final class CityFacadeReflectionMetal {
    struct Lighting {
        var bounds,sun,sky,horizon:SIMD4<Float>
        init(mesh:GroundMesh,palette:SkyLighting,sunScale:Double,flash:Double) {
            let span=Double(mesh.count-1)*mesh.spacing
            bounds=SIMD4(Float(mesh.origin.x),Float(mesh.origin.y),Float(1/span),Float(mesh.count))
            sun=SIMD4(SIMD3<Float>(palette.sun*sunScale),Float(flash))
            sky=SIMD4(SIMD3<Float>(palette.mid),0)
            horizon=SIMD4(SIMD3<Float>(palette.horizon),0)
        }
    }

    private var source:MTLTexture?
    private var image:MTLTexture?
    private var pending:MTLCommandBuffer?

    func resolved(for next:MTLTexture,on queue:MTLCommandQueue)->MTLTexture? {
        if let source,source === next {
            if let pending {
                switch pending.status {
                case .completed: self.pending=nil
                case .error: self.pending=nil;image=nil
                default:return nil
                }
            }
            return image
        }
        source=next;image=nil;pending=nil
        guard next.pixelFormat == .rgba8Unorm_srgb,next.width==next.height,
              next.width>=9,next.width<=257,next.mipmapLevelCount==1 else {return nil}
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm_srgb,
            width:next.width,height:next.height,mipmapped:true)
        descriptor.storageMode = .private;descriptor.usage = .shaderRead
        guard let texture=queue.device.makeTexture(descriptor:descriptor),
              let command=queue.makeCommandBuffer(),let copy=command.makeBlitCommandEncoder() else {return nil}
        let origin=MTLOrigin(x:0,y:0,z:0)
        copy.copy(from:next,sourceSlice:0,sourceLevel:0,sourceOrigin:origin,
            sourceSize:MTLSize(width:next.width,height:next.height,depth:1),
            to:texture,destinationSlice:0,destinationLevel:0,destinationOrigin:origin)
        copy.generateMipmaps(for:texture)
        copy.endEncoding()
        image=texture;pending=command
        command.commit()
        return nil
    }

    // Project and shade the original source-form street/sky reflection. On a
    // paired local surface, both photo taps read the same local sRGB mip pyramid.
    nonisolated static let source="""
    struct CityFacadeLighting {float4 bounds,sun,sky,horizon;};
    float cityFacadeDetailWeight(float2 uv) {
        float2 centered=abs(uv-.5f)*2.f;
        float edge=mix(max(centered.x,centered.y),length(centered),.5f);
        return 1.f-smoothstep(.72f,.98f,edge);
    }
    float2 cityFacadeTexelUV(float2 uv,float size) {
        return (uv*(size-1.f)+.5f)/size;
    }
    float3 cityFacadeSky(float3 horizon,float3 sky,float bounce,float roof) {
        return mix(horizon,sky,.61f)*bounce*(roof*.36f+.5f);
    }
    float3 cityFacadeReflection(float3 world,float height,float3 view,float3 normal,float3 sunDir,
        float3 sunColor,float3 skyColor,float3 horizon,float3 sky,float3 stone,float3 glass,
        float shadow,float bounce,float roof,float glazing,float facade,float frame,float visibility,
        bool equipment,float4 bounds,texture2d<float> photo,bool rawRoadUV) {
        if(equipment || roof>=1.f || glazing<=0.f) return float3(0.f);
        constexpr sampler linearMip(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        float3 pane=reflect(-view,normal);
        float alignment=max(0.f,dot(pane,sunDir));
        float glint=pow(alignment,156.f)*shadow*1.5f;
        float fringe=pow(1.f-abs(clamp(dot(normal,view),-1.f,1.f)),4.f);
        float2 street=world.xz+pane.xz*clamp(height/max(.12f,-pane.y),3.f,380.f);
        float2 uv=(street-bounds.xy)*bounds.z;
        float blend=cityFacadeDetailWeight(uv);
        float3 streetLight=mix(stone,glass,.68f);
        if(blend>0.f) {
            const float2 roadUV=rawRoadUV ? uv:cityFacadeTexelUV(uv,bounds.w);
            float3 road=photo.sample(linearMip,roadUV,level(1.6f)).rgb;
            streetLight=mix(streetLight,road,blend*.81f);
        }
        float3 urban=streetLight*(sky+sunColor*.27f)*1.41f;
        float3 reflected=mix(urban,mix(horizon,skyColor,max(pane.y,0.f)),
            smoothstep(-.72f,-.03f,pane.y)*.53f+.065f)*(fringe*.38f+.19f)*bounce;
        return (reflected+sunColor*glint)*glazing*(1.f-roof)*(facade*.73f+.58f)*
            mix(.74f,1.f-frame*.82f,visibility);
    }
    float3 cityFacadeRoof(float3 tone,float glazing,float2 world,float4 bounds,texture2d<float> photo) {
        constexpr sampler linearMip(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        float2 uv=(world-bounds.xy)*bounds.z;
        if(any(uv<0.f) || any(uv>1.f)) return tone;
        float2 texel=cityFacadeTexelUV(uv,bounds.w);
        float3 pixels=mix(photo.sample(linearMip,texel,level(0.f)).rgb,
                          photo.sample(linearMip,texel,level(.4f)).rgb,cityFacadeDetailWeight(uv));
        return mix(pixels,tone,mix(.36f,.68f,glazing));
    }
    """
}
#endif

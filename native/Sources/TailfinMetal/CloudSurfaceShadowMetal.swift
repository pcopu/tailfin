// Direct-sun receiver of the original near/far light cache (MIT Tailfin cloud-volume.ts).
enum CloudSurfaceShadowMetal {
    struct Uniforms {var eyeBase,windTop,solarActive,nearPlacement,farPlacement:SIMD4<Float>}
    static func admitsHarborRead(due:Bool,cloudy:Bool,completedPrior:Bool)->Bool {
        !due || !cloudy || completedPrior
    }
    static let source="""
    struct CloudSurfaceShadowUniforms {
        float4 eyeBase, windTop, solarActive, nearPlacement, farPlacement;
    };
    float3 shadowCacheCoordinate(float3 p,float4 place,float top) {
        return float3((p.xz-place.xy)/place.z+.5f,(p.y-place.w)/(top-place.w+280.f));
    }
    float cloudSurfaceSun(float3 surface,constant CloudSurfaceShadowUniforms &u,
                          texture3d<float> nearLight,texture3d<float> farLight) {
        if(u.solarActive.w<.5f || u.solarActive.y<=0.f) return 1.f;
        const float3 pos=surface+float3(u.windTop.x,70.f,u.windTop.y);
        const float lift=max(0.f,u.eyeBase.z-375.f-pos.y);
        const float t=lift/max(u.solarActive.y,.038f);
        const float3 entry=pos+float3(u.solarActive.x*t,lift,u.solarActive.z*t);
        const float2 delta=entry.xz-u.eyeBase.xy-u.windTop.xy;
        const float blend=smoothstep(11500.f*11500.f,18600.f*18600.f,dot(delta,delta));
        const float3 farUV=shadowCacheCoordinate(entry,u.farPlacement,u.windTop.z);
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        float4 visibility=0.f;
        if(blend<1.f) visibility=nearLight.sample(linear,shadowCacheCoordinate(entry,u.nearPlacement,u.windTop.z),level(0.f));
        if(blend>0.f) visibility=mix(visibility,farLight.sample(linear,farUV,level(0.f)),blend);
        const float2 edge=abs(farUV.xy-.5f);
        const float fade=smoothstep(.39f,.49f,max(edge.x,edge.y));
        const float through=dot(visibility.rga,float3(.55f,.34f,.11f));
        return clamp(.24f+.76f*mix(through,1.f,fade),0.f,1.f);
    }
    #define CLOUD_SURFACE_SHADOW_ARGS ,constant CloudSurfaceShadowUniforms &cloudReceiver [[buffer(11)]],texture3d<float> receiverNear [[texture(16)]],texture3d<float> receiverFar [[texture(17)]]
    #define CLOUD_DIRECT_SUN(world) cloudSurfaceSun(world,cloudReceiver,receiverNear,receiverFar)
    """
    static let disabled="""
    #define CLOUD_SURFACE_SHADOW_ARGS
    #define CLOUD_DIRECT_SUN(world) 1.f
    """
}

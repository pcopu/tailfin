// The native local layers are single-level image textures; all five taps
// explicitly share level 0. Do not claim an anisotropic production mip chain.
enum TerrainImageTapsMetal {
    static let source="""
    struct TerrainImageTaps {float3 center;float detail;float2 grad;};
    TerrainImageTaps terrainTaps(float2 uv,float size,texture2d<float> now,texture2d<float> previous,float blend) {
        constexpr sampler sampleImage(coord::normalized,address::clamp_to_edge,filter::linear);
        const float3 w=float3(.2126f,.7152f,.0722f);
        const float2 dx=dfdx(uv)*.84f,dy=dfdy(uv)*.84f;
        const float2 r=clamp(max(abs(dx),abs(dy))*1.15f,1.2f/size,6.f/size);
        const float2 ox=float2(r.x,0.f),oy=float2(0.f,r.y);
        #define TERRAIN_TAP(q) mix(previous.sample(sampleImage,q,level(0.f)).rgb,now.sample(sampleImage,q,level(0.f)).rgb,blend)
        const float3 c=TERRAIN_TAP(uv),n=TERRAIN_TAP(uv-oy),s=TERRAIN_TAP(uv+oy),e=TERRAIN_TAP(uv+ox),west=TERRAIN_TAP(uv-ox);
        #undef TERRAIN_TAP
        const float luma=dot(c,w),avg=dot((n+s+e+west)*.25f,w);
        return {c,clamp((luma-avg)/(luma+.028f)*.61f,-.16f,.24f),float2(dot(e-west,w),dot(s-n,w))};
    }
    """
}

// Native normalized-texel equivalent of the original eight mid-grid probes.
enum TerrainHorizonShadowMetal {
    static let source="""
    float horizonMidSample(float2 uv,float4 bounds,device const float* height) {
        const uint n=uint(bounds.w);
        const float2 q=clamp(uv*bounds.w-.5f,0.f,bounds.w-1.f);
        const uint2 low=uint2(floor(q)), high=min(low+1u,n-1u);
        const float2 w=fract(q);
        return mix(mix(height[low.y*n+low.x],height[low.y*n+high.x],w.x),
                   mix(height[high.y*n+low.x],height[high.y*n+high.x],w.x),w.y);
    }
    float horizonTerrainSun(float2 xz,float3 sun,float4 bounds,float midWeight,device const float* mid) {
        if(midWeight<=0.f || bounds.w<2.f || bounds.z<=0.f) return 1.f;
        const float2 uv=((xz-bounds.xy)*bounds.z*(bounds.w-1.f)+.5f)/bounds.w;
        const float receiver=max(horizonMidSample(uv,bounds,mid),0.f)+5.f;
        constexpr float distances[8]={125.f,260.f,510.f,950.f,1600.f,2600.f,4100.f,6400.f};
        float horizon=-1.f;
        for(uint i=0;i<8;++i) {
            const float d=distances[i];
            const float altitude=horizonMidSample(uv+sun.xz*(bounds.z*d),bounds,mid);
            horizon=max(horizon,(altitude-receiver)/d);
        }
        return mix(1.f,smoothstep(-.055f,.055f,sun.y-horizon),midWeight*.8f);
    }
    #define TERRAIN_HORIZON_ARGS ,device const float* horizonMid [[buffer(12)]]
    #define TERRAIN_DIRECT_SUN(world,dir) horizonTerrainSun(world,dir,rings.mid,ringWeight(world,rings.mid),horizonMid)
    """
    static let disabled="""
    #define TERRAIN_HORIZON_ARGS
    #define TERRAIN_DIRECT_SUN(world,dir) 1.f
    """
}

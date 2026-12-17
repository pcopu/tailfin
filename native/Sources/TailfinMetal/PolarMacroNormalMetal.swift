// Polar scratch positions with original packed X/Z normals. Only the
// signs/slope texture goes to diffuse lighting; height and RGB stay intact.
import TailfinCore

enum PolarMacroNormalMetal {
    static let slots=[21,22,23]
    static func pack(_ rings:TerrainCascade)throws->[[UInt16]] {
        guard let mid=rings.mid,let near=rings.detail else {throw TerrainCascade.Issue.invalid}
        return try [rings.far,mid,near].map(packBand)
    }
    static func packBand(_ band:TerrainCascade.Ring)throws->[UInt16] {
        guard band.mesh.count==PolarSurface.side,band.surface.level.dem==0,
              band.surface.level.color==0,band.surface.buildings.isEmpty,band.opacity==1
        else {throw TerrainCascade.Issue.invalid}
        return try TerrainPackedDEM.pack(band.mesh.heights,size:band.mesh.count,span:band.span)
    }
    static let shader="""
    #define POLAR_NORMAL_ARGS , texture2d<float> polarNormalFar [[texture(21)]], texture2d<float> polarNormalMid [[texture(22)]], texture2d<float> polarNormalNear [[texture(23)]]
    float2 polarPackedSlope(texture2d<float> packed,float2 xz,float4 bounds,float pad) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=clamp((xz-bounds.xy)*bounds.z,pad,1.f-pad);
        const float n=float(packed.get_width());
        const float2 centered=n==1536.f ? uv*(1535.f/1536.f)+(.5f/1536.f):(uv*(n-1.f)+.5f)/n;
        return packed.sample(linear,centered,level(0)).yz;
    }
    float3 polarMacroNormal(float2 slope) {
        return normalize(float3(slope.x,sqrt(max(1.f-dot(slope,slope),.02f)),slope.y));
    }
    """
    static let sunShader="""
    // The same packed red plane supplies receiver and all occluders.
    // Preserve the actual texel centers of the admitted 256² analytic
    // band or the separately opted-in stock-resolution 1024² band.
    float polarPackedTerrainSun(float2 xz,float3 sun,float4 mid,float weight,texture2d<float> height) {
        if(weight<=0.f) return 1.f;
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float n=float(height.get_width());
        const float2 uv=((xz-mid.xy)*mid.z*(n-1.f)+.5f)/n;
        const float receiver=max(height.sample(linear,uv,level(0)).r,0.f)+5.f;
        constexpr float distances[8]={125.f,260.f,510.f,950.f,1600.f,2600.f,4100.f,6400.f};
        float horizon=-1.f;
        for(uint i=0;i<8;++i) {
            const float d=distances[i];
            const float probe=height.sample(linear,uv+(sun.xz*mid.z)*d,level(0)).r;
            horizon=max(horizon,(probe-receiver)/d);
        }
        return mix(1.f,smoothstep(-.055f,.055f,sun.y-horizon),weight*.8f);
    }
    """
}

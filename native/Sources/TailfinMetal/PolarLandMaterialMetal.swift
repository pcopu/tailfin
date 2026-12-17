// Scoped source material inputs for the complete analytic Antarctic tuple.
// The browser's wider/mipped imagery remains a distinct acceptance gate.
enum PolarLandMaterialMetal {
    static let slot=13
    static let disabled="#define POLAR_LAND_ARGS"
    static let shader="""
    #define TAILFIN_POLAR_LAND_MATERIAL 1
    #define POLAR_LAND_ARGS , constant TerrainBiomeUniform &polarLandSky [[buffer(13)]]
    struct PolarLandInput {float3 photo;float2 gradient;};
    PolarLandInput polarLandInput(TerrainImageTaps far,TerrainImageTaps mid,TerrainImageTaps near,
                                  float3 w,float distance) {
        const float a=1.f-smoothstep(42000.f,115000.f,distance);
        const float b=1.f-smoothstep(24000.f,78000.f,distance);
        const float c=1.f-smoothstep(16000.f,48000.f,distance);
        const float3 farSharp=far.center*(1.f+far.detail*a*.6f);
        const float3 midSharp=mid.center*(1.f+mid.detail*b*.9f);
        const float3 nearSharp=near.center*(1.f+near.detail*c);
        const float2 farMidSlope=mix(far.grad*.65f*w.x,mid.grad*.82f,w.y);
        const float gradWeight=clamp(max(w.z,max(w.y,.45f*w.x)),0.f,1.f);
        return {mix(mix(farSharp,midSharp,w.y),nearSharp,w.z),
                clamp(mix(farMidSlope,near.grad,w.z)*gradWeight,-.26f,.26f)};
    }
    float polarLandHeight(texture2d<float> packed,float2 uv) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float n=float(packed.get_width());
        const float2 centered=n==1536.f ? uv*(1535.f/1536.f)+(.5f/1536.f):(uv*(n-1.f)+.5f)/n;
        return packed.sample(linear,centered,level(0)).r;
    }
    """
}

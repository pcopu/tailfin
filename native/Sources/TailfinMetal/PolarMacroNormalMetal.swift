// Polar scratch positions with original packed X/Z normals. Only the
// signs/slope texture goes to diffuse lighting; height and RGB stay intact.
import TailfinCore

enum PolarMacroNormalMetal {
    static let slots=[21,22,23]
    static func pack(_ rings:TerrainCascade)throws->[[UInt16]] {
        guard let mid=rings.mid,let near=rings.detail else {throw TerrainCascade.Issue.invalid}
        return try [rings.far,mid,near].map { band in
            guard band.mesh.count==PolarSurface.side,band.surface.level.dem==0,
                  band.surface.level.color==0,band.surface.buildings.isEmpty,band.opacity==1
            else {throw TerrainCascade.Issue.invalid}
            return try TerrainPackedDEM.pack(band.mesh.heights,size:band.mesh.count,span:band.span)
        }
    }
    static let shader="""
    #define POLAR_NORMAL_ARGS , texture2d<float> polarNormalFar [[texture(21)]], texture2d<float> polarNormalMid [[texture(22)]], texture2d<float> polarNormalNear [[texture(23)]]
    float2 polarPackedSlope(texture2d<float> packed,float2 xz,float4 bounds,float pad) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=clamp((xz-bounds.xy)*bounds.z,pad,1.f-pad);
        const float n=float(packed.get_width());
        return packed.sample(linear,(uv*(n-1.f)+.5f)/n,level(0)).yz;
    }
    float3 polarMacroNormal(float2 slope) {
        return normalize(float3(slope.x,sqrt(max(1.f-dot(slope,slope),.02f)),slope.y));
    }
    """
}

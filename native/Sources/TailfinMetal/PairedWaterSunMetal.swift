import TailfinCore

// Exact finite-pair diagnostic sunlight receiver; not the stock mid atlas.
// Eight in-bounds probes on the current, continuously triangulated surface.
enum PairedWaterSunMetal {
    // No coarse, substitute or unclassified receiver in this A/B contract.
    static func admits(_ snapshot:SurfaceStream.Snapshot)->Bool {
        let mesh=snapshot.mesh
        guard mesh.count==257,mesh.spacing==85.9375,
              mesh.origin==SIMD2(-11000,-11000),snapshot.level.dem==11,snapshot.level.color==11 else {return false}
        let proof=FlightCapture.Surface(snapshot)
        return proof.heightSHA256==FramedMotion.heightDigest && proof.rgbaSHA256==FramedMotion.rgbaDigest
    }

    static let source="""
    float pairedWetHeight(float2 xz,float4 grid,device const float* elevations) {
        const float2 st=clamp((xz-grid.xy)/grid.z,0.f,grid.w-1.f);
        const float2 base=min(floor(st),grid.w-2.f),f=st-base;
        const uint n=uint(grid.w),i=uint(base.y)*n+uint(base.x);
        const float a=elevations[i],b=elevations[i+1],c=elevations[i+n],d=elevations[i+n+1];
        return f.y<=f.x ? a+(b-a)*f.x+(d-b)*f.y : a+(d-c)*f.x+(c-a)*f.y;
    }
    float pairedWetTerrainSun(float2 xz,float3 sun,float4 grid,device const float* elevations) {
        const float receiver=max(pairedWetHeight(xz,grid,elevations),0.f)+5.f;
        const float2 low=grid.xy,high=low+grid.z*(grid.w-1.f);
        constexpr float distances[8]={125.f,260.f,510.f,950.f,1600.f,2600.f,4100.f,6400.f};
        float horizon=-1.f;
        for(uint i=0;i<8;++i) {
            const float d=distances[i];
            const float2 at=xz+sun.xz*d;
            if(at.x>=low.x && at.x<=high.x && at.y>=low.y && at.y<=high.y)
                horizon=max(horizon,(pairedWetHeight(at,grid,elevations)-receiver)/d);
        }
        return mix(1.f,smoothstep(-.055f,.055f,sun.y-horizon),.8f);
    }
    #define TAILFIN_PAIRED_WATER_TERRAIN_SUN 1
    #define PAIRED_WATER_SUN_ARGS ,device const float* pairedWetElevations [[buffer(18)]]
    """
    static let disabled="#define PAIRED_WATER_SUN_ARGS\n"
}

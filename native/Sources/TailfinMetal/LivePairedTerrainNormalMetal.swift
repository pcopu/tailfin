// Live finite local pairs share the fixed diagnostic's original normal rule.
// Evaluate that rule *after* blending the same raw aligned DEM as the mesh.
enum LivePairedTerrainNormalMetal {
    enum Admission:Equatable {case inactive,bind,refuse}
    static let previousSlot=20, currentSlot=19
    static func admitsLaunch(hdr:Bool,originalClouds:Bool,localPair:Bool,otherTerrainShader:Bool)->Bool {
        hdr && originalClouds && localPair && !otherTerrainShader
    }
    static func admission(hdr:Bool,paired:Bool,visibleLand:Bool,blending:Bool,previousAligned:Bool)->Admission {
        if !hdr || !visibleLand {return .inactive}
        return paired && (!blending || previousAligned) ? .bind : .refuse
    }
    // Clamp each finite-difference endpoint before either field is sampled.
    // Interpolation is affine in the heights, so mixing those samples is
    // equivalent to sampling the terrain's blended vertex heights first.
    static let shader="""
    float livePairedHeight(float2 xz,float4 grid,device const float* current,
                           device const float* previous,float fraction) {
        if(fraction>=1.f) return pairedNormalHeight(xz,grid,current);
        if(fraction<=0.f) return pairedNormalHeight(xz,grid,previous);
        return mix(pairedNormalHeight(xz,grid,previous),pairedNormalHeight(xz,grid,current),fraction);
    }
    float3 livePairedMacroNormal(float2 xz,float4 grid,device const float* current,
                                device const float* previous,float fraction) {
        const float2 lo=max(xz-grid.z,grid.xy),hi=min(xz+grid.z,grid.xy+grid.z*(grid.w-1.f));
        const float nx=(livePairedHeight(float2(lo.x,xz.y),grid,current,previous,fraction)
                       -livePairedHeight(float2(hi.x,xz.y),grid,current,previous,fraction))/max(grid.z,hi.x-lo.x);
        const float nz=(livePairedHeight(float2(xz.x,lo.y),grid,current,previous,fraction)
                       -livePairedHeight(float2(xz.x,hi.y),grid,current,previous,fraction))/max(grid.z,hi.y-lo.y);
        const float3 n=normalize(float3(nx,1.f,nz));
        return normalize(float3(n.x,sqrt(max(1.f-n.x*n.x-n.z*n.z,.02f)),n.z));
    }
    #undef PAIRED_TERRAIN_NORMAL_ARGS
    #define TAILFIN_LIVE_PAIRED_TERRAIN_NORMALS 1
    #define PAIRED_TERRAIN_NORMAL_ARGS ,device const float* pairedNormalElevations [[buffer(19)]],device const float* previousPairedNormalElevations [[buffer(20)]]
    """
}

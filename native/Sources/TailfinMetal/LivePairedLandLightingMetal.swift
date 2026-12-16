// The source land-material transport already used for a frozen diagnostic
// now consumes the same admitted aligned DEM/imagery pair as a live motion.
enum LivePairedLandLightingMetal {
    static func admitsLaunch(pairedNormals:Bool,classifiedPair:Bool,originalOcean:Bool)->Bool {
        pairedNormals && classifiedPair && originalOcean
    }
    static let shader="""
    float livePairedTerrainSun(float2 xz,float3 sun,float4 grid,device const float* current,
                              device const float* previous,float fraction) {
        const float receiver=max(livePairedHeight(xz,grid,current,previous,fraction),0.f)+5.f;
        const float2 low=grid.xy,high=low+grid.z*(grid.w-1.f);
        constexpr float distances[8]={125.f,260.f,510.f,950.f,1600.f,2600.f,4100.f,6400.f};
        float horizon=-1.f;
        for(uint i=0;i<8;++i) {
            const float distance=distances[i];
            const float2 at=xz+sun.xz*distance;
            if(at.x>=low.x && at.x<=high.x && at.y>=low.y && at.y<=high.y)
                horizon=max(horizon,(livePairedHeight(at,grid,current,previous,fraction)-receiver)/distance);
        }
        return mix(1.f,smoothstep(-.055f,.055f,sun.y-horizon),.8f);
    }
    float livePairedLandWeight(float height,bool previousDry,bool currentDry,float transition) {
        // No rendered terrain enhancement through an ambiguous low shore.
        // If a replacement crosses the wet criterion, use the same terrain
        // transition to withdraw/introduce elevated diffuse lighting.
        return smoothstep(38.f,90.f,height)*mix(float(previousDry),float(currentDry),transition);
    }
    """
}

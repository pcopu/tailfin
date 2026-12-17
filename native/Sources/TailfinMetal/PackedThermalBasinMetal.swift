// Source-order receiver for the original MIT Midway Basin surface.
enum PackedThermalBasinMetal {
    static let source="""
    #define TAILFIN_DIRECTOR_PACKED_THERMAL 1
    // Blend the resolved land/water/night color before aerial perspective.
    float3 resolvedThermalBasin(float3 resolved,float3 photo,float3 world,float3 eye,float sunY,
                                float transmission,float footprint,float elapsed,constant TerrainBiomeUniform& u) {
        if(u.thermal.w<.5f || footprint>=17.f) return resolved;
        const float2 local=world.xz-u.thermal.xy;
        if(dot(local,local)>=78400.f) return resolved;
        const float3 delta=eye-world,view=delta/max(length(delta),.001f);
        const float3 light=u.sky.xyz*.41f+u.sun.xyz*max(sunY,0.f)*transmission;
        return thermalBasin(local,photo,resolved,view,light,footprint,elapsed,u.thermal.z);
    }
    """
}

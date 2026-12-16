// Original Tailfin carries the ocean origin across chart relocations.
// Native paired terrain also scales Mercator metres, so invert its same
// admitted provider-to-view basis for *only* the water phase coordinates.
import TailfinCore

enum LiveOceanPhaseMetal {
    static func admits(hdr:Bool,paired:Bool,rebased:Bool,localOcean:Bool,apron:Bool)->Bool {
        hdr && paired && rebased && localOcean && !apron
    }
    static func uniforms(_ basis:TerrainRenderBasis?)->SIMD4<Float> {
        guard let basis,basis.scale.isFinite,basis.scale>0 else {return SIMD4(0,0,1,0)}
        let offset=SIMD2<Float>(basis.origin),scale=Float(1/basis.scale)
        guard offset.x.isFinite,offset.y.isFinite,scale.isFinite,scale>0 else {return SIMD4(0,0,1,0)}
        return SIMD4(offset.x,offset.y,scale,1)
    }
    static let shader="""
    #define TAILFIN_LIVE_OCEAN_PHASE 1
    float3 liveOceanReceiver(float2 xz,float footprint,float4 chart) {
        if(chart.w<.5f) return float3(xz.x,xz.y,footprint);
        const float2 source=xz*chart.z+chart.xy;
        return float3(source.x,source.y,max(.001f,footprint*chart.z));
    }
    """
}

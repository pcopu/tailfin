// Three.js r187 indirect material equations. See native/THREE-NOTICE.txt.
enum AircraftIBLMetal {
    static let enabled="""
    #define TAILFIN_AIRCRAFT_IBL 1
    #define TAILFIN_AIRCRAFT_ENV ,texturecube<float> aircraftEnv [[texture(5)]],texture2d<float> aircraftDFG [[texture(6)]]
    struct AirframeScatter {float3 single,multi;};
    AirframeScatter aircraftScatter(float3 f0,float2 fab) {
        const float missing=1.f-fab.x-fab.y;
        const float3 single=f0*fab.x+fab.y;
        const float3 avg=f0+(1.f-f0)*.047619f;
        return {single,single*avg/(1.f-missing*avg)*missing};
    }
    float3 aircraftIbl(float3 n,float3 v,float3 base,float rough,float metal,float ao,float f0,float intensity,
                       texturecube<float> sky,texture2d<float> lut) {
        constexpr sampler cubeSampler(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        constexpr sampler dfgSampler(coord::normalized,address::clamp_to_edge,filter::linear);
        const float nv=clamp(dot(n,v),0.f,1.f);
        const float2 fab=lut.sample(dfgSampler,float2(rough,nv),level(0.f)).rg;
        const AirframeScatter d=aircraftScatter(float3(f0),fab),m=aircraftScatter(base,fab);
        const float3 singleScatter=mix(d.single,m.single,metal),multi=mix(d.multi,m.multi,metal);
        const float r2=rough*rough;
        const float3 ray=normalize(mix(reflect(-v,n),n,r2*r2));
        const float lod=5.f*(1.f-(1.f-rough)*(1.f-rough));
        // The environment's irradiance path multiplies by pi; the physical
        // shader divides by pi, leaving this normalized roughest-level sample.
        const float3 irradiance=sky.sample(cubeSampler,n,level(5.f)).rgb*intensity;
        const float3 radiance=sky.sample(cubeSampler,ray,level(lod)).rgb*intensity;
        const float specAO=clamp(pow(nv+ao,exp2(-16.f*rough-1.f))+ao-1.f,0.f,1.f);
        return (radiance*singleScatter+multi*irradiance)*specAO
             + base*(1.f-metal)*(1.f-d.single-d.multi)*irradiance*ao;
    }
    """
    static let disabled="#define TAILFIN_AIRCRAFT_ENV\n"
}

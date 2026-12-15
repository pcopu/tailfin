// Three.js r187 indirect material equations. See native/THREE-NOTICE.txt.
enum AircraftIBLMetal {
    static let enabled="""
    #define TAILFIN_AIRCRAFT_IBL 1
    #define TAILFIN_AIRCRAFT_ENV ,texturecube<float> aircraftEnv [[texture(5)]],texture2d<float> aircraftDFG [[texture(6)]]
    struct AirframeScatter {float3 single,multi;};
    AirframeScatter aircraftScatter(float3 f0,float2 fab,float f90) {
        const float missing=1.f-fab.x-fab.y;
        const float3 single=f0*fab.x+f90*fab.y;
        const float3 avg=f0+(1.f-f0)*.047619f;
        return {single,single*avg/(1.f-missing*avg)*missing};
    }
    float3 aircraftIbl(float3 n,float3 v,float3 base,float rough,float metal,float ao,float f0,float intensity,
                       texturecube<float> sky,texture2d<float> lut,float f90=1.f,float sheenRetention=1.f) {
        constexpr sampler cubeSampler(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        constexpr sampler dfgSampler(coord::normalized,address::clamp_to_edge,filter::linear);
        const float nv=clamp(dot(n,v),0.f,1.f);
        const float2 fab=lut.sample(dfgSampler,float2(rough,nv),level(0.f)).rg;
        const AirframeScatter d=aircraftScatter(float3(f0),fab,f90),m=aircraftScatter(base,fab,f90);
        const float3 singleScatter=mix(d.single,m.single,metal),multi=mix(d.multi,m.multi,metal);
        const float r2=rough*rough;
        const float3 ray=normalize(mix(reflect(-v,n),n,r2*r2));
        const float lod=5.f*(1.f-(1.f-rough)*(1.f-rough));
        // The environment's irradiance path multiplies by pi; the physical
        // shader divides by pi, leaving this normalized roughest-level sample.
        const float3 irradiance=sky.sample(cubeSampler,n,level(5.f)).rgb*intensity;
        const float3 radiance=sky.sample(cubeSampler,ray,level(lod)).rgb*intensity;
        const float specAO=clamp(pow(nv+ao,exp2(-16.f*rough-1.f))+ao-1.f,0.f,1.f);
        return ((radiance*singleScatter+multi*irradiance)*specAO
             + base*(1.f-metal)*(1.f-d.single-d.multi)*irradiance*ao)*sheenRetention;
    }
    float3 cabinAtlasSRGB(float3 x) {
        return select(pow(x*.9478672986f+.0521327014f,float3(2.4f)),x*.0773993808f,x<.04045f);
    }
    float cabinSheenAlbedo(float n,float r) {
        const float r2=r*r,ri=1.f/(r+.1f);
        return clamp(exp((-1.9362f+r*1.0678f+r2*.4573f-ri*.8469f)*clamp(n,0.f,1.f)
                       -.6014f+r*.5538f-r2*.4670f-ri*.1255f),0.f,1.f);
    }
    struct CabinSheen {float3 added;float diffuseKeep,iblKeep;};
    CabinSheen cabinAtlasSheen(float3 n,float3 v,float3 l,float3 key,float3 pigment,float ao,
                              float intensity,texturecube<float> sky) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        constexpr float r=.48f;
        const float nv=clamp(dot(n,v),0.f,1.f),nl=clamp(dot(n,l),0.f,1.f);
        const float3 hv=l+v,h=dot(hv,hv)>1e-12f ? normalize(hv):n;
        const float nh=clamp(dot(n,h),0.f,1.f),inv=1.f/(r*r);
        const float d=(2.f+inv)*pow(max(1.f-nh*nh,.0078125f),inv*.5f)/6.28318530718f;
        const float vis=min(1.f,1.f/max(4.f*(nl+nv-nl*nv),1e-12f));
        const float av=cabinSheenAlbedo(nv,r),al=cabinSheenAlbedo(nl,r),peak=max(pigment.r,max(pigment.g,pigment.b));
        const float3 irradiance=sky.sample(linear,n,level(5.f)).rgb*intensity;
        return {pigment*(key*(nl*d*vis)+irradiance*(av*ao)),1.f-peak*max(av,al),1.f-peak*av};
    }
    float aircraftCoatFresnel(float c) {
        const float f=exp2((-5.55473f*c-6.98316f)*c);
        return .04f*(1.f-f)+f;
    }
    float3 aircraftClearcoat(float3 outgoing,float3 n,float3 v,float3 l,float3 lightColor,
                            float rough,float amount,float ao,float intensity,texturecube<float> sky,texture2d<float> lut) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        const float nv=clamp(dot(n,v),0.f,1.f),nl=clamp(dot(n,l),0.f,1.f);
        const float3 hv=v+l,h=dot(hv,hv)>1e-12f ? normalize(hv):n;
        const float nh=clamp(dot(n,h),0.f,1.f),vh=clamp(dot(v,h),0.f,1.f);
        const float r=max(.045f,rough),r2=r*r,a2=r2*r2;
        const float denom=1.f-nh*nh*(1.f-a2),D=a2/(3.14159265359f*denom*denom);
        const float g=nl*sqrt(a2+(1.f-a2)*nv*nv)+nv*sqrt(a2+(1.f-a2)*nl*nl);
        const float3 direct=lightColor*(nl*aircraftCoatFresnel(vh)*D*.5f/max(1e-6f,g));
        const float f=rough*rough;
        const float3 bent=mix(reflect(-v,n),n,f*f);
        const float3 ray=dot(bent,bent)>1e-12f ? normalize(bent):n;
        const float lod=5.f*(1.f-(1.f-rough)*(1.f-rough));
        const float2 fab=lut.sample(linear,float2(rough,nv),level(0.f)).rg;
        const float3 indirect=sky.sample(linear,ray,level(lod)).rgb*(intensity*ao*(.04f*fab.x+fab.y));
        return outgoing*(1.f-amount*aircraftCoatFresnel(nv))+(direct+indirect)*amount;
    }
    """
    static let disabled="#define TAILFIN_AIRCRAFT_ENV\n"
}

#if os(macOS)
enum VectorFacadeMetal {
    // Original local facade/window terms. The optional HDR path reads a bounded
    // admitted photo and source-form lighting; late aerial perspective remains shared.
    static let code="""
    #ifdef TAILFIN_COVERED_CITY_LIGHT
    struct CoveredCityLight {float4 sun,sky,horizon,flash,thermal;};
    float3 cityCoveredIrradiance(float3 face,float roof,float bounce,float direct,constant CoveredCityLight &sourceLight) {
        const float3 sky=mix(sourceLight.horizon.xyz,sourceLight.sky.xyz,.61f)*bounce*(roof*.36f+.5f);
        return face*(sky+sourceLight.sun.xyz*direct);
    }
    float3 cityCoveredFlash(float3 face,constant CoveredCityLight &sourceLight) {
        return face*sourceLight.flash.w*.34f;
    }
    #endif
    #ifdef TAILFIN_COVERED_CITY_ROOF
    struct CoveredCityRoof {float4 mid,detail;};
    float cityRoofDetailWeight(float2 uv) {
        const float2 centered=abs(uv-.5f)*2.f;
        const float edge=mix(max(centered.x,centered.y),length(centered),.5f);
        return 1.f-smoothstep(.72f,.98f,edge);
    }
    float3 cityCoveredRoofPhoto(float3 roofTone,float glazing,float2 world,
        constant CoveredCityRoof &bounds,texture2d<float> midPhoto,texture2d<float> detailPhoto) {
        constexpr sampler cityRoofColor(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        const float2 midUV=(world-bounds.mid.xy)*bounds.mid.z;
        const float2 nearUV=(world-bounds.detail.xy)*bounds.detail.z;
        const float3 photo=mix(midPhoto.sample(cityRoofColor,midUV,level(0.f)).rgb,
            detailPhoto.sample(cityRoofColor,nearUV,level(.4f)).rgb,cityRoofDetailWeight(nearUV));
        return mix(photo,roofTone,mix(.36f,.68f,glazing));
    }
    #endif
    float city_hash(float2 p) {
        float2 wrapped=p-floor(p/512.f)*512.f;
        float3 q=fract(wrapped.xyx*.1031f);
        q+=dot(q,q.yzx+33.33f);
        return fract((q.x+q.y)*q.z);
    }
    float city_noise(float2 p) {
        float2 i=floor(p),f=fract(p),u=f*f*f*(f*(f*6.f-15.f)+10.f);
        return mix(mix(city_hash(i),city_hash(i+float2(1,0)),u.x),
                   mix(city_hash(i+float2(0,1)),city_hash(i+1.f),u.x),u.y);
    }
    float3 city_paint(float rgb) {
        uint tag=uint(round(rgb));
        return float3((tag>>16)&255,(tag>>8)&255,tag&255)/255.f;
    }
    float3 city_srgb(float3 rgb) {
        return select(pow((rgb+.055f)/1.055f,float3(2.4f)),rgb/12.92f,rgb<=.04045f);
    }
    float cityCustomGlazing(float3 paint) {
        return smoothstep(.025f,.21f,paint.b-paint.r);
    }
    float cityCustomBounce(float localY,float glazing) {
        return mix(.85f,smoothstep(-125.f,795.f,localY)*.73f+.32f,glazing);
    }
    float3 cityCustomFace(float3 patina,float light,float facade,float glazing) {
        return patina*mix(1.f,light*(facade*.55f+.7f),glazing);
    }
    float3 cityCustomNight(float3 patina,float3 interior,float glazing,bool accented) {
        return patina*(accented ? 3.2f:.095f)+interior*glazing;
    }
    float3 city_facade(float3 local, float3 normal, float4 m, float2 center, float3 sunDir,float shadow
    #ifdef TAILFIN_CITY_FACADES
        ,float3 world,float3 eye,constant CityFacadeLighting &lightState,texture2d<float> photo
    #endif
    #ifdef TAILFIN_COVERED_CITY_LIGHT
        ,constant CoveredCityLight &coveredCityLight
    #endif
    #ifdef TAILFIN_COVERED_CITY_ROOF
        ,float3 coveredRoofWorld,float3 coveredRoofEye,constant CoveredCityRoof &coveredRoof,texture2d<float> roofMid,texture2d<float> roofDetail
    #endif
    ) {
        bool tagged=m.x<0.f;
    #ifdef TAILFIN_COVERED_CITY_CUSTOM
        const bool custom=m.z==5.f;
    #else
        const bool custom=false;
    #endif
        const bool accented=custom && m.w < -1.5f;
        // Legacy local plant keeps its classification. Covered original
        // equipment uses the actual authored geometry height at each fragment.
        bool equipment=m.z==3.f || (m.z==4.f && tagged && local.y>m.w+.13f);
        float seed=custom ? .273f:(tagged ? city_hash(floor(center)):fract(m.x));
        float3 paint=city_paint(custom ? m.x:(tagged ? -m.x-1.f:0.f));
        float3 patina=pow(paint,float3(2.2f))*(accented ? .38f:1.f)*(city_noise(local.xz*.24f)*.29f+.86f);
        float height=max(m.w,1.f), roof=max(0.f,normal.y), relative=clamp(local.y/height,0.f,1.f);
        float glazing=custom ? cityCustomGlazing(paint):smoothstep(20.f,130.f,height)*(seed*.75f+.24f)*(tagged ? .39f:1.f);
        float blocks=fract(seed*719.63f);
        float3 masonry=mix(city_srgb(city_paint(float(0x624637))),city_srgb(city_paint(float(0xe9d5b4))),blocks);
        float3 concrete=mix(masonry,city_srgb(city_paint(float(0xaaa598))),fract(seed*5.9f));
        float3 stone=tagged ? mix(concrete,patina,.79f):concrete;
        float3 glass=mix(city_srgb(city_paint(float(0x101e24))),city_srgb(city_paint(float(0x638297))),fract(seed*2.52f));
        float2 coord=float2(dot(local.xz,float2(normal.z,-normal.x)),local.y);
        float cadence=fract(seed*83.51f);
        float2 rooms=coord/float2(mix(3.5f,6.85f,cadence),mix(3.18f,4.46f,fract(seed*19.83f)))+float2(seed*29.f,0);
        float facade=city_noise(coord*float2(.13f,.036f)+seed*21.f);
        float lampGrid=city_hash(floor(rooms));
        float visibility=1.f-smoothstep(.6f,2.5f,max(fwidth(rooms.x),fwidth(rooms.y)));
        float2 bevel=abs(fract(rooms)-.5f);
        float trim=smoothstep(.33f,.47f,max(bevel.x,bevel.y));
        float apron=smoothstep(.235f,.38f,bevel.y),frame=mix(max(trim,apron),trim,glazing);
        float light=mix(.77f,mix(mix(.17f,.61f,lampGrid),1.28f,frame),visibility);
        float rhythm=abs(fract(rooms.y/8.f)-.5f);
        float transfer=smoothstep(.396f,.482f,rhythm)*smoothstep(52.f,155.f,height)
                       *(1.f-smoothstep(.9f,3.f,fwidth(rooms.y)))*cadence;
        float coping=smoothstep(-2.1f,-.48f,local.y-height);
        float3 albedo=mix(stone,glass,glazing)*light*(facade*.31f+.845f)*(1.f-.52f*transfer)+coping*.098f;
        float3 membrane=mix(city_srgb(city_paint(float(0x686663))),city_srgb(city_paint(float(0xc1bfb5))),fract(seed*54.9f));
        float3 top=mix(stone,membrane,.75f)*(city_noise(local.xz*.11f+seed*34.f)*.68f+.66f);
        #ifdef TAILFIN_CITY_FACADES
        if(!custom && !equipment && roof>0.f) top=cityFacadeRoof(top,glazing,world.xz,lightState.bounds,photo);
        #elif defined(TAILFIN_COVERED_CITY_ROOF)
        if(!custom && !equipment && roof>0.f) top=cityCoveredRoofPhoto(top,glazing,coveredRoofWorld.xz,coveredRoof,roofMid,roofDetail);
        #endif
        float3 face=custom ? cityCustomFace(patina,light,facade,glazing):(equipment ? patina*.79f:mix(albedo,top,roof));
        float bounce=custom ? cityCustomBounce(local.y,glazing):mix(.21f,.96f,relative);
        float direct=max(dot(normal,sunDir),0.f)*shadow;
        #ifdef TAILFIN_CITY_FACADES
        float3 sky=cityFacadeSky(lightState.horizon.xyz,lightState.sky.xyz,bounce,roof);
        float3 lit=face*(sky+lightState.sun.xyz*direct);
        float3 delta=eye-world;
        float distanceSquared=dot(delta,delta);
        if(distanceSquared>0.f) lit+=cityFacadeReflection(world,local.y,delta*rsqrt(distanceSquared),normal,sunDir,
            lightState.sun.xyz,lightState.sky.xyz,lightState.horizon.xyz,sky,stone,glass,shadow,
            bounce,roof,glazing,facade,frame,visibility,equipment,lightState.bounds,photo,false);
        lit+=face*lightState.sun.w*.34f;
        #elif defined(TAILFIN_COVERED_CITY_LIGHT)
        float3 lit=cityCoveredIrradiance(face,roof,bounce,direct,coveredCityLight);
        #ifdef TAILFIN_COVERED_CITY_STREET
        const float3 toEye=coveredRoofEye-coveredRoofWorld;
        const float distanceSquared=dot(toEye,toEye);
        if(distanceSquared>0.f) {
            const float3 sky=cityFacadeSky(coveredCityLight.horizon.xyz,coveredCityLight.sky.xyz,bounce,roof);
            lit+=cityFacadeReflection(coveredRoofWorld,local.y,toEye*rsqrt(distanceSquared),normal,sunDir,
                coveredCityLight.sun.xyz,coveredCityLight.sky.xyz,coveredCityLight.horizon.xyz,sky,stone,glass,shadow,
                bounce,roof,glazing,facade,frame,visibility,equipment,coveredRoof.detail,roofDetail,true);
        }
        #endif
        #else
        float3 lit=face*(float3(.56f,.65f,.77f)*bounce*(roof*.36f+.50f)+float3(1.f,.92f,.79f)*direct);
        #endif
        if (!equipment) {
            float dusk=1.f-smoothstep(-.126f,.03f,sunDir.y);
            float brightness=mix(facade*.19f,smoothstep(.63f,.99f,lampGrid)*.54f+.016f,visibility);
            float3 lamps=mix(float3(1,.56f,.26f),float3(.71f,.85f,1),blocks)*(brightness*(1.f-roof)*bounce);
            const float3 interior=lamps*mix(.91f,1.f-frame*.72f,visibility);
            lit+=(custom ? cityCustomNight(patina,interior,glazing,accented):interior)*dusk;
        }
        #ifdef TAILFIN_COVERED_CITY_LIGHT
        lit+=cityCoveredFlash(face,coveredCityLight);
        #endif
        return lit;
    }
    """
}
#endif

// Staged normal-path raw marcher. Requires CloudMoistureMetal.source.
// This emits the resolve kernel's radiance/metadata contract and is not
// dispatched by the current development app.
enum CloudRawMetal {
    static let source = """
struct TailfinRawUniforms {
    float4 camera; // world position, inverse raw pixel height
    float4 rawSetup; // raw width/height, subpixel x/y
    float4 weather; // cloud base/top, wind offset x/z
    float4 optical; // multiplier, sigma, overcast, storm darkening
    float4 sun; // light direction, sky cover
    float4 solarColor; // light color RGB, axial aerial extinction
    float4 baseAmbient, topAmbient, groundBounce;
    float4 cacheNear, cacheFar; // center x/z, width in metres, unused
    float4 history; // phase index, rain column, lightning, IMC strength
    float4 midSky, horizon, warmSky, zenithSky; // horizon.w = Earth horizon dip
    float4 nearSpecial,portWing,starboardWing,flash,flashAxis; // near optics; port.w = lights; flashAxis.w = strict scatter only
    float4x4 inverseProjection,cameraWorld;
    float4 volumeLightDirection,volumeLightColor; // .w on direction selects the source moon key
};

float3 tailfinVolumeLightDir(constant TailfinRawUniforms &u) {
    return u.volumeLightDirection.w>.5f ? u.volumeLightDirection.xyz:u.sun.xyz;
}
float3 tailfinVolumeLightColor(constant TailfinRawUniforms &u) {
    return u.volumeLightDirection.w>.5f ? u.volumeLightColor.xyz:u.solarColor.xyz;
}

float3 tailfinRawView(float2 uv,float depth,float4x4 project) {
    const float4 p=project*float4(uv.x*2-1,1-uv.y*2,depth,1);
    return p.xyz/p.w;
}
float2 tailfinRawBounds(float y,float dy,float bottom,float top) {
    const float a=(1-dy*dy)*(0.5f/6371000.0f);
    const float hi=dy*dy+a*4*(top-y),lo=dy*dy+a*4*(bottom-y);
    const float upper=sqrt(max(hi,0.0f)),lower=sqrt(max(lo,0.0f)),eps=1e-9f;
    const bool down=dy<0,above=y>top,below=y<bottom;
    const float enter=above ? (y-top)*2/max(eps,upper-dy) :
        (below ? (bottom-y)*2/max(eps,lower+dy) : 3.6f);
    const float exitTop=down ? (upper-dy)/max(eps,2*a) : (top-y)*2/max(eps,upper+dy);
    const float exitBase=(y-bottom)*2/max(eps,lower-dy);
    return float2(min(enter,115000.0f),hi>0 && (!above || down) ?
        min(down && y>=bottom && lo>0 ? exitBase : exitTop,115000.0f) : 0.0f);
}
float tailfinHG(float theta,float g) {
    const float g2=g*g;
    return (1-g2)/(pow(max(0.045f,1+g2-g*2*theta),1.5f)*(4*3.141592653589793f));
}
float3 tailfinPhase(float theta) {
    return float3((min(tailfinHG(theta,0.83f),4.85f)*0.38f+tailfinHG(theta,0.44f)*0.36f+tailfinHG(theta,-0.33f)*0.26f)*17.7f,
        mix(0.079577f,tailfinHG(theta,0.3f),0.61f)*5.95f,0.216f);
}
float3 tailfinCascadeCoord(float3 p,float4 cache,constant TailfinRawUniforms &u) {
    const float base=u.weather.x-400,height=u.weather.y-base+280;
    return float3((p.xz-cache.xy)/cache.z+0.5f,(p.y-base)/height);
}
float4 tailfinLayer(float3 p,float mixWeight,constant TailfinRawUniforms &u,
                    texture3d<float,access::sample> nearTex,texture3d<float,access::sample> farTex) {
    constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
    float4 result=float4(0);
    if(mixWeight<1) result=nearTex.sample(s,tailfinCascadeCoord(p,u.cacheNear,u),level(0.0f));
    if(mixWeight>0) result=mix(result,farTex.sample(s,tailfinCascadeCoord(p,u.cacheFar,u),level(0.0f)),float4(mixWeight));
    return result;
}
float3 tailfinRadiance(float3 phase,float4 light,float4 shape,float3 directSun,float density,constant TailfinRawUniforms &u) {
    const float tower=u.optical.w*(smoothstep(0.15f,0.83f,shape.b)*(-0.55f)+0.63f);
    const float height=smoothstep(0.02f,0.92f,shape.g), skyView=light.b*0.85f+0.15f;
    const float core=smoothstep(0.001f,0.014f,density), above=height*0.47f+skyView*0.53f;
    const float energy=phase.r*light.r*(core*0.3f+0.91f)+phase.g*light.g*(above*0.48f+0.52f)+phase.b*light.a*above;
    const float low=1-smoothstep(-0.035f,0.18f,tailfinVolumeLightDir(u).y);
    const float3 tint=mix(float3(0.53f,0.29f,0.13f),float3(1.35f,1.24f,0.96f),float3(shape.b));
    const float3 scatter=directSun*energy*(1-tower)*mix(float3(1),tint,float3(low));
    const float3 sky=mix(u.baseAmbient.xyz,u.topAmbient.xyz,float3(height));
    const float cool=smoothstep(0.02f,0.32f,shape.b),diffuse=u.sun.w*(cool*0.23f+0.047f)*(skyView*(-0.28f)+1);
    const float3 ambient=sky*(skyView*0.435f+0.113f+diffuse)*(1-tower);
    const float3 ground=u.groundBounce.xyz*pow(clamp(1-shape.g,0.0f,1.0f),2.0f)*(1-u.optical.w*0.7f)*0.205f;
    return scatter+ambient+ground;
}
float4 tailfinLocal(float3 p,float blend,float lod,float jitter,float density,float4 shape,constant TailfinRawUniforms &u,
                    texture3d<float,access::sample> nearField,texture3d<float,access::sample> farField,
                    texture3d<float,access::sample> nearLight,texture3d<float,access::sample> farLight,
                    texture3d<float,access::sample> detail) {
    const float4 broad=tailfinLayer(p,blend,u,nearLight,farLight);
    const float3 key=tailfinVolumeLightDir(u);
    if(key.y<= -0.069f) return broad;
    const float start=jitter-0.5f;
    const float3 close=p+key*(start*16+26),far=p+key*(start*70+106);
    const float4 farShape=tailfinLayer(far,blend,u,nearField,farField),nearShape=mix(shape,farShape,float4(0.245f));
    const float nearD=tailfinMoisture(close,lod,nearShape,u.optical.z,u.optical.w,u.optical.x,detail);
    const float optical=(density*6+nearD*62+farShape.a*u.optical.x*112)*u.optical.y;
    const float4 upper=tailfinLayer(p+float3(0,start*34+64,0),blend,u,nearField,farField);
    const float vertical=upper.a*u.optical.x*19*u.optical.y;
    return broad*exp(float4(optical*(-1.38f),optical*(-0.39f),-vertical,optical*(-0.093f)));
}

float4 tailfinAirShafts(float3 ray,float start,float end,float phase,constant TailfinRawUniforms &u,
                         texture3d<float,access::sample> nearField,texture3d<float,access::sample> farField,
                         texture3d<float,access::sample> nearLight,texture3d<float,access::sample> farLight,
                         texture2d<float,access::sample> weatherMap) {
    constexpr sampler linearRepeat(coord::normalized,address::repeat,filter::linear);
    const float span=end-start,rainColumn=u.history.y;
    if(span<=240 || (u.sun.y<= -0.07f && rainColumn<=0)) return float4(0,0,0,1);
    const uint taps=rainColumn>0.01f ? 19 : 7;
    const float step=span/float(taps),mu=max(0.0f,dot(ray,u.sun.xyz));
    const float3 amber=u.solarColor.xyz*(pow(mu,7.0f)*1.34f+pow(mu,34.0f)*3.08f+0.19f);
    const float3 key=tailfinVolumeLightDir(u);
    const float3 haze=u.midSky.xyz*0.52f+u.horizon.xyz*0.08f;
    const float3 rainColor=u.baseAmbient.xyz*0.72f+u.topAmbient.xyz*0.22f+float3(0.39f,0.54f,0.88f)*u.history.z;
    const float depth=u.weather.y-u.weather.x,source=u.weather.x+depth*0.28f;
    float3 light=float3(0);
    float trans=1;
    for(uint i=0;i<taps;++i) {
        const float distance=start+(float(i)+fract(phase+float(i)*0.75487767f))*step;
        const float3 d=ray*distance;
        const float3 p=u.camera.xyz+d+float3(u.weather.z,dot(d.xz,d.xz)*(0.5f/6371000.0f),u.weather.w);
        const float lift=max(0.0f,u.weather.x-375-p.y),tLight=lift/max(key.y,0.038f);
        const float3 entry=p+float3(key.x*tLight,lift,key.z*tLight);
        const float2 e=entry.xz-u.camera.xz-u.weather.zw;
        const float fade=smoothstep(0.39f,0.49f,max(abs(tailfinCascadeCoord(entry,u.cacheFar,u).x-0.5f),
                                                       abs(tailfinCascadeCoord(entry,u.cacheFar,u).y-0.5f)));
        const float blend=smoothstep(11500.0f*11500,18600.0f*18600,dot(e,e));
        const float4 lt=tailfinLayer(entry,blend,u,nearLight,farLight);
        const float visibility=mix(dot(lt.rga,float3(0.55f,0.34f,0.11f)),1.0f,fade);
        const float drop=source-p.y;
        float rain=0;
        if(rainColumn>0.01f && drop>0) {
            const float2 q=p.xz+float2(0.39f,-0.26f)*drop;
            const float2 delta=q-u.camera.xz-u.weather.zw;
            const float layer=smoothstep(11500.0f*11500,18600.0f*18600,dot(delta,delta));
            const float from=tailfinLayer(float3(q.x,source,q.y),layer,u,nearField,farField).a;
            const float2 shear=float2(dot(q,float2(0.68f,-0.47f)),dot(q,float2(0.56f,0.83f)));
            const float2 streak=weatherMap.sample(linearRepeat,shear*float2(0.00013f,0.00038f),level(0.0f)).rg;
            rain=smoothstep(0.27f,0.94f,from)*smoothstep(0.0f,depth*0.14f,drop)
                *smoothstep(0.16f,0.78f,dot(streak,float2(0.61f,0.39f)))*rainColumn;
        }
        const float load=rain*0.000175f;
        const float air=exp(max(0.0f,p.y)*(-1.0f/4900.0f))*u.solarColor.w*1.13f;
        const float sigma=air+load,t=exp(-sigma*step),wet=clamp(load/max(1e-8f,sigma),0.0f,1.0f);
        const float3 scattered=mix(haze,rainColor,float3(wet))+amber*visibility;
        light+=scattered*trans*(1-t);
        trans*=t;
    }
    return float4(light,trans);
}

float3 tailfinSkyWithoutDiscs(float3 ray,constant TailfinRawUniforms &u) {
    const float3 dir=normalize(ray);
    const float limb=dir.y+u.horizon.w,up=max(limb,0.0f);
    const float high=smoothstep(3000.0f,12000.0f,u.camera.y);
    const float mid=1-exp(-up*(high*9.8f+9.2f)),zenith=pow(clamp(up,0.0f,1.0f),0.53f);
    const float cosine=dot(dir,u.sun.xyz);
    const float warm=pow(clamp(cosine*0.5f+0.5f,0.0f,1.0f),3.8f)*(1-smoothstep(0.0f,0.23f,up))*(1-u.sun.w*0.84f);
    const float band=(1-smoothstep(0.0f,0.062f,up))*smoothstep(-0.07f,0.0f,limb)*high*(1-u.sun.w*0.72f);
    const float low=1-smoothstep(0.12f,0.46f,u.sun.y);
    const float anti=pow(clamp(-cosine*0.5f+0.5f,0.0f,1.0f),2.4f)*(1-smoothstep(0.0f,0.24f,up))*low*(1-u.sun.w);
    const float day=smoothstep(-0.145f,0.05f,u.sun.y);
    const float3 horizon=mix(u.horizon.xyz,u.warmSky.xyz,float3(warm))+float3(0.18f,0.38f,0.48f)*(band*0.14f*day)
        +float3(0.12f,0.05f,0.14f)*(anti*0.35f*day);
    float3 sky=mix(mix(horizon,u.midSky.xyz,float3(mid)),u.zenithSky.xyz,float3(zenith));
    sky=mix(sky,u.horizon.xyz*0.5f+u.baseAmbient.xyz*0.34f,float3(smoothstep(0.0f,0.16f,-limb)));
    const float pos=max(cosine,0.0f);
    const float mie=pow(pos,12.0f)*0.13f+pow(pos,145.0f)*0.72f+pow(pos,1700.0f)*1.1f;
    const float boost=mix(1.34f,0.72f,smoothstep(0.05f,0.48f,up));
    return sky+u.solarColor.xyz*(mie*boost*u.nearSpecial.z*smoothstep(-0.06f,0.02f,limb));
}

float3 tailfinWeatherPoint(float3 p,constant TailfinRawUniforms &u) {
    const float2 d=p.xz-u.camera.xz;
    return p+float3(u.weather.z,dot(d,d)*(0.5f/6371000.0f),u.weather.w);
}
float3 tailfinFlash(float3 p,constant TailfinRawUniforms &u) {
    const float intensity=u.flashAxis.w>0.f ? u.flashAxis.w:u.history.z;
    if(intensity<=0.001f) return float3(0);
    const float3 d=(p-u.flash.xyz)*0.001f,closest=u.flashAxis.xyz*clamp(dot(d,u.flashAxis.xyz),-2.7f,5.5f);
    const float3 perpendicular=d-closest;
    const float separation=dot(perpendicular,perpendicular);
    const float alignment=max(0.0f,dot(normalize(p-u.camera.xyz),normalize(u.flash.xyz-u.camera.xyz)));
    const float light=exp(dot(d,d)*(-0.0124f))*0.13f+exp(separation*(-0.325f))*0.76f+exp(separation*(-0.048f))*0.42f;
    const float diffuse=pow(alignment,17.0f)*0.16f+0.039f;
    return float3(1.13f,1.38f,2.61f)*mix(light,diffuse,u.history.w)*intensity;
}
struct TailfinNear { float3 light; float trans,hit,weight; };
void tailfinNearAccumulate(thread TailfinNear &r,float3 color,float next,float t) {
    const float w=r.trans*(1-next);
    r.light+=color*w;r.hit+=t*w;r.weight+=w;r.trans*=next;
}
TailfinNear tailfinNearField(float3 ray,float scene,float jitter,float3 directSun,constant TailfinRawUniforms &u,
                            texture3d<float,access::sample> noise,texture3d<float,access::sample> detail) {
    constexpr sampler tile(coord::normalized,address::repeat,filter::linear);
    TailfinNear result={float3(0),1,0,0};
    const float start=u.nearSpecial.y,localCloud=u.nearSpecial.x,imc=u.history.w;
    if(imc>0.05f && scene>start) {
        const float3 storm=normalize(float3(0.34f,0.84f,-0.42f));
        const float bias=clamp(dot(ray,storm)*0.5f+0.5f,0.0f,1.0f);
        for(uint i=0;i<18;++i) {
            const float f0=float(i)*(1.0f/18),f1=(float(i)+1)*(1.0f/18);
            const float t0=start+210*(f0*0.2f+f0*f0*0.8f),t1=start+210*(f1*0.2f+f1*f1*0.8f);
            if(t0>=scene || result.trans<=0.0022f) continue;
            const float t=mix(t0,t1,jitter),step=max(0.8f,min(t1,scene)-t0);
            const float3 near=u.camera.xyz+ray*t, adv=tailfinWeatherPoint(near,u);
            const float4 cell=noise.sample(tile,adv*(1.0f/560),level(0.0f));
            const float4 mid=detail.sample(tile,adv*(1.0f/125),level(0.0f));
            const float macro=smoothstep(0.24f,0.76f,cell.r*0.64f+cell.g*0.36f);
            const float roll=mid.r*0.56f+mid.g*0.28f+mid.a*0.16f;
            const float gate=smoothstep(start,start+10.5f,t);
            const float d=max(smoothstep(0.44f,0.66f,macro*0.48f+roll*0.52f),smoothstep(92.0f,175.0f,t-start)*0.92f)*gate;
            const float tap=noise.sample(tile,(adv+storm*85)*(1.0f/560),level(0.0f)).r;
            const float occl=clamp(tap*0.66f+mid.b*0.34f,0.0f,1.0f);
            const float shaft=exp(occl*(-3.5f))*mix(0.14f,1.0f,macro)*mix(0.46f,1.52f,bias);
            const float ridge=smoothstep(0.38f,0.74f,roll)*0.36f;
            const float shade=clamp(pow(clamp(shaft*1.72f,0.0f,1.0f),1.08f)+ridge*mix(0.3f,1.0f,macro),0.0f,1.0f);
            const float3 silver=u.topAmbient.xyz*2.8f+directSun*0.085f;
            float3 color=mix(u.topAmbient.xyz*0.42f,silver,float3(shade))+directSun*(u.nearSpecial.z*0.08f*shade);
            color+=tailfinFlash(near,u)*(shade*0.58f+0.12f);
            const float3 dp=near-u.portWing.xyz,ds=near-u.starboardWing.xyz;
            const float port=dot(dp,dp),star=dot(ds,ds);
            const float xenon=exp(port*(-0.026f))+exp(star*(-0.026f));
            color+=(float3(0.88f,0.95f,1)*(xenon*u.nearSpecial.w*1.85f)+float3(1,0.14f,0.1f)*(exp(port*(-0.22f))*0.18f)
                    +float3(0.1f,1,0.36f)*(exp(star*(-0.22f))*0.18f))*u.portWing.w;
            tailfinNearAccumulate(result,color,exp(-mix(0.0035f,0.108f,d)*gate*imc*step),t);
        }
    } else if(localCloud>0.05f && scene>6) {
        constexpr float2 taps[]={{12,16},{36,32},{84,58}};
        for(uint i=0;i<3;++i) {
            const float t=taps[i].x+(jitter-0.5f)*(taps[i].y*0.7f);
            if(t>=scene || result.trans<=0.02f) continue;
            const float3 p=u.camera.xyz+ray*t;
            const float4 d=detail.sample(tile,tailfinWeatherPoint(p,u)*(1.0f/135),level(0.0f));
            const float3 color=mix(u.baseAmbient.xyz*0.65f,u.topAmbient.xyz*1.02f,float3(d.g))
                + directSun*(u.nearSpecial.z*0.28f)+tailfinFlash(p,u);
            tailfinNearAccumulate(result,color,exp(-localCloud*localCloud*d.r*0.012f*taps[i].y),t);
        }
    }
    return result;
}

kernel void tailfinRawClouds(texture2d<float,access::sample> sceneDistance [[texture(0)]],
                            texture2d<float,access::sample> blueNoise [[texture(1)]],
                            texture3d<float,access::sample> nearField [[texture(2)]],
                            texture3d<float,access::sample> farField [[texture(3)]],
                            texture3d<float,access::sample> nearLight [[texture(4)]],
                            texture3d<float,access::sample> farLight [[texture(5)]],
                            texture3d<float,access::sample> detail [[texture(6)]],
                            texture2d<float,access::write> raw [[texture(7)]],
                            texture2d<float,access::write> meta [[texture(8)]],
                            texture2d<float,access::sample> weatherMap [[texture(9)]],
                            texture3d<float,access::sample> noiseBase [[texture(10)]],
                            constant TailfinRawUniforms &u [[buffer(0)]],uint2 i [[thread_position_in_grid]]
    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH
                            ,depth2d<float,access::sample> storedSceneDepth [[texture(11)]]
    #endif
                            ) {
    if(any(i>=uint2(raw.get_width(),raw.get_height()))) return;
    constexpr sampler nearestClamp(coord::normalized,address::clamp_to_edge,filter::nearest);
    constexpr sampler nearestRepeat(coord::normalized,address::repeat,filter::nearest);
    const float2 uv=(float2(i)+0.5f+u.rawSetup.zw)/u.rawSetup.xy;
    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH
    const float baselineScene=sceneDistance.sample(nearestClamp,uv,level(0.0f)).r;
    const float scene=tailfinStrictRawSceneDepth(baselineScene,storedSceneDepth.sample(nearestClamp,uv,level(0.0f)),
                                                uv,u.inverseProjection);
    #else
    const float scene=sceneDistance.sample(nearestClamp,uv,level(0.0f)).r;
    #endif
    const float3 ray=normalize((u.cameraWorld*float4(normalize(tailfinRawView(uv,0.5f,u.inverseProjection)),0)).xyz);
    const float2 bounds=min(tailfinRawBounds(u.camera.y,ray.y,max(100.0f,u.weather.x-360),u.weather.y+160),float2(scene));
    #ifdef TAILFIN_STRICT_RAW_SCENE_DEPTH
    const float span=bounds.y-bounds.x,slab=clamp(bounds.x+span*0.36f,40.0f,115000.0f)*0.001f;
    #else
    const float span=bounds.y-bounds.x,slab=clamp(bounds.x+span*0.36f,40000.0f,115000.0f)*0.001f;
    #endif
    float3 accum=float3(0);
    float trans=1,hitDist=0,hitWeight=0;
    if(u.optical.x>0 && (span>4 || u.history.w>0.05f) && scene>2.6f) {
        const float4 ranks=blueNoise.sample(nearestRepeat,(float2(i)+0.5f)/64,level(0.0f))*(255.0f/256.0f)+0.5f/256.0f;
        const float4 rand=fract(ranks+float4(0.618034f,0.414214f,0.754878f,0.56984f)*u.history.x);
        const float stride=rand.b*0.088f+0.956f,skipScale=rand.a*0.19f+0.905f;
        const float3 key=tailfinVolumeLightDir(u);
        const float cosine=dot(ray,key);
        const float3 phase=tailfinPhase(cosine);
        const float3 horizonTint=tailfinSkyWithoutDiscs(float3(ray.x,max(ray.y,-u.horizon.w+0.005f),ray.z),u);
        const float sunward=pow(max(cosine,0.0f),7.0f);
        const float3 nearTint=mix(u.midSky.xyz*0.82f,horizonTint,float3(sunward*0.27f+0.095f));
        const float aerosol=(1-smoothstep(2200.0f,11000.0f,u.camera.y))*0.7f+sunward*0.18f;
        const float3 direct=tailfinVolumeLightColor(u)*smoothstep(-0.075f,0.055f,key.y);
        const TailfinNear near=tailfinNearField(ray,scene,rand.r,direct,u,noiseBase,detail);
        accum=near.light;trans=near.trans;hitDist=near.hit;hitWeight=near.weight;
        const float pixelAngle=abs((u.inverseProjection*float4(0,1,0,0)).y)*2*u.camera.w;
        const float coarse=clamp(span/14,380.0f,1500.0f);
        float t=bounds.x,empty=0;
        for(uint stepIndex=0;stepIndex<132;++stepIndex) {
            if(t>=bounds.y || trans<0.012f) break;
            const float footprint=t*pixelAngle;
            const float fine=clamp(max(footprint*2.4f,t*0.0054f),17.0f,210.0f)*stride;
            const float step=min(coarse,fine*min(4.1f,empty*0.8f+1));
            const float stepLen=min(step,bounds.y-t),distance=t+stepLen*rand.r;
            const float3 offset=ray*distance;
            const float3 parcel=u.camera.xyz+offset+float3(u.weather.z,dot(offset.xz,offset.xz)*(0.5f/6371000.0f),u.weather.w);
            const float blend=smoothstep(11500.0f*11500,18600.0f*18600,dot(offset.xz,offset.xz));
            const float4 shape=tailfinLayer(parcel,blend,u,nearField,farField);
            if(shape.r<0.268f) {
                const float air=1-smoothstep(0.051f,0.268f,shape.r);
                t+=min(coarse,max(step,air*564+104))*skipScale;
                empty=2;
                continue;
            }
            const float lod=max(footprint,fine*0.18f),fade=1-smoothstep(76000.0f,114000.0f,distance);
            const float feather=mix(15.0f,154.0f,smoothstep(250.0f,2450.0f,scene));
            const float depthFade=scene>=115000 ? 1 : smoothstep(0.0f,feather,scene-distance);
            const float density=tailfinMoisture(parcel,lod,shape,u.optical.z,u.optical.w,u.optical.x,detail)*fade*depthFade;
            if(density>0.000047f) {
                if(stepLen>fine*2 && density>0.065f) { empty=0;continue; }
                const float path=mix(stepLen,min(stepLen,fine),rand.r);
                empty=0;
                const float4 light=tailfinLocal(parcel,blend,lod,rand.g,density,shape,u,nearField,farField,nearLight,farLight,detail);
                const float3 unattenuated=tailfinRadiance(phase,light,shape,direct,density,u)+tailfinFlash(u.camera.xyz+offset,u);
                const float intoLimb=smoothstep(18000.0f,102000.0f,distance);
                const float rayleigh=exp((u.camera.y+max(0.0f,parcel.y))*(-1.0f/16400));
                const float3 extinction=float3(0.43f,0.75f,1.48f)*rayleigh+aerosol+intoLimb*1.18f;
                const float3 through=exp(-extinction*(u.solarColor.w*distance));
                const float3 inscatter=mix(nearTint,horizonTint,float3(intoLimb));
                const float3 color=mix(inscatter,unattenuated,through);
                const float next=exp(-density*path*u.optical.y),w=trans*(1-next);
                accum+=color*w;hitDist+=distance*w;hitWeight+=w;trans*=next;
            } else { empty+=1; }
            t+=step;
        }
    }
    const float alpha=1-trans;
    const float hit=hitWeight>0.002f ? mix(slab,clamp(hitDist/hitWeight,6.0f,115000.0f)*0.001f,smoothstep(0.06f,0.45f,alpha)) : slab;
    const float airStart=u.camera.y>u.weather.y+160 ? bounds.x : 0;
    const float airExit=ray.y>0 ? bounds.y : 115000.0f;
    const float front=mix(min(scene,51000.0f),hit*1000,alpha);
    const float airEnd=min(airExit,min(scene,min(front,51000.0f)));
    if(u.optical.x>0 && airEnd>airStart+240 && u.history.w<0.05f) {
        const float p=blueNoise.sample(nearestRepeat,(float2(i.yx)+0.5f)/64,level(0.0f)).b;
        const float4 air=tailfinAirShafts(ray,airStart,airEnd,fract(p+u.history.x*0.618034f),u,
            nearField,farField,nearLight,farLight,weatherMap);
        accum=accum*air.a+air.rgb;
        trans*=air.a;
    }
    raw.write(float4(accum,trans),i);
    meta.write(float4(hit,log2(scene+1),smoothstep(0.003f,0.05f,alpha),1),i);
}
"""
}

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
                       texturecube<float> sky,texture2d<float> lut,float f90=1.f,float sheenRetention=1.f,float3 radianceNormal=float3(0.f)) {
        constexpr sampler cubeSampler(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        constexpr sampler dfgSampler(coord::normalized,address::clamp_to_edge,filter::linear);
        const float nv=clamp(dot(n,v),0.f,1.f);
        const float2 fab=lut.sample(dfgSampler,float2(rough,nv),level(0.f)).rg;
        const AirframeScatter d=aircraftScatter(float3(f0),fab,f90),m=aircraftScatter(base,fab,f90);
        const float3 singleScatter=mix(d.single,m.single,metal),multi=mix(d.multi,m.multi,metal);
        const float r2=rough*rough;
        const float3 specN=dot(radianceNormal,radianceNormal)>.5f ? radianceNormal:n;
        const float3 ray=normalize(mix(reflect(-v,specN),specN,r2*r2));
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
                              float intensity,texturecube<float> sky,float r=.48f) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        const float nv=clamp(dot(n,v),0.f,1.f),nl=clamp(dot(n,l),0.f,1.f);
        const float3 hv=l+v,h=dot(hv,hv)>1e-12f ? normalize(hv):n;
        const float nh=clamp(dot(n,h),0.f,1.f),inv=1.f/(r*r);
        const float d=(2.f+inv)*pow(max(1.f-nh*nh,.0078125f),inv*.5f)/6.28318530718f;
        const float vis=min(1.f,1.f/max(4.f*(nl+nv-nl*nv),1e-12f));
        const float av=cabinSheenAlbedo(nv,r),al=cabinSheenAlbedo(nl,r),peak=max(pigment.r,max(pigment.g,pigment.b));
        const float3 irradiance=sky.sample(linear,n,level(5.f)).rgb*intensity;
        return {pigment*(key*(nl*d*vis)+irradiance*(av*ao)),1.f-peak*max(av,al),1.f-peak*av};
    }

    uint cabinRot(uint x,uint k){return (x<<k)|(x>>(32u-k));}
    uint cabinHash(uint a,uint b,uint c) {
        c^=b;c-=cabinRot(b,14);a^=c;a-=cabinRot(c,11);b^=a;b-=cabinRot(a,25);
        c^=b;c-=cabinRot(b,16);a^=c;a-=cabinRot(c,4);b^=a;b-=cabinRot(a,14);c^=b;c-=cabinRot(b,24);return c;
    }
    float3 cabinFeature(int3 p) {
        const uint3 q=as_type<uint3>(p)+0xdeadbf0cu;
        uint a=q.x,b=q.y,c=q.z;
        a-=c;a^=cabinRot(c,4);c+=b;b-=a;b^=cabinRot(a,6);a+=c;c-=b;c^=cabinRot(b,8);b+=a;
        a-=c;a^=cabinRot(c,16);c+=b;b-=a;b^=cabinRot(a,19);a+=c;c-=b;c^=cabinRot(b,4);b+=a;
        return float3(cabinHash(a,b,c),cabinHash(a+1u,b,c),cabinHash(a+2u,b,c))/4294967295.f;
    }
    float cabinGradient(int3 c,float3 d) {
        const uint3 q=as_type<uint3>(c)+0xdeadbf08u;
        const uint h=cabinHash(q.x,q.y,q.z)&15;
        const float u=h<8 ? d.x:d.y,v=h<4 ? d.y:(h==12 || h==14 ? d.x:d.z);
        return ((h&1)==0 ? u:-u)+((h&2)==0 ? v:-v);
    }
    float cabinNoise(float3 p) {
        const int3 c=int3(floor(p));const float3 f=fract(p),a=f*f*f*(f*(f*6.f-15.f)+10.f);
        float2 v;
        for(int z=0;z<2;z++){
            const int3 q=int3(0,0,z);const float3 d=f-float3(q);
            v[z]=mix(mix(cabinGradient(c+q,d),cabinGradient(c+q+int3(1,0,0),d-float3(1,0,0)),a.x),
                     mix(cabinGradient(c+q+int3(0,1,0),d-float3(0,1,0)),cabinGradient(c+q+int3(1,1,0),d-float3(1,1,0)),a.x),a.y);
        }
        return mix(v.x,v.y,a.z)*.982f;
    }
    float cabinWorley(float3 p) {
        const int3 c=int3(floor(p));const float3 f=fract(p);
        float best=1e20f;
        for(int i=-1;i<=1;i++) for(int j=-1;j<=1;j++) for(int k=-1;k<=1;k++) {
            const int3 q=int3(i,j,k);const float3 d=float3(q)+cabinFeature(c+q)-f;
            best=min(best,dot(d,d));
        }
        return sqrt(best);
    }
    float cabinAA(float size,float footprint) {return 1.f-smoothstep(size*.3f,size*.8f,footprint);}
    struct CabinSoft {float3 rgb,sheen; float rough,height,sheenR,spec,relief;};
    CabinSoft cabinSoft(float3 p,float localY,float footprint,int role) {
        const float g=cabinAA(.0009f,footprint),w=cabinAA(.022f,footprint);
        const float crease=1.f-smoothstep(0.f,.35f,cabinWorley(p*1100.f));
        const float wrinkle=cabinNoise(p*45.f)*.18f,pebble=cabinNoise(p*216.f)*cabinAA(.0046f,footprint);
        const float3 a=cabinAtlasSRGB(float3(53,51,48)/255.f)*(1.f-crease*g*.075f+wrinkle*w*.08f+pebble*.135f);
        const float3 sheen=cabinAtlasSRGB(float3(136,141,150)/255.f)*.25f;
        const float rough=.51f+mix(.22f,crease,g)*.14f+pebble*.085f,h=-crease*g+wrinkle*w+pebble*.22f;
        if(role==1) {
            const float t=smoothstep(.1985f,.2015f,p.y);
            const float seam=(1.f-smoothstep(.0008f,.0018f,abs(p.y-.2f)))*cabinAA(.003f,footprint);
            const float fibre=cabinNoise(p*4000.f)*cabinAA(.00025f,footprint),nap=cabinNoise(p*60.f)*cabinAA(.016f,footprint);
            const float3 b=cabinAtlasSRGB(float3(130,117,102)/255.f)*(1.f+nap*.075f);
            return {mix(a,b,t)*(1.f-seam*.42f),mix(sheen,cabinAtlasSRGB(float3(178,166,152)/255.f)*.44f,t),
                mix(rough,clamp(.925f+nap*.025f,.9f,.95f),t),mix(h,fibre*.75f+nap*.25f,t)-seam*1.2f,
                mix(.5f,.45f,t),mix(.5f,.25f,t),mix(.0006f,.00015f,t)};
        }
        if(role==2) {
            const float t=(1.f-smoothstep(-.24f,-.2f,p.y))*smoothstep(.55f,.68f,localY);
            const float l=cabinAA(.0025f,footprint),k=cabinAA(.008f,footprint);
            const float loop=cabinWorley(p*400.f),tuft=cabinNoise(p*125.f);
            const float3 b=cabinAtlasSRGB(float3(26,27,30)/255.f)*(1.f-loop*l*.14f+tuft*k*.08f);
            return {mix(a,b,t),mix(sheen,cabinAtlasSRGB(float3(92,96,104)/255.f)*.35f,t),
                mix(rough,.97f,t),mix(h,(1.f-loop)*.65f*l+tuft*.35f*k,t),
                mix(.5f,.65f,t),mix(.5f,.15f,t),mix(.0006f,.0012f,t)};
        }
        return {a,sheen,rough,h,.5f,.5f,.0006f};
    }
    struct CabinCarbon {float3 rgb;float rough,height,ao;};
    CabinCarbon cabinCarbon(float3 p,float3 localN,float footprint,float vertexAO) {
        const float3 n=abs(localN);
        const float2 q=(n.y>n.z && n.y>n.x ? p.xz:n.x>n.z && n.x>=n.y ? p.zy:p.xy)/.003f;
        const float2 f=fract(q);
        const float row=floor(q.x)+floor(q.y);
        const bool warp=(row-floor(row*.25f)*4.f)<2.f;
        const float u=sin(f.x*3.14159265359f),v=sin(f.y*3.14159265359f);
        const float h=warp ? u*(.76f+v*.24f):v*(.76f+u*.24f)*.84f;
        const float tow=warp ? .35f+u*.65f:v*.48f;
        const float aa=1.f-smoothstep(.0009f,.0024f,footprint);
        const float2 bezel=float2(abs(p.x+.05f)-.205f,p.y-.154f);
        const float recess=smoothstep(0.f,.026f,length(max(abs(bezel)-float2(.176f,.122f),0.f)));
        const float ao=mix(.48f,1.f,recess)*(1.f-.52f*smoothstep(.25f,.34f,p.y))*vertexAO;
        const float3 color=mix(cabinAtlasSRGB(float3(31,32,35)/255.f),cabinAtlasSRGB(float3(69,70,74)/255.f),mix(.42f,tow,aa));
        return {color,clamp(.32f+(.5f-h)*aa*.08f,.26f,.38f),h*aa,ao};
    }
    float3 cabinBump(float3 dx,float3 dy,float3 n,float2 dh,float relief,bool front) {
        const float3 a=cross(dy,n),b=cross(n,dx);
        const float det=dot(dx,a)*(front ? 1.f:-1.f);
        const float3 raw=(a*dh.x+b*dh.y)*relief*sign(det)/max(abs(det),1e-7f);
        const float l=length(raw);
        return normalize(n-raw*(min(l,1.1f)/max(l,1e-6f)));
    }
    float aircraftCoatFresnel(float c) {
        const float f=exp2((-5.55473f*c-6.98316f)*c);
        return .04f*(1.f-f)+f;
    }
    struct CabinGunmetal {float3 rgb;float rough,height;};
    CabinGunmetal cabinGunmetal(float3 p,float3 localN,float footprint) {
        const float fine=cabinNoise(p*float3(20,4000,4000))*cabinAA(.00025f,footprint);
        const float mid=cabinNoise(p*float3(14,1200,1200))*cabinAA(.00083f,footprint);
        const float lines=fine*.55f+mid*.45f,bevel=1.f-smoothstep(.72f,.96f,abs(localN.z));
        const float3 rgb=mix(cabinAtlasSRGB(float3(80,82,88)/255.f),cabinAtlasSRGB(float3(97,99,106)/255.f),bevel);
        return {rgb*(1.f+.08f*lines),clamp(.43f+lines*.12f-bevel*.08f,.26f,.54f),lines};
    }
    float3 cabinAnisotropicN(float3 n,float3 b,float3 v,float rough) {
        const float3 perpendicular=cross(cross(b,v),b);
        if(dot(perpendicular,perpendicular)<1e-12f) return n;
        const float w=1.f-.49f*(1.f-rough), w2=w*w;
        const float3 bent=mix(normalize(perpendicular),n,w2*w2);
        return dot(bent,bent)>1e-12f ? normalize(bent):n;
    }
    float3 cabinAnisotropicDirect(float3 n,float3 t,float3 b,float3 v,float3 l,float3 energy,float3 base,float rough) {
        const float nv=clamp(dot(n,v),0.f,1.f),nl=clamp(dot(n,l),0.f,1.f);
        if(nl==0.f) return float3(0.f);
        const float3 hv=v+l,h=dot(hv,hv)>1e-12f ? normalize(hv):n;
        const float ab=rough*rough,at=mix(ab,1.f,.49f*.49f);
        const float g=nl*length(float3(at*dot(t,v),ab*dot(b,v),nv))+
                      nv*length(float3(at*dot(t,l),ab*dot(b,l),nl));
        const float prod=at*ab;
        const float3 dv=float3(ab*dot(t,h),at*dot(b,h),prod*clamp(dot(n,h),0.f,1.f));
        const float d=prod/max(dot(dv,dv),1e-12f);
        const float c=clamp(dot(v,h),0.f,1.f),f=exp2((-5.55473f*c-6.98316f)*c);
        const float3 f0=mix(float3(.04f),base,.72f);
        return energy*nl*(mix(f0,float3(1.f),f)*(prod*d*d*.5f/max(g,1e-6f))+base*.28f)/3.14159265359f;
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

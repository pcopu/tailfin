// Local, opt-in subset of the MIT Tailfin coast and temperate ocean shading.
import TailfinCore

enum OceanMetal {
    static var source:String {
        let tuple=TailfinOceanWaves
        return "constant float3 tailfinWaves[8]={"+tuple+"};\n"+body
    }
    private static let TailfinOceanWaves=OceanSurface.swells.map {"float3(\($0.x)f,\($0.y)f,\($0.z)f)"}.joined(separator:",")
    private static let body="""
    float2 oceanCoast(float h,float land,float3 c) {
        const float evidence=smoothstep(.002f,.042f,min(c.b,c.g)-c.r*1.09f);
        const float navy=smoothstep(.16f,.41f,(c.b-max(c.r,c.g))/(c.b+.004f))
            *smoothstep(.004f,.012f,c.b)*(1-smoothstep(.04f,.12f,c.r));
        const float signal=max(evidence,navy);
        const float edge=land+(1-signal-.5f)*.38f;
        return float2(max(1-smoothstep(.16f,.84f,edge),(1-smoothstep(2.f,12.f,h))*signal),evidence);
    }
    // Local imagery supplies the mid field. No surveyed mask, bridge, or regional tropical metadata.
    float2 oceanPartition(float h,float slope,float3 c,float2 coast) {
        const float luma=dot(c,float3(.2126f,.7152f,.0722f));
        const float maximum=max(c.r,max(c.g,c.b));
        const float chroma=(maximum-min(c.r,min(c.g,c.b)))/max(maximum,.005f);
        const float snow=smoothstep(.24f,.52f,luma)*(1-smoothstep(.14f,.36f,chroma))*smoothstep(820.f,1520.f,h);
        const float inland=(1-coast.x)*smoothstep(.993f,.9998f,slope)*coast.y*smoothstep(1.f,9.f,h)
                          *(1-smoothstep(.12f,.26f,luma))*(1-snow);
        const float deck=smoothstep(.034f,.107f,c.r)*(1-smoothstep(.012f,.055f,c.g-c.r))*(1-smoothstep(.02f,.09f,c.b-c.r));
        const float structures=deck*(1-coast.y);
        return float2(clamp(coast.x*(1-structures)+inland,0.f,1.f),inland);
    }
    float oceanHash(float2 p) {
        p-=floor(p/512.f)*512.f;
        float3 q=fract(p.xyx*.1031f);
        q+=dot(q,q.yzx+33.33f);
        return fract((q.x+q.y)*q.z);
    }
    float oceanNoise(float2 p) {
        const float2 i=floor(p),f=fract(p),u=f*f*f*(f*(f*6.f-15.f)+10.f);
        return mix(mix(oceanHash(i),oceanHash(i+float2(1,0)),u.x),
                   mix(oceanHash(i+float2(0,1)),oceanHash(i+1),u.x),u.y);
    }
    float oceanPatch(float2 p) {
        float norm=0,sum=0,amp=.54f;
        for (int i=0;i<3;i++) {
            sum+=amp*oceanNoise(p);norm+=amp;
            p=float2(p.x*1.6f-p.y*1.2f+13.7f,p.x*1.2f+p.y*1.6f-9.3f);
            amp*=.48f;
        }
        return sum/norm;
    }
    float oceanGustCorner(float2 p,float2 id) {
        const float r=oceanHash(id)*4.f-2.f;
        const float2 g=float2(abs(r)-1.f,abs(abs(r+1.f)-2.f)-1.f);
        const float k=max(0.f,.5f-dot(p,p)),k2=k*k;
        return k2*k2*dot(g,p);
    }
    float oceanGust(float2 p) {
        const float2 cell=floor(p+(p.x+p.y)*.3660254f);
        const float2 a=p-cell+(cell.x+cell.y)*.21132487f;
        const float s=step(a.y,a.x);
        const float2 mid=float2(s,1-s);
        return (oceanGustCorner(a,cell)+oceanGustCorner(a-mid+.21132487f,cell+mid)
                +oceanGustCorner(a-.57735027f,cell+1))*38.f+.5f;
    }
    float3 oceanSRGB(float3 c) {
        return select(pow((c+.055f)/1.055f,float3(2.4f)),c/12.92f,c<=.04045f);
    }
    float3 oceanColor(float2 xz,float h,float3 view,float footprint,float time,float wind,float wet,float lake,float3 imagery,
                      float3 sunDir,float3 sunColor,float3 horizon,float3 warm,float3 skyColor) {
        const float2 swell=float2(dot(xz,float2(.00057f,.00041f)),dot(xz,float2(-.0012f,.00164f)));
        const float patch=oceanPatch(swell-time*float2(.007f,.002f));
        const float state=clamp(wind,.25f,1.75f)*(smoothstep(.16f,.85f,patch)*.75f+.68f)*mix(1.f,.48f,lake);
        constexpr float2 windDir=float2(.842f,.54f);
        const float2 drift=xz-windDir*time*3.3f,lanes=float2(dot(drift,windDir),dot(drift,float2(-.54f,.842f)));
        const float streak=oceanGust(lanes*float2(.0027f,.0063f)+patch*float2(1.28f,-1.57f));
        const float small=oceanGust(drift*.0138f+streak*1.45f);
        const float ripples=mix(streak,small,(1-smoothstep(10.f,58.f,footprint))*.41f);
        const float2 q=xz+patch*float2(155,-100)+ripples*float2(13,17);
        float2 slope=0;
        for (int i=0;i<8;i++) {
            const float3 wave=tailfinWaves[i];
            const float2 d=float2(cos(wave.y),sin(wave.y));
            const float k=6.28318530718f/wave.x;
            slope+=d*(cos(dot(q,d)*k-time*sqrt(9.81f*k))*wave.z
                *(1-smoothstep(.16f*wave.x,.54f*wave.x,footprint)));
        }
        const float2 chop=float2(oceanGust(xz*.071f-time*float2(.17f,.12f)),
                                oceanGust(lanes*float2(.065f,.104f)+71.f))-.5f;
        slope+=chop*(1-smoothstep(3.f,15.f,footprint))*.16f;
        const float3 n=normalize(float3(slope.x*state,1.f,slope.y*state));
        const float3 sun=sunColor*smoothstep(-.005f,.07f,sunDir.y);
        const float3 upLight=sun*max(sunDir.y,0.f)+skyColor*.76f;
        const float bed=max(-h,10.f)*(patch*.56f+.72f)+3.5f;
        const float3 deep=mix(oceanSRGB(float3(22,54,60)/255.f),oceanSRGB(float3(36,75,80)/255.f),patch);
        const float3 shallow=mix(oceanSRGB(float3(40,64,67)/255.f),oceanSRGB(float3(56,77,76)/255.f),patch);
        const float3 scatter=mix(oceanSRGB(float3(35,68,76)/255.f),oceanSRGB(float3(56,116,119)/255.f),patch)*.13f;
        const float sediment=smoothstep(-.006f,.044f,imagery.g-.72f*imagery.b);
        const float3 lakeBody=mix(oceanSRGB(float3(16,50,66)/255.f),oceanSRGB(float3(53,78,67)/255.f),sediment)
            *(patch*.46f+.77f);
        const float3 body=(mix(mix(deep,shallow,exp(float3(-.32f,-.145f,-.105f)*bed)),lakeBody,lake)+scatter)*upLight
                          *((ripples*.16f+.92f)*(patch*.29f+.85f));
        const float3 reflected=reflect(-view,n);
        const float alignment=max(dot(reflected,sunDir),0.f);
        const float3 sky=mix(mix(horizon,warm,pow(alignment,2.8f)),skyColor,smoothstep(0.f,.6f,reflected.y))*.92f;
        const float ndv=clamp(dot(n,view),.025f,1.f);
        const float fresnel=pow(1.f-ndv,5.f)*.96f+.0204f;
        const float moon=1-smoothstep(-.19f,-.07f,sunDir.y);
        const float3 key=sunDir.y<-.07f ? normalize(float3(-.53f,.29f,-.795f)) : sunDir;
        const float3 halfDir=normalize(view+key);
        const float ndh=clamp(dot(n,halfDir),.01f,1.f);
        const float variance=state*.031f+.009f+wet*.012f;
        const float distribution=exp(-(1.f/(ndh*ndh)-1.f)/variance)/(variance*3.14159265f);
        const float specF=pow(1.f-clamp(dot(view,halfDir),0.f,1.f),5.f)*.98f+.0204f;
        const float glitter=mix(.58f,1.53f,smoothstep(.19f,.86f,ripples*.68f+patch*.32f));
        const float glint=distribution*specF*glitter/(ndv*3.6f+.22f);
        const float foamNoise=oceanNoise(xz*.019f-time*float2(.086f,.025f));
        const float caps=smoothstep(.86f,.99f,foamNoise)*smoothstep(.89f,1.8f,state)*.22f
                         *(1-smoothstep(14.f,68.f,footprint));
        return mix(mix(body,sky,fresnel)+(sun+float3(.029f,.052f,.092f)*moon)*(glint*1.26f/(glint*.34f+1.f)),upLight*.78f,caps);
    }
    """
}

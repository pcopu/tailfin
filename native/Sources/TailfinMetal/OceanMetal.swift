// Local, opt-in subset of the MIT Tailfin coast and temperate ocean shading.
import TailfinCore

enum OceanMetal {
    static var source:String {
        let tuple=TailfinOceanWaves
        return "constant float3 tailfinWaves[8]={"+tuple+"};\n"+body
    }
    private static let TailfinOceanWaves=OceanSurface.swells.map {"float3(\($0.x)f,\($0.y)f,\($0.z)f)"}.joined(separator:",")
    private static let body="""
    float2 oceanCoast(float h,float land,float3 c,float3 ref,float tropical) {
        const float evidence=smoothstep(.002f,.042f,min(c.b,c.g)-c.r*1.09f);
        const float navy=smoothstep(.16f,.41f,(c.b-max(c.r,c.g))/(c.b+.004f))
            *smoothstep(.004f,.012f,c.b)*(1-smoothstep(.04f,.12f,c.r));
        const float signal=max(evidence,navy);
        const float cyan=smoothstep(.04f,.16f,min(c.b,c.g)-c.r);
        const float blue=smoothstep(.002f,.022f,ref.b-ref.r)*(1-smoothstep(.006f,.034f,ref.r));
        const float offshore=max(blue,1-smoothstep(.006f,.032f,max(ref.g,ref.r)))
            *(1-smoothstep(.002f,.018f,c.g-c.b))*(1-smoothstep(.04f,.16f,c.r-c.b));
        const float lagoon=max(max(navy,cyan),offshore)*tropical*(1-smoothstep(58.f,148.f,h));
        const float edge=land+(1-signal-.5f)*.38f;
        return float2(max(1-smoothstep(.16f,.84f,edge),max((1-smoothstep(2.f,12.f,h))*signal,lagoon)),evidence);
    }
    // Local imagery supplies the mid field. No surveyed mask, bridge, or regional tropical metadata.
    float2 oceanPartition(float h,float slope,float3 c,float2 coast,float tropical) {
        const float luma=dot(c,float3(.2126f,.7152f,.0722f));
        const float maximum=max(c.r,max(c.g,c.b));
        const float chroma=(maximum-min(c.r,min(c.g,c.b)))/max(maximum,.005f);
        const float snow=smoothstep(.24f,.52f,luma)*(1-smoothstep(.14f,.36f,chroma))*smoothstep(820.f,1520.f,h);
        const float inland=(1-coast.x)*smoothstep(.993f,.9998f,slope)*coast.y*smoothstep(1.f,9.f,h)
                          *(1-smoothstep(.12f,.26f,luma))*(1-snow);
        const float deck=smoothstep(.034f,.107f,c.r)*(1-smoothstep(.012f,.055f,c.g-c.r))*(1-smoothstep(.02f,.09f,c.b-c.r));
        const float structures=deck*(1-coast.y)*(1-tropical);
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
    struct OceanOptics { float3 body,sky,ray,normal,glint,foamLight;float fresnel,foam; };
    OceanOptics oceanColor(float2 xz,float h,float3 view,float footprint,float time,float wind,float wet,float lake,float3 imagery,float3 reference,float3 nearReference,float3 survey,float tropical,
                      float3 sunDir,float3 sunColor,float3 horizon,float3 warm,float3 skyColor,
                      float bank=0.f,float trust=0.f,float sunlight=1.f,bool mapped=false) {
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
        const bool modulateSun=mapped || sunlight<1.f;
        const float3 sun=(modulateSun ? sunColor*sunlight:sunColor)*smoothstep(-.005f,.07f,sunDir.y);
        const float3 upLight=sun*max(sunDir.y,0.f)+skyColor*.76f;
        const float depth=mapped ? mix(max(-h,10.f),bank*.13f+.85f,trust):max(-h,10.f);
        const float bed=depth*(patch*.56f+.72f)+(1.f-tropical)*3.5f;
        const float3 open=mix(oceanSRGB(float3(22,54,60)/255.f),oceanSRGB(float3(36,75,80)/255.f),patch);
        const float3 deep=mix(open,mix(oceanSRGB(float3(6,52,80)/255.f),oceanSRGB(float3(16,80,96)/255.f),patch),tropical);
        const float3 shallows=mix(oceanSRGB(float3(40,64,67)/255.f),oceanSRGB(float3(56,77,76)/255.f),patch);
        const float3 shallow=mix(shallows,mix(oceanSRGB(float3(41,82,83)/255.f),oceanSRGB(float3(68,135,126)/255.f),patch),tropical);
        const float regional=smoothstep(.024f,.14f,min(reference.g,reference.b)-reference.r);
        const float local=smoothstep(.024f,.14f,min(nearReference.g,nearReference.b)-nearReference.r);
        const float reef=smoothstep(.024f,.14f,min(imagery.g,imagery.b)-imagery.r);
        constexpr float3 shoalWeights=float3(-.36f,.71f,.29f);
        const float sand=dot(imagery,shoalWeights),basin=dot(survey,shoalWeights);
        const float surrounding=smoothstep(.054f,.26f,basin);
        const float cloud=smoothstep(.36f,.79f,nearReference.r)*(1-local)*(1-reef);
        const float bar=smoothstep(.045f,.23f,sand)*max(surrounding,max(reef,local));
        const float depthTint=mix(sand,basin,cloud*.9f)*1.88f+(patch-.5f)*.11f;
        const float3 pigment=mix(oceanSRGB(float3(0,100,131)/255.f),oceanSRGB(float3(25,199,192)/255.f),smoothstep(.06f,.74f,depthTint));
        const float3 palette=mix(pigment,oceanSRGB(float3(160,226,214)/255.f),smoothstep(.44f,1.25f,depthTint));
        const float contrast=clamp((sand-dot(nearReference,shoalWeights))*1.2f,-.26f,.23f);
        const float3 sandBars=palette*(contrast*(1-cloud)+1)*float3(.86f,.8f,.92f);
        const float bathymetry=max(bar,reef*.9f)*.9f+regional*.1f;
        const float3 coral=mix(deep*float3(.84f,.96f,1.25f),sandBars,bathymetry);
        const float coastal=smoothstep(.014f,.083f,survey.g-survey.r)*(1-smoothstep(.07f,.2f,survey.r));
        const float3 volume=mix(deep,shallow,exp(float3(-.32f,-.145f,-.105f)*bed));
        const float3 minerals=mix(volume,mix(oceanSRGB(float3(21,57,65)/255.f),oceanSRGB(float3(53,88,78)/255.f),patch),coastal*.31f);
        const float nearBank=(1.f-smoothstep(0.f,mix(53.f,196.f,patch),bank))*trust;
        const float3 reefWater=mapped ? mix(coral,mix(oceanSRGB(float3(17,102,133)/255.f),
            oceanSRGB(float3(32,130,138)/255.f),patch),nearBank*.27f*(1.f-bathymetry)):coral;
        const float3 seawater=mix(minerals,reefWater,tropical);
        const float3 scatter=mix(oceanSRGB(float3(35,68,76)/255.f),oceanSRGB(float3(56,116,119)/255.f),patch)*(1.f-tropical)*(mapped ? (1.f-smoothstep(50.f,520.f,bank))*trust*(1.f-lake)*.19f+.13f:.13f);
        const float sediment=smoothstep(-.006f,.044f,survey.g-.72f*survey.b);
        const float3 lakeBody=mix(oceanSRGB(float3(16,50,66)/255.f),oceanSRGB(float3(53,78,67)/255.f),sediment)
            *(patch*.46f+.77f);
        const float3 body=(mix(seawater,lakeBody,lake)+scatter)*upLight
                          *((ripples*.16f+.92f)*(patch*.29f+.85f));
        const float3 reflected=reflect(-view,n);
        const float alignment=max(dot(reflected,sunDir),0.f);
        const float3 sky=mix(mix(horizon,warm,pow(alignment,2.8f)),skyColor,smoothstep(0.f,.6f,reflected.y))*(modulateSun ? mix(.61f,.92f,sunlight):.92f);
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
        const float caps=smoothstep(.86f,.99f,foamNoise)*smoothstep(.89f,1.8f,state)*.22f;
        const float surfBand=max(regional,local)*(1-reef)*tropical*(1-surrounding*.75f);
        const float crest=surfBand*smoothstep(.36f,.71f,min(imagery.r,imagery.g))*(1-cloud)*(foamNoise*.35f+.61f);
        const float runup=bank+ripples*10.f-foamNoise*14.f;
        const float breaker=mapped ? smoothstep(.22f,.83f,foamNoise*.58f+patch*.42f)
            *(1.f-smoothstep(6.f,state*23.f+24.f,runup))*(cos(runup*.35f+time*1.25f)*.38f+.62f)
            *trust*(1.f-lake):0.f;
        const float foam=(breaker*(tropical*.22f+.13f)+caps+crest)*(1-smoothstep(14.f,68.f,footprint));
        const float3 envRay=normalize(mix(float3(-view.x,view.y,-view.z),reflected,.49f));
        return {body,sky,envRay,n,(sun+float3(.029f,.052f,.092f)*moon*(modulateSun ? sunlight:1.f))*(glint*1.26f/(glint*.34f+1.f)),upLight*.78f,fresnel,foam};
    }
    float3 oceanComposite(OceanOptics water,float3 environment) {
        return mix(mix(water.body,environment,water.fresnel)+water.glint,water.foamLight,water.foam);
    }
    """
}

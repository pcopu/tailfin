// Original Tailfin land-only material and topographic response for the opt-in HDR surface.
enum TerrainBiomeMetal {
    static func admitsGeometricBump(fixed:Bool,rolling:Bool)->Bool {fixed != rolling}
    static let noise="""
    float tbHash(float2 p) {
        float2 q=p-floor(p/512.f)*512.f;
        float3 a=fract(q.xyx*.1031f);
        a+=dot(a,a.yzx+33.33f);
        return fract((a.x+a.y)*a.z);
    }
    float tbNoise(float2 p) {
        float2 i=floor(p),f=fract(p);float2 u=f*f*f*(f*(f*6.f-15.f)+10.f);
        return mix(mix(tbHash(i),tbHash(i+float2(1,0)),u.x),mix(tbHash(i+float2(0,1)),tbHash(i+1.f),u.x),u.y);
    }
    float tbFbm(float2 p) {
        float sum=0.f,a=.54f,norm=0.f;
        for(uint i=0;i<3;++i) {
            sum+=tbNoise(p)*a;norm+=a;
            p=float2(p.x*1.6f-p.y*1.2f+13.7f,p.x*1.2f+p.y*1.6f-9.3f);a*=.48f;
        }
        return sum/norm;
    }
    """
    static let source="struct TerrainBiomeUniform {float4 sun,sky,horizon,flash,thermal;};\n"+noise+"\n"+"""
    float3 tbColor(uint rgb) {
        float3 s=float3((rgb>>16)&255u,(rgb>>8)&255u,rgb&255u)/255.f;
        return select(pow((s+.055f)/1.055f,float3(2.4f)),s/12.92f,s<=.04045f);
    }
    float3 biomeLand(float3 p,float terrainH,float3 photo,float3 n,float3 eye,float3 up,float3 sun,float tropical,float rain,
    #ifdef TAILFIN_PAIRED_LAND_LIGHT
                     float shadow,float2 satGrad,float4 waterClass,TerrainBiomeUniform u,float3 geometricNormal
    #ifdef TAILFIN_RIDGE_PHOTO_LAND_MATERIAL
                     ,float3 authoredLand
    #endif
                     ) {
    #else
                     float shadow,float2 satGrad,float4 waterClass,constant TerrainBiomeUniform &u
    #ifdef TAILFIN_TIER_GEOMETRIC_BUMP
                     ,float3 geometricNormal
    #endif
                     ) {
    #endif
        const float3 lumaW=float3(.2126f,.7152f,.0722f);
        float3 raw=clamp(photo*float3(1.07f,1.035f,1.02f),0.f,1.f);
        float3 rgb=mix(raw,float3(dot(raw,lumaW)),mix(.26f,.12f,tropical));
        const float slope=clamp(n.y,0.f,1.f),h=terrainH;
        const float2 xz=p.xz;
        float dist=length(eye-p),near=1.f-smoothstep(12000.f,42000.f,dist),mid=1.f-smoothstep(22000.f,88000.f,dist);
        float a=tbFbm(xz*.0045f+float2(3.7f,-5.1f)),b=tbNoise(xz*.022f+float2(-8.2f,6.4f)),c=tbNoise(xz*.068f+float2(11.3f,-9.7f));
        float rm=1.f-abs(2.f*tbNoise(xz*.0092f+float2(4.1f,-2.7f))-1.f);
        float rd=1.f-abs(2.f*tbNoise(xz*.026f+float2(-7.3f,5.9f))-1.f);
        float rf=1.f-abs(2.f*tbNoise(xz*.064f+float2(9.4f,-6.2f))-1.f);
        float strata=smoothstep(.24f,.76f,sin(h*.115f+rm*3.4f+a*2.6f)*.5f+.5f);
        float luma=dot(rgb,lumaW),mx=max(rgb.x,max(rgb.y,rgb.z)),mn=min(rgb.x,min(rgb.y,rgb.z));
        float snow0=smoothstep(.24f,.52f,luma)*(1.f-smoothstep(.14f,.36f,(mx-mn)/max(mx,.005f)))*smoothstep(820.f,1520.f,h);
        float cliffs=(1.f-smoothstep(.42f,.68f,slope))*smoothstep(.42f,.76f,rd)*mid;
        float snow=snow0*(1.f-cliffs*.62f),inland=waterClass.x;
        float rock=(1.f-smoothstep(.6f,.86f,slope))*(1.f-snow)*(1.f-inland);
        float forest=smoothstep(.006f,.042f,rgb.y-max(rgb.x,rgb.z)*.88f)*((1.f-smoothstep(.03f,.24f,luma))*.65f+.35f)*(1.f-snow)*(1.f-inland)*(1.f-rock*.7f);
        float ca=tbNoise(xz*.048f+float2(2.3f,8.1f)),cb=tbNoise(xz*.108f+float2(-6.4f,3.7f));
        float canopy=ca*.6f+cb*.4f*near,reliefRock=rm*rm*.38f+rd*rd*.32f+strata*.18f+rf*.12f*near;
        float crevasse=pow(rd*.62f+rf*.38f*near,2.2f);
        float relief=mix(mix(mix(a*.42f+b*.34f+c*.24f*near,canopy,forest),reliefRock,rock),crevasse,snow*.75f)+luma*.62f;
        float bump=mix(mix(.11f,.18f,forest),.34f,max(rock,snow*.48f))*mid*(1.f-inland);
        const float3 px=dfdx(p),py=dfdy(p);
        #if defined(TAILFIN_PAIRED_LAND_LIGHT) || defined(TAILFIN_TIER_GEOMETRIC_BUMP)
        // The original Basic node uses the rasterized flat triangle normal
        // for procedural bump, not the separately sampled DEM macro normal.
        const float3 reliefBase=geometricNormal;
        #else
        const float3 reliefBase=n;
        #endif
        float3 bx=cross(py,reliefBase),by=cross(reliefBase,px);
        float determinant=dot(px,bx);
        float3 d=sign(determinant)*(bx*(dfdx(relief)*bump)+by*(dfdy(relief)*bump))/max(abs(determinant),1.e-7f);
        float len=length(d);d*=min(len,1.1f)/max(len,1.e-6f);
        float micro=clamp(dot(normalize(reliefBase-d),up)*.18f+.91f,.66f,1.16f);
        float perturbX=(rd-.5f)*.34f+(strata-.5f)*.24f*rock+(canopy-.5f)*.28f*forest+(b-.5f)*.18f-satGrad.x*1.35f;
        float perturbZ=(rm-.5f)*.30f+(rf-.5f)*.2f*near+(ca-.5f)*.26f*forest+(a-.5f)*.18f-satGrad.y*1.35f;
        float3 normal=normalize(n+float3(perturbX,0,perturbZ)*mix(mix(mix(.28f,.38f,forest),.64f,rock),.36f,snow)*mid);
        float shore=(1.f-smoothstep(0.f,4.5f,h+(a-.5f)*2.2f))*smoothstep(-.7f,.15f,h);
        float wet=max(rain,shore*.74f)*(1.f-snow*.92f)*(1.f-inland);
        // Only the photographed dry-land material gets the alternate tint.
        // Snow, forest, roughness, luma relief, satGrad and shore still use
        // the coarse photo and height grid, exactly as before.
        #ifdef TAILFIN_RIDGE_PHOTO_LAND_MATERIAL
        const float3 materialPaint=authoredLand;
        #else
        const float3 materialPaint=rgb;
        #endif
        float3 cliff=mix(tbColor(0x35393f),tbColor(0x575856),strata),ice=mix(materialPaint,tbColor(0xb9d2ea),.24f);
        float3 albedo=mix(mix(materialPaint,cliff,snow0*cliffs*.58f),ice,snow*(1.f-crevasse)*mid*.42f)
            *mix(1.f,.68f,wet)*mix(1.f,.9f,-(micro-1.f));
        float mod=mix(mix(mix(.9f,1.1f,b*.45f+a*.35f+c*.2f),mix(.88f,1.12f,canopy),forest),mix(.84f,1.15f,strata*.55f+rd*.45f),rock);
        albedo*=mix(1.f,mod,mid*.72f*(1.f-inland)*(1.f-snow*.65f));
        if(waterClass.y>0.f) {
            const float3 asphalt=mix(float3(.071,.079,.089),float3(.21,.203,.19),c);
            albedo=mix(albedo,mix(asphalt,rgb,waterClass.w*.53f),waterClass.y);
        }
        float rough=clamp(mix(mix(mix(mix(.95f,.92f,forest),.86f,rock),.93f,snow),.22f,wet*.82f),.08f,.96f);
        rough=mix(rough,.07f,inland);
        float3 view=(eye-p)/max(dist,.001f),halfVec=normalize(sun+view);
        float rawCos=dot(normal,sun), ndh=max(dot(normal,halfVec),0.f),ndv=clamp(dot(normal,view),.02f,1.f);
        float solarCos=mix(mix(max(rawCos,0.f),max(rawCos*.9f+.1f,0.f),.28f),max(rawCos*.84f+.16f,0.f),snow*.34f);
        float ao=mix(mix(.78f,1.f,smoothstep(0.f,1200.f,h))*mix(.82f,1.f,slope),.95f,snow*.72f);
        float3 diffuse=albedo*u.sun.xyz*solarCos*shadow*mix(1.16f,.82f,smoothstep(.3f,.85f,sun.y));
        float3 bounce=mix(tbColor(0x2d332c),tbColor(0x7ba0c8),snow)*u.sky.xyz;
        float3 hemi=mix(bounce,mix(u.sky.xyz,u.horizon.xyz,.23f)*mix(.89f,1.23f,snow),normal.y*.5f+.5f);
        float3 ambient=mix(albedo,sqrt(max(albedo,0.f))*.61f,.27f)*hemi*ao*mix(.86f,1.1f,snow);
        // Mapped inland water reduces material wetness above, but still
        // contributes to the original shared surface Fresnel and specular.
        const float wetOrWater=clamp(max(wet,inland),0.f,1.f);
        float fifth=pow(1.f-ndv,5.f),fresnel=mix(clamp(mix(.008f,.048f,fifth),.008f,.05f),mix(.02f,.62f,fifth),wetOrWater);
        float spec=pow(ndh,mix(14.f,180.f,1.f-rough))*fresnel*mix(.012f,2.1f,wetOrWater)*(1.f-snow);
        spec+=snow*smoothstep(.84f,.98f,b)*pow(ndh,240.f)*.14f;
        float3 delta=p-u.flash.xyz;
        float3 flash=albedo*tbColor(0xb8d4ff)*(u.flash.w/(dot(delta,delta)/40000000.f+1.f))*(.32f+.68f*slope);
        return (diffuse+ambient+spec*u.sun.xyz*shadow+flash)*mix(1.f,micro,.78f);
    }
    float3 thermalBasin(float2 p,float3 rgb,float3 lit,float3 view,float3 illumination,float footprint,float elapsed,float wind) {
        float range=length(p),near=1.f-smoothstep(3.f,17.f,footprint);
        float luma=dot(rgb,float3(.213f,.715f,.072f)),micro=tbFbm(p*.77f)-.5f;
        float pool=smoothstep(-.025f,.24f,(rgb.y-rgb.x)/max(rgb.y,.035f))*(1.f-smoothstep(51.f,66.f,range));
        float edge=clamp(luma*1.24f+range*.0087f-.124f+micro*.036f,0.f,1.f);
        float3 depth=mix(float3(.001,.05,.212),float3(.003,.422,.46),smoothstep(.268f,.69f,edge));
        float3 blue=mix(depth,float3(.289,.57,.185),smoothstep(.585f,1.f,edge))*illumination+lit*.12f;
        float warmth=(rgb.x-rgb.z)/(luma+.08f);
        float cover=smoothstep(-.009f,.196f,warmth+micro*.058f)*(1.f-smoothstep(74.f,157.f,range));
        float3 ochre=mix(float3(.569,.112,.011),float3(.95,.342,.026),smoothstep(.22f,.62f,luma));
        float rim=smoothstep(.41f,.67f,luma)*(1.f-smoothstep(48.f,63.f,range));
        float3 mat=mix(ochre,float3(.86,.552,.076),rim)*illumination*(luma*1.31f+.31f+micro*.24f);
        float3 water=mix(mix(lit,mat,cover*.88f),blue,pool);
        float2 breeze=float2(.84,.54)*clamp(wind,.35f,2.2f),ray=view.xz/max(view.y,.16f);
        float mist=0.f;
        for(uint i=0;i<3;++i) {
            float h=i==0u ? 3.f : i==1u ? 10.f : 19.f;
            float2 q=p+ray*h-breeze*(h*1.9f),drift=q-breeze*(elapsed*(1.7f+h*.048f));
            float curl=tbFbm(drift*.043f+h*2.5f),billows=tbFbm(drift*.103f+curl*2.8f+h*19.f);
            float flecks=tbNoise(drift*.68f+billows*4.f);
            float density=smoothstep(.43f,.75f,curl*.53f+billows*.37f+flecks*.1f);
            float heat=1.f-smoothstep(12.f,55.f+h*.8f,length(q));
            float vent=1.f-smoothstep(10.f,46.f+h*.6f,length(q-float2(102,-134)));
            mist+=density*(heat*.075f+vent*.34f)*(1.18f-h*.029f);
        }
        return mix(lit,mix(water,illumination*float3(.69,.795,.81),mist),near);
    }
    #define TERRAIN_BIOME_ARGS ,constant TerrainBiomeUniform &biomeSky [[buffer(13)]],texture2d<float> baseAtlas [[texture(18)]],texture2d<float> atlasMid [[texture(19)]],texture2d<float> atlasDetail [[texture(20)]]
    """
    static let disabled="""
    #define TERRAIN_BIOME_ARGS
    """
}

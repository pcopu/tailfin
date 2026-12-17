// Visible terrain aerial-perspective math from Felix Yang's MIT Tailfin.
// Equivalent to createAerialPerspectiveFn with the no-disc/no-cirrus sky lookup.
enum TerrainAerialMetal {
    enum Admission:Equatable {case inactive,bind,refuse}
    static func admitsFixedCascade(farPair:Bool,midPair:Bool,detailPair:Bool,rolling:Bool,clipmap:Bool)->Bool {
        farPair && midPair && detailPair && !rolling && !clipmap
    }
    static func admitsCohesiveCascade(farPair:Bool,midPair:Bool,detailPair:Bool,sealedRolling:Bool,clipmap:Bool)->Bool {
        farPair && midPair && detailPair && sealedRolling && !clipmap
    }
    static func admitsAnalyticPolar(known:Bool,clipmap:Bool,far:Int?,mid:Int?,detail:Int?)->Bool {
        known && clipmap && far==256 && mid==256 && detail==256
    }
    static func admitsSourceAlpine(phase:Bool,material:Bool,dense:Bool,photo:Bool)->Bool {
        phase && material && dense && photo
    }
    static func admitsLive(hdr:Bool,originalClouds:Bool,localPair:Bool,proceduralHorizon:Bool,
                           fixedCascade:Bool=false,cohesiveCascade:Bool=false,analyticPolar:Bool=false,
                           mapzenElevation:Bool=false,sourceAlpine:Bool=false)->Bool {
        hdr && originalClouds && (localPair || fixedCascade || cohesiveCascade || analyticPolar || mapzenElevation || sourceAlpine) && !proceduralHorizon
    }

    static func admitsMapzen(curved:Bool,measured:Bool,stream:Bool,otherSource:Bool)->Bool {
        curved && measured && stream && !otherSource
    }

    static func admitsCity(liveAerial:Bool,localVectors:Bool,hasBuildings:Bool,drawsBuildings:Bool)->Bool {
        liveAerial && localVectors && hasBuildings && drawsBuildings
    }

    /// Aerial extinction integrates the actual current fragment/eye path.
    /// It does not read either terrain texture or absolute geographic origin,
    /// so the aperture is valid during an existing finite paired crossfade.
    /// Frozen evidence retains the tighter unchanged/no-blend contract.
    static func admission(live:Bool,hdr:Bool,paired:Bool,visibleLand:Bool,blending:Bool)->Admission {
        if live && !hdr {return .inactive}
        guard hdr,paired,live || (visibleLand && !blending) else {return .refuse}
        return .bind
    }
    static let math = """
struct TerrainAerial {float4 camera,sun,solar,zenith,mid,horizon,warm,base;};
float3 terrainAerialLimb(float3 ray,constant TerrainAerial &u) {
    const float3 dir=normalize(ray);
    const float limb=dir.y+u.horizon.w,up=max(limb,0.f);
    const float high=smoothstep(3000.f,12000.f,u.camera.y);
    const float towardMid=1.f-exp(-up*(high*9.8f+9.2f)),towardZenith=pow(clamp(up,0.f,1.f),.53f);
    const float cosine=dot(dir,u.sun.xyz),positive=max(cosine,0.f),cover=u.sun.w;
    const float warm=pow(clamp(cosine*.5f+.5f,0.f,1.f),3.8f)*(1.f-smoothstep(0.f,.23f,up))*(1.f-cover*.84f);
    const float band=(1.f-smoothstep(0.f,.062f,up))*smoothstep(-.07f,0.f,limb)*high*(1.f-cover*.72f);
    const float anti=pow(clamp(-cosine*.5f+.5f,0.f,1.f),2.4f)*(1.f-smoothstep(0.f,.24f,up))
        *(1.f-smoothstep(.12f,.46f,u.sun.y))*(1.f-cover);
    const float day=smoothstep(-.145f,.05f,u.sun.y);
    const float3 horizon=mix(u.horizon.xyz,u.warm.xyz,warm)+float3(.18f,.38f,.48f)*(band*.14f*day)
        +float3(.12f,.05f,.14f)*(anti*.35f*day);
    float3 sky=mix(mix(horizon,u.mid.xyz,towardMid),u.zenith.xyz,towardZenith);
    sky=mix(sky,u.horizon.xyz*.5f+u.base.xyz*.34f,smoothstep(0.f,.16f,-limb));
    const float mie=pow(positive,12.f)*.13f+pow(positive,145.f)*.72f+pow(positive,1700.f)*1.1f;
    return sky+u.solar.xyz*(mie*mix(1.34f,.72f,smoothstep(.05f,.48f,up))*u.solar.w*smoothstep(-.06f,.02f,limb));
}
float terrainAerialColumn(float alt,float vertical,float scale) {
    return exp(-alt/scale)*(1.f-exp(-vertical/scale))*scale/vertical;
}
float3 terrainAerial(float3 surface,float3 point,constant TerrainAerial &u,float apron) {
    // This synthetic continuation deliberately does not participate in the
    // paired surface experiment. It lacks independently matched terrain data.
    if(apron>.5f) return surface;
    const float3 toFrag=point-u.camera.xyz;
    const float dist=length(toFrag),alt=max(0.f,point.y),vertical=max(1.f,u.camera.y-alt);
    const float3 ray=toFrag/max(dist,.001f);
    const float rayleigh=terrainAerialColumn(alt,vertical,8200.f),mie=terrainAerialColumn(alt,vertical,1500.f);
    const float3 extinction=(float3(.38f,.72f,1.42f)*rayleigh+mie*1.75f)*u.camera.w
        *(smoothstep(10000.f,65000.f,dist)*.67f+1.08f);
    const float3 transmission=exp(-extinction*dist);
    const float3 limb=terrainAerialLimb(float3(ray.x,max(ray.y,-u.horizon.w-.008f),ray.z),u);
    const float ground=length(float2(toFrag.x,toFrag.z));
    const float3 near=mix(u.mid.xyz,limb,.35f)*.68f;
    const float3 inscatter=mix(near,limb,smoothstep(9000.f,104000.f,ground));
    return mix(inscatter,surface,transmission*(1.f-smoothstep(44000.f,138000.f,ground)));
}
"""
    // Do not inject the broad TERRAIN_AERIAL macro for strict dry terrain.
    // This signature carries the exact existing transport only to the
    // admitted dry fragment, after its material and before HDR composition.
    static let strictDrySource = math + "\n" + """
    #define TAILFIN_STRICT_DRY_AERIAL 1
    #define STRICT_DRY_AERIAL_ARGS ,constant TerrainAerial &strictDryAir [[buffer(17)]]
    """
    static let strictDryDisabled="#define STRICT_DRY_AERIAL_ARGS"
    static let enabled = math + "\n" + """
    #define TERRAIN_AERIAL_ARGS ,constant TerrainAerial &tailfinAerial [[buffer(17)]]
    #define TERRAIN_AERIAL(color,s) terrainAerial(color,s.world,tailfinAerial,s.coastal.z)
    """
    static let disabled = """
    #define TERRAIN_AERIAL_ARGS
    #define TERRAIN_AERIAL(color,s) (color)
    """
}

#if os(macOS)
import Metal
import TailfinCore

extension TerrainAerialMetal {
    @MainActor static func bind(_ encoder:MTLRenderCommandEncoder,sky:SkyRadiance.Input) {
        func v(_ xyz:SIMD3<Double>,_ w:Double=0)->SIMD4<Float> {SIMD4(SIMD3<Float>(xyz),Float(w))}
        let uniforms=[v(sky.camera,sky.aerial),v(sky.sun,sky.cover),v(sky.sunColor,sky.visibility),
                      v(sky.zenith),v(sky.mid),v(sky.horizon,sky.dip),v(sky.warm),v(sky.cloudBase)]
        uniforms.withUnsafeBytes {encoder.setFragmentBytes($0.baseAddress!,length:$0.count,index:17)}
    }
}
#endif

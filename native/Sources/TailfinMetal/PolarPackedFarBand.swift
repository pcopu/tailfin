// Felix Yang's MIT Tailfin terrain-dem-sampler far height, on analytic cap
// only. This does not extend the admitted geography or create imagery.
import TailfinCore

struct PolarPackedFarBand:Sendable {
    static let side=1024
    let kind:PolarSurface
    let source:SurfaceStream.Snapshot
    let words:[UInt16]

    init(_ kind:PolarSurface,wide:PolarSurface.Wide)throws {
        let ring=wide.rings.far
        guard Self.admits(ring,center:wide.farCenter) else {throw TerrainCascade.Issue.invalid}
        self.kind=kind;source=ring.surface
        words=try PolarPackedMidBand.sourceWords(kind,ring:ring,span:PolarSurface.Wide.farSpan,side:Self.side)
    }

    static func admits(_ ring:TerrainCascade.Ring,center:SIMD2<Double>)->Bool {
        let span=PolarSurface.Wide.farSpan
        return ring.mesh.origin==center-SIMD2(repeating:span/2) && PolarPackedMidBand.admits(ring,span:span)
    }

    func matches(_ kind:PolarSurface,wide:PolarSurface.Wide)->Bool {
        self.kind==kind && Self.admits(wide.rings.far,center:wide.farCenter) &&
            words.count==Self.side*Self.side*4 && PolarBandReuse.matches(source,ring:wide.rings.far)
    }

    static func updates(from old:PolarSurface.Wide,to next:PolarSurface.Wide,rebuild:Bool)->Bool {
        rebuild || old.farCenter != next.farCenter || !PolarBandReuse.matches(old.rings.far.surface,ring:next.rings.far)
    }
}

enum PolarPackedFarShader {
    static let slot=21,phaseSlot=24
    static let source="""
    #define TAILFIN_POLAR_PACKED_FAR 1
    #define POLAR_PACKED_FAR_PHASE ,constant float2 &polarShelfPhase [[buffer(24)]]
    #define POLAR_PACKED_FAR_VT ,texture2d<float> polarPackedFarDEM [[texture(21)]] POLAR_PACKED_FAR_PHASE
    float4 polarPackedFarSample(float2 xz,float4 grid,texture2d<float> dem,float2 shelfPhase) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uvRaw=(xz-grid.xy)*(1.f/(grid.z*(grid.w-1.f)));
        const float2 uv=clamp(uvRaw,.0005f,.9995f);
        const float2 centered=abs(uvRaw-.5f)*2.f;
        const float edge=mix(max(centered.x,centered.y),length(centered),.65f);
        const float inBase=1.f-smoothstep(.76f,.96f,edge);
        const float4 base=dem.sample(linear,uv*(1023.f/1024.f)+(.5f/1024.f),level(0));
        const float q00=dem.sample(linear,float2(.25f,.25f),level(0)).r;
        const float q10=dem.sample(linear,float2(.75f,.25f),level(0)).r;
        const float q01=dem.sample(linear,float2(.25f,.75f),level(0)).r;
        const float q11=dem.sample(linear,float2(.75f,.75f),level(0)).r;
        const float inland=smoothstep(-12.f,4.f,min(min(q00,q10),min(q01,q11)));
        const float outerFbm=tbFbm((xz+shelfPhase)*.000042f+float2(1.9f,-2.7f));
        const float outerDecay=1.f-smoothstep(.94f,1.65f,edge);
        const float outerShelf=mix(14.f,18.f+outerFbm*135.f,outerDecay);
        const float outer=mix(-46.f,outerShelf,inland);
        return mix(float4(outer,0.f,0.f,smoothstep(-1.f,1.f,outer)),base,inBase);
    }
    float polarPackedFarHeight(float2 xz,float4 grid,texture2d<float> dem,float2 shelfPhase) {
        return polarPackedFarSample(xz,grid,dem,shelfPhase).x;
    }
    #ifdef TAILFIN_POLAR_PACKED_WATER
    float4 polarPackedWetLevel(float2 xz,float4 bounds,texture2d<float> dem) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=clamp((xz-bounds.xy)*bounds.z,.0008f,.9992f);
        const float2 centered=dem.get_width()==1536u ? uv*(1535.f/1536.f)+(.5f/1536.f):uv*(1023.f/1024.f)+(.5f/1024.f);
        return dem.sample(linear,centered,level(0));
    }
    #endif
    """
    static let disabled="#define POLAR_PACKED_FAR_VT\n#define POLAR_PACKED_FAR_PHASE"
}

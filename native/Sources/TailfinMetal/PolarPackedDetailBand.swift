// Original 1536² analytic detail DEM, independent of terrain collision/RGB.
import TailfinCore

struct PolarPackedDetailBand:Sendable {
    static let side=1536
    let kind:PolarSurface
    let profile:SurfaceDetail.Profile
    let source:SurfaceStream.Snapshot
    let words:[UInt16]

    init(_ kind:PolarSurface,wide:PolarSurface.Wide)throws {
        guard let profile=wide.nearProfile,let ring=wide.rings.detail,
              Self.admits(ring,profile:profile,center:wide.nearCenter)
        else {throw TerrainCascade.Issue.invalid}
        self.kind=kind;self.profile=profile;source=ring.surface
        words=try PolarPackedMidBand.sourceWords(kind,ring:ring,span:Double(profile.window),side:Self.side)
    }

    static func admits(_ ring:TerrainCascade.Ring,profile:SurfaceDetail.Profile,center:SIMD2<Double>)->Bool {
        let span=Double(profile.window)
        return [920,1860,3850,6650,9200,14000,28000].contains(profile.window) &&
            ring.mesh.origin==center-SIMD2(repeating:span/2) &&
            PolarPackedMidBand.admits(ring,span:span)
    }

    func matches(_ kind:PolarSurface,wide:PolarSurface.Wide)->Bool {
        guard self.kind==kind,profile==wide.nearProfile,let ring=wide.rings.detail,
              Self.admits(ring,profile:profile,center:wide.nearCenter) else {return false}
        return words.count==Self.side*Self.side*4 && PolarBandReuse.matches(source,ring:ring)
    }

    static func updates(from old:PolarSurface.Wide,to next:PolarSurface.Wide,rebuild:Bool)->Bool {
        guard !rebuild,old.nearProfile==next.nearProfile,old.nearCenter==next.nearCenter,
              let a=old.rings.detail,let b=next.rings.detail else {return true}
        return !PolarBandReuse.matches(a.surface,ring:b)
    }
}

enum PolarPackedDetailShader {
    static let slot=23
    static let source="""
    #define TAILFIN_POLAR_PACKED_DETAIL 1
    #define POLAR_PACKED_DETAIL_VT ,texture2d<float> polarPackedDetailDEM [[texture(23)]]
    float polarPackedDetailHeight(float2 xz,float4 bounds,texture2d<float> dem) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=clamp((xz-bounds.xy)*bounds.z,.0008f,.9992f);
        return dem.sample(linear,uv*(1535.f/1536.f)+(.5f/1536.f),level(0)).r;
    }
    """
    static let disabled="#define POLAR_PACKED_DETAIL_VT"
}

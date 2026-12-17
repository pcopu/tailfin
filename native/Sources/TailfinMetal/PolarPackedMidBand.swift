// Source 1024² analytic middle DEM. Separate packed visual texture: the
// existing 256² physical grid, photo, and other bands are never resized.
import TailfinCore

struct PolarPackedMidBand:Sendable {
    static let side=1024
    let kind:PolarSurface
    let source:SurfaceStream.Snapshot
    let words:[UInt16]

    init(_ kind:PolarSurface,mid:TerrainCascade.Ring)throws {
        self.kind=kind;source=mid.surface
        words=try Self.sourceWords(kind,ring:mid,span:PolarSurface.Wide.midSpan,side:Self.side)
    }

    static func admits(_ ring:TerrainCascade.Ring,span:Double)->Bool {
        ring.opacity==1 && ring.mesh.count==PolarSurface.side &&
            ring.mesh.spacing==span/Double(PolarSurface.side-1) &&
            ring.surface.level.dem==0 && ring.surface.level.color==0 &&
            ring.surface.mixedLevels==nil && ring.surface.buildings.isEmpty
    }

    static func sourceWords(_ kind:PolarSurface,ring:TerrainCascade.Ring,span:Double,side n:Int)throws->[UInt16] {
        guard admits(ring,span:span) else {throw TerrainCascade.Issue.invalid}
        let cell=span/Double(n-1),origin=ring.mesh.origin
        var raw=[Float]()
        raw.reserveCapacity(n*n)
        for y in 0..<n {
            if y%16==0 {try Task.checkCancellation()}
            let z=origin.y+Double(y)*cell
            for x in 0..<n {
                let wx=origin.x+Double(x)*cell
                raw.append(Float(PolarTerrain.height(north:kind == .arctic,world:SIMD2(wx,z))))
            }
        }
        return try TerrainPackedDEM.pack(raw,size:n,span:span)
    }

    func matches(_ kind:PolarSurface,mid:TerrainCascade.Ring)->Bool {
        self.kind==kind && words.count==Self.side*Self.side*4 && PolarBandReuse.matches(source,ring:mid)
    }
}


enum PolarPackedMidShader {
    static let slot=22
    static let source="""
    #define TAILFIN_POLAR_PACKED_MID 1
    #define POLAR_PACKED_MID_VT ,texture2d<float> polarPackedMidDEM [[texture(22)]]
    float polarPackedMidHeight(float2 xz,float4 bounds,texture2d<float> dem) {
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=clamp((xz-bounds.xy)*bounds.z,.0008f,.9992f);
        return dem.sample(linear,(uv*1023.f+.5f)/1024.f,level(0)).r;
    }
    """
    static let disabled="#define POLAR_PACKED_MID_VT"
}

// Source 1024² analytic middle DEM. Separate packed visual texture: the
// existing 256² physical grid, photo, and other bands are never resized.
import TailfinCore

struct PolarPackedMidBand:Sendable {
    static let side=1024
    let kind:PolarSurface
    let source:SurfaceStream.Snapshot
    let words:[UInt16]

    init(_ kind:PolarSurface,mid:TerrainCascade.Ring)throws {
        let span=PolarSurface.Wide.midSpan,n=Self.side,cell=span/Double(n-1)
        guard mid.opacity==1,mid.mesh.count==PolarSurface.side,
              mid.mesh.spacing==span/Double(PolarSurface.side-1),
              mid.surface.level.dem==0,mid.surface.level.color==0,
              mid.surface.mixedLevels==nil,mid.surface.buildings.isEmpty else {throw TerrainCascade.Issue.invalid}
        let origin=mid.mesh.origin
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
        self.kind=kind;source=mid.surface
        words=try TerrainPackedDEM.pack(raw,size:n,span:span)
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

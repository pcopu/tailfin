import TailfinCore

// Only for a fixed, identical finite terrain pair. The original's normal
// texture in global mode is a different data path and already stays intact.
enum PairedTerrainNormalMetal {
    struct Evidence:Encodable,Sendable {
        let transform="original-browser"
        let scope="finite-paired-land-macro-normal"
        let sampleGrid:Int
        let heightSHA256:String
    }
    static func admits(_ snapshot:SurfaceStream.Snapshot)->Bool {
        let mesh=snapshot.mesh
        return mesh.count==257 && mesh.spacing==85.9375 && mesh.origin==SIMD2(-11000,-11000) &&
            snapshot.level.dem==11 && FlightCapture.Surface(snapshot).heightSHA256==FramedMotion.heightDigest
    }

    // Local original diagnostic: paired terrain.ts central raw-DEM samples
    // and pinned terrain-shader.ts macro normal (including its Y floor).
    // Geometry uses a separate nonnegative, curved position; the normal does
    // not. Do not feed an apron or a blended/pending mesh to this shader.
    static let source="""
    float pairedNormalHeight(float2 xz,float4 grid,device const float* elevations) {
        const float2 st=clamp((xz-grid.xy)/grid.z,0.f,grid.w-1.f);
        const float2 base=min(floor(st),grid.w-2.f),f=st-base;
        const uint n=uint(grid.w),i=uint(base.y)*n+uint(base.x);
        const float a=elevations[i],b=elevations[i+1],c=elevations[i+n],d=elevations[i+n+1];
        return f.x>=f.y ? a+(b-a)*f.x+(d-b)*f.y : a+(d-c)*f.x+(c-a)*f.y;
    }
    float3 pairedTerrainMacroNormal(float2 xz,float4 grid,device const float* elevations) {
        const float2 lo=max(xz-grid.z,grid.xy),hi=min(xz+grid.z,grid.xy+grid.z*(grid.w-1.f));
        const float nx=(pairedNormalHeight(float2(lo.x,xz.y),grid,elevations)
                       -pairedNormalHeight(float2(hi.x,xz.y),grid,elevations))/max(grid.z,hi.x-lo.x);
        const float nz=(pairedNormalHeight(float2(xz.x,lo.y),grid,elevations)
                       -pairedNormalHeight(float2(xz.x,hi.y),grid,elevations))/max(grid.z,hi.y-lo.y);
        const float3 n=normalize(float3(nx,1.f,nz));
        return normalize(float3(n.x,sqrt(max(1.f-n.x*n.x-n.z*n.z,.02f)),n.z));
    }
    #define TAILFIN_PAIRED_TERRAIN_NORMALS 1
    #define PAIRED_TERRAIN_NORMAL_ARGS ,device const float* pairedNormalElevations [[buffer(19)]]
    """
    static let disabled="#define PAIRED_TERRAIN_NORMAL_ARGS\n"

    // A dry-only material reuses the arithmetic without changing the
    // pre-existing fragment bindings or diffuse normal selection macros.
    static var samplingOnly:String {
        source.split(separator:"\n",omittingEmptySubsequences:false)
            .prefix {!$0.hasPrefix("#define ")}.joined(separator:"\n")
    }
}

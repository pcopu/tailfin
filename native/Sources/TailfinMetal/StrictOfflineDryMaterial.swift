import Foundation
import TailfinCore

/// Optional local, explicitly observed ground classes for one immutable strict HDR pair.
/// This is never a source of height, imagery, texture alpha, or water classification.
struct StrictOfflineDryMaterial:Sendable {
    static let textureSlot=28,paletteSlot=14,heightSlot=18
    static let dimension=1024
    static let scope="positive-known-local-scl-456"

    struct Descriptor:Decodable,Sendable {
        let version,width,height,columns,demZoom,imageryZoom:Int
        let origin,chart:[Double]
        let spacing:Double
        let scope,heightSHA256,rgbaSHA256,maskSHA256:String
    }
    struct Pair:Equatable,Sendable {
        let origin,chart:[Double]
        let columns,demZoom,imageryZoom:Int
        let spacing:Double
        let heightSHA256,rgbaSHA256:String

        init?(anchor:GeoAnchor,snapshot:SurfaceStream.Snapshot) {
            let mesh=snapshot.mesh,n=mesh.count
            guard n==129 || n==257,snapshot.rgba.count==n*n*4,
                  mesh.spacing.isFinite,mesh.spacing>0,mesh.heights.count==n*n,
                  mesh.heights.allSatisfy(\.isFinite),
                  snapshot.mixedLevels==nil || snapshot.mixedLevels==snapshot.level,
                  let northwest=anchor.tileFraction(world:mesh.origin,zoom:0),
                  let southeast=anchor.tileFraction(world:mesh.origin+SIMD2(repeating:Double(n-1)*mesh.spacing),zoom:0)
            else {return nil}
            origin=[mesh.origin.x,mesh.origin.y];spacing=mesh.spacing
            chart=[northwest.x,northwest.y,southeast.x,southeast.y]
            columns=n;demZoom=snapshot.level.dem;imageryZoom=snapshot.level.color
            heightSHA256=LocalDigest.sha256(mesh.heights.withUnsafeBytes {Data($0)})
            rgbaSHA256=LocalDigest.sha256(Data(snapshot.rgba))
        }

        func matchesGrid(anchor:GeoAnchor,mesh:GroundMesh)->Bool {
            guard mesh.count==columns,mesh.spacing==spacing,origin==[mesh.origin.x,mesh.origin.y],
                  let northwest=anchor.tileFraction(world:mesh.origin,zoom:0),
                  let southeast=anchor.tileFraction(world:mesh.origin+SIMD2(repeating:Double(columns-1)*spacing),zoom:0)
            else {return false}
            return chart==[northwest.x,northwest.y,southeast.x,southeast.y]
        }
    }

    let pair:Pair
    let mask:Data

    /// A missing or invalid optional supplement never invalidates the accepted
    /// original-cloud HDR pair. It simply never selects the specialized draw.
    static func load(_ directory:URL,anchor:GeoAnchor,snapshot:SurfaceStream.Snapshot)->Self? {
        let root=directory.standardizedFileURL
        guard root.resolvingSymlinksInPath().path==root.path else {return nil}
        func read(_ name:String,limit:Int)->Data? {
            let url=root.appendingPathComponent(name)
            guard url.resolvingSymlinksInPath().path==url.path,
                  let values=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                  values.isRegularFile==true,values.isSymbolicLink==false,
                  let n=values.fileSize,n>0,n<=limit,n<Int.max,
                  let f=try? FileHandle(forReadingFrom:url)
            else {return nil}
            defer {try? f.close()}
            guard let bytes=try? f.read(upToCount:n+1),bytes.count==n else {return nil}
            return bytes
        }
        guard let manifest=read("dry-land.json",limit:4096),
              let object=(try? JSONSerialization.jsonObject(with:manifest)) as? [String:Any],
              Set(object.keys)==Set(["version","width","height","columns","demZoom","imageryZoom","origin","chart",
                  "spacing","scope","heightSHA256","rgbaSHA256","maskSHA256"]),
              let d=try? JSONDecoder().decode(Descriptor.self,from:manifest),
              d.version==1,d.width==dimension,d.height==dimension,d.scope==scope,
              let pair=Pair(anchor:anchor,snapshot:snapshot),
              pair.origin==d.origin,pair.chart==d.chart,pair.spacing==d.spacing,pair.columns==d.columns,
              pair.demZoom==d.demZoom,pair.imageryZoom==d.imageryZoom,
              pair.heightSHA256==d.heightSHA256,pair.rgbaSHA256==d.rgbaSHA256,
              let mask=read("dry-land.rg8",limit:dimension*dimension*2),
              mask.count==dimension*dimension*2,LocalDigest.sha256(mask)==d.maskSHA256
        else {return nil}
        let admitted=mask.withUnsafeBytes { (p:UnsafeRawBufferPointer)->Bool in
            var hasPositiveDry=false
            for i in stride(from:0,to:p.count,by:2) {
                if p[i+1]==255 {hasPositiveDry = hasPositiveDry || p[i]==0}
                else if p[i+1] != 0 || p[i] != 0 {return false}
            }
            return hasPositiveDry
        }
        return admitted ? Self(pair:pair,mask:mask):nil
    }

    static func admitsDraw(strictHDR:Bool,actualHDR:Bool,visible:Bool,blend:Bool,sameResources:Bool,sameGrid:Bool)->Bool {
        strictHDR && actualHDR && visible && !blend && sameResources && sameGrid
    }

    static func admitsAerial(dry:Bool,hdr:Bool,globalAerial:Bool,
                            eye:SIMD3<Double>,sky:SkyRadiance.Input?)->Bool {
        guard dry,hdr,!globalAerial,let sky,sky.camera==eye,sky.aerial>=0 else {return false}
        let colors=[sky.camera,sky.sun,sky.sunColor,sky.zenith,sky.mid,sky.horizon,sky.warm,sky.cloudBase]
        return colors.allSatisfy({Float($0.x).isFinite && Float($0.y).isFinite && Float($0.z).isFinite}) &&
            [sky.aerial,sky.dip,sky.cover,sky.visibility].allSatisfy {Float($0).isFinite}
    }

    static let disabled="#define STRICT_DRY_ARGS"
    static let shader="""
    #define TAILFIN_STRICT_DRY_MATERIAL 1
    #define STRICT_DRY_ARGS ,constant TerrainBiomeUniform &strictDrySky [[buffer(14)]],texture2d<float,access::read> strictDryMask [[texture(28)]]
    bool strictDryPositive(float2 xz,float4 grid,texture2d<float,access::read> mask) {
        const float2 size=float2(mask.get_width(),mask.get_height());
        const float2 uv=(xz-grid.xy)/(grid.z*(grid.w-1.f));
        const float2 q=uv*size-.5f;
        // No clamping: all four texels must be inside, observed, and entirely dry.
        if(any(q<0.f)||any(q>=size-1.f)) return false;
        const uint2 lo=uint2(floor(q));
        const float2 a=mask.read(lo).rg,b=mask.read(lo+uint2(1,0)).rg;
        const float2 c=mask.read(lo+uint2(0,1)).rg,d=mask.read(lo+uint2(1,1)).rg;
        return a.x==0.f && b.x==0.f && c.x==0.f && d.x==0.f
            && a.y==1.f && b.y==1.f && c.y==1.f && d.y==1.f;
    }
    """
}

#if os(macOS)
import Metal
extension StrictOfflineDryMaterial {
    func upload(_ gpu:MTLDevice)->MTLTexture? {
        let n=Self.dimension
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rg8Unorm,width:n,height:n,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        guard let texture=gpu.makeTexture(descriptor:d) else {return nil}
        mask.withUnsafeBytes {
            texture.replace(region:MTLRegionMake2D(0,0,n,n),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:n*2)
        }
        return texture
    }
}
#endif

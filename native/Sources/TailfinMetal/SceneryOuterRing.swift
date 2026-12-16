import Foundation
import TailfinCore

/// The complete, finite six-tile z10 Lofoten extension. Coarse imagery,
/// observed water and unknown classification remain independent.
struct SceneryOuterRing:Sendable {
    struct Evidence:Encodable,Sendable {
        let scope="finite-mapzen-sentinel-z10"
        let manifestSHA256:String
        let meshColumns,meshRows,atlasWidth,atlasHeight:Int
        let sharedFineVertices,transitionCells,knownCoarseCells,unknownCells:Int
        let admittedTriangles:Int
        let atlasColorSHA256,atlasWaterSHA256,atlasUnknownSHA256:String
        let graded=false
    }

    let evidence:Evidence
    let atlasFootprint:SIMD4<Float> // area NW corner, reciprocal metre extents
    let triangles:[SIMD4<Float>]   // x, raw height, z, immutable cell class
    let color,water,unknown:Data
    static let pin="bc29eeb422b5dcbaeba8b790cc65e02339fe7125d087d5e7ccc16f149b5b1df5"

    private struct Manifest:Decodable {
        struct Atlas:Decodable {
            let size:[Int]
            let zoom:Int
            let texelAreaOriginMetres,texelSpacingMetres:[Double]
        }
        struct Fine:Decodable {
            let boundsMetres:[Double]
            let heightSHA256,rgbaSHA256:String
            let notReplaced:Bool
        }
        struct Mesh:Decodable {
            let size:[Int]
            let boundsMetres:[Double]
            let cellCounts:[String:Int]
        }
        struct Payload:Decodable {
            let bytes:Int
            let sha256:String
        }
        let version:Int
        let profile:String
        let atlas:Atlas
        let fine:Fine
        let mesh:Mesh
        let payloads:[String:Payload]
    }

    static func open(_ path:URL,pairedWith pair:SurfaceStream.Snapshot)throws->Self {
        let bad=FramedCapture.Issue("The outer ring is not the exact complete six-tile Lofoten input with a welded, unchanged fine pair.")
        guard PairedWaterSunMetal.admits(pair) else {throw bad}
        let dir=path.standardizedFileURL
        guard dir.path==dir.resolvingSymlinksInPath().path,
              try dir.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true else {throw bad}
        func bytes(_ name:String,_ cap:Int)throws->Data {
            let file=dir.appendingPathComponent(name)
            let meta=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard meta.isRegularFile==true,meta.isSymbolicLink != true,
                  let n=meta.fileSize,(1...cap).contains(n) else {throw bad}
            let f=try FileHandle(forReadingFrom:file)
            defer {try? f.close()}
            let data=try f.read(upToCount:n+1) ?? Data()
            guard data.count==n else {throw bad}
            return data
        }
        let verified=try bytes("terrain-outer.json",16_384)
        guard LocalDigest.sha256(verified)==pin else {throw bad}
        let m=try JSONDecoder().decode(Manifest.self,from:verified)
        let n=437,r=322,w=768,h=512
        let caps=["x.f64le":n*8,"z.f64le":r*8,"elevation.f32le":n*r*4,"cell-class.u8":(n-1)*(r-1),
                  "z10-color.srgba8":w*h*4,"z10-class-unknown.u8":w*h,"z10-water.u8":w*h,"projection-audit.json":4895]
        guard m.version==1,m.profile=="tailfin-lofoten-exterior-mapzen-sentinel-z10",m.mesh.size==[n,r],
              m.atlas.size==[w,h],m.atlas.zoom==10,m.atlas.texelAreaOriginMetres.count==2,m.atlas.texelSpacingMetres.count==2,
              m.fine.boundsMetres==[-11000,-11000,11000,11000],m.fine.notReplaced,
              m.fine.heightSHA256==FramedMotion.heightDigest,m.fine.rgbaSHA256==FramedMotion.rgbaDigest,
              Set(m.payloads.keys)==Set(caps.keys) else {throw bad}
        var payload=[String:Data]()
        for (name,cap) in caps {
            let data=try bytes(name,cap)
            guard let witness=m.payloads[name],data.count==cap,data.count==witness.bytes,
                  LocalDigest.sha256(data)==witness.sha256 else {throw bad}
            payload[name]=data
        }
        func data(_ name:String)throws->Data {
            guard let exact=payload[name] else {throw bad}
            return exact
        }
        func axis(_ name:String)throws->[Double] {
            let bin=try data(name)
            return bin.withUnsafeBytes { p in
                stride(from:0,to:p.count,by:8).map {
                    Double(bitPattern:UInt64(littleEndian:p.loadUnaligned(fromByteOffset:$0,as:UInt64.self)))
                }
            }
        }
        let x=try axis("x.f64le"),z=try axis("z.f64le")
        let heights=try data("elevation.f32le").withUnsafeBytes { p in
            stride(from:0,to:p.count,by:4).map {
                Float(bitPattern:UInt32(littleEndian:p.loadUnaligned(fromByteOffset:$0,as:UInt32.self)))
            }
        }
        guard zip(x,x.dropFirst()).allSatisfy({$0<$1}),zip(z,z.dropFirst()).allSatisfy({$0<$1}),
              (x+z).allSatisfy({$0.isFinite && abs($0)<30000}),heights.allSatisfy({$0.isFinite && (-30...1200).contains($0)}),
              let left=x.firstIndex(of:-11000),let north=z.firstIndex(of:-11000),left+256<n,north+256<r else {throw bad}
        for i in 0...256 {
            let value = -11000.0 + Double(i)*85.9375
            guard x[left+i]==value,z[north+i]==value else {throw bad}
        }
        var shared=0
        for j in 0...256 {for i in 0...256 where i==0 || i==256 || j==0 || j==256 {
            let h=heights[(north+j)*n+left+i]
            guard h.bitPattern==pair.mesh.heights[j*257+i].bitPattern else {throw bad}
            shared+=1
        }}
        guard shared==1024 else {throw bad}
        let map=try data("cell-class.u8"),color=try data("z10-color.srgba8")
        let water=try data("z10-water.u8"),unknown=try data("z10-class-unknown.u8")
        guard unknown.allSatisfy({$0==0 || $0==1}),color.withUnsafeBytes({ (p:UnsafeRawBufferPointer) in
            stride(from:3,to:p.count,by:4).allSatisfy {p[$0]==255}
        }) else {throw bad}
        var counts=Array(repeating:0,count:5)
        var triangles=[SIMD4<Float>]()
        triangles.reserveCapacity(446520)
        let corners=[SIMD2(0,0),SIMD2(1,0),SIMD2(1,1),SIMD2(0,0),SIMD2(1,1),SIMD2(0,1)]
        for j in 0..<r-1 {
            try Task.checkCancellation()
            for i in 0..<n-1 {
                let tag=Int(map[j*(n-1)+i])
                let inside=i>=left && i<left+256 && j>=north && j<north+256
                guard (0...4).contains(tag),inside==(tag==0) else {throw bad}
                counts[tag]+=1
                if inside {continue}
                for c in corners {
                    let ix=i+c.x,iz=j+c.y
                    triangles.append(SIMD4(Float(x[ix]),heights[iz*n+ix],Float(z[iz]),Float(tag)))
                }
            }
        }
        guard counts==[65536,8062,63818,386,2154],m.mesh.cellCounts==Dictionary(uniqueKeysWithValues:
            counts.enumerated().map {(String($0.offset),$0.element)}),triangles.count==446520 else {throw bad}
        let footprint=SIMD4(Float(m.atlas.texelAreaOriginMetres[0]),Float(m.atlas.texelAreaOriginMetres[1]),
            Float(1/(m.atlas.texelSpacingMetres[0]*Double(w))),Float(1/(m.atlas.texelSpacingMetres[1]*Double(h))))
        guard (0..<4).allSatisfy({footprint[$0].isFinite}),footprint.z>0,footprint.w>0,
              let c=m.payloads["z10-color.srgba8"],let a=m.payloads["z10-water.u8"],let u=m.payloads["z10-class-unknown.u8"] else {throw bad}
        let evidence=Evidence(manifestSHA256:pin,meshColumns:n,meshRows:r,atlasWidth:w,atlasHeight:h,
            sharedFineVertices:shared,transitionCells:counts[1]+counts[3],knownCoarseCells:counts[2],
            unknownCells:counts[3]+counts[4],admittedTriangles:triangles.count/3,
            atlasColorSHA256:c.sha256,atlasWaterSHA256:a.sha256,atlasUnknownSHA256:u.sha256)
        return Self(evidence:evidence,atlasFootprint:footprint,triangles:triangles,color:color,water:water,unknown:unknown)
    }
}

enum SceneryOuterSeam {
    struct Evidence:Encodable,Sendable {
        let transform="measured-albedo"
        let scope="known-elevated-dry-outer-weld-only"
        let widthMetres=512
        let fineRGBASHA256=FramedMotion.rgbaDigest
        let exteriorManifestSHA256=SceneryOuterRing.pin
        let geometryOrCoverageChanged=false
    }
    static let shader="""
    #define TAILFIN_OUTER_DRY_SEAM 1
    float measuredOuterSeamWeight(float edgeDistance) {
        return 1.f-smoothstep(0.f,512.f,edgeDistance);
    }
    """
}

#if os(macOS)
import Metal

struct SceneryOuterMetal {
    let vertices:MTLBuffer
    let color,water,unknown:MTLTexture
    let photo:MTLTexture?
    let photoEvidence:SceneryOuterPhoto.Evidence?
    let count:Int
    let origin:SIMD4<Float>
    let evidence:SceneryOuterRing.Evidence

    init(_ ring:SceneryOuterRing,photo detail:SceneryOuterPhoto?=nil,gpu:MTLDevice)throws {
        let failure=CloudRenderGraph.Issue.layout
        guard let v=ring.triangles.withUnsafeBytes({ raw in
            gpu.makeBuffer(bytes:raw.baseAddress!,length:raw.count,options:.storageModeShared)
        }) else {throw failure}
        func plane(_ bytes:Data,_ format:MTLPixelFormat,_ stride:Int)throws->MTLTexture {
            let width=ring.evidence.atlasWidth,height=ring.evidence.atlasHeight
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:width,height:height,mipmapped:false)
            d.storageMode = .shared;d.usage = .shaderRead
            guard bytes.count==width*height*stride,let tex=gpu.makeTexture(descriptor:d) else {throw failure}
            bytes.withUnsafeBytes { raw in
                tex.replace(region:MTLRegionMake2D(0,0,width,height),mipmapLevel:0,
                            withBytes:raw.baseAddress!,bytesPerRow:width*stride)
            }
            return tex
        }
        vertices=v;count=ring.triangles.count;origin=ring.atlasFootprint;evidence=ring.evidence
        color=try plane(ring.color,.rgba8Unorm_srgb,4)
        water=try plane(ring.water,.r8Unorm,1)
        unknown=try plane(ring.unknown,.r8Unorm,1)
        photo=try detail.map {try $0.upload(gpu)}
        photoEvidence=detail?.evidence
    }

    func encode(_ enc:MTLRenderCommandEncoder,_ pipe:MTLRenderPipelineState,fineSeam:MTLTexture?=nil) {
        var footprint=origin
        enc.setRenderPipelineState(pipe)
        enc.setVertexBuffer(vertices,offset:0,index:1)
        enc.setFragmentBytes(&footprint,length:MemoryLayout<SIMD4<Float>>.stride,index:20)
        enc.setFragmentTexture(color,index:28)
        enc.setFragmentTexture(water,index:29)
        enc.setFragmentTexture(unknown,index:30)
        if let photo {enc.setFragmentTexture(photo,index:31)}
        if let fineSeam {enc.setFragmentTexture(fineSeam,index:5)}
        enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:count)
    }

    /// Appended to the admitted local-ocean HDR library, after shared Pose and optics.
    static func source(photo:Bool,seam:Bool=false)->String {
        [photo ? "#define TAILFIN_OUTER_HIGH_PHOTO 1":"",seam ? SceneryOuterSeam.shader:"",
         shader].joined(separator:"\n")
    }
    private static let shader="""
    struct OuterSceneVertex {
        float4 position [[position]];
        float3 world,coastal;
        uint cellTag [[flat]];
    };
    vertex OuterSceneVertex sceneryOuterVertex(uint i [[vertex_id]],constant Pose &p [[buffer(0)]],
                                               device const float4* vertices [[buffer(1)]]) {
        const float4 v=vertices[i];
        const float2 offset=v.xz-p.eye.xz;
        // Use the exact fine vertex expression and its reversed-Z near plane.
        const float3 world=float3(v.x,max(v.y,0.f)-dot(offset,offset)/(2.f*6371000.f),v.z);
        const float3 d=world-p.eye.xyz;
        return {float4(dot(d,p.right.xyz)*p.lens.x,dot(d,p.up.xyz)*p.lens.y,.08f,dot(d,p.forward.xyz)),
                world,float3(v.y,smoothstep(-1.f,1.f,v.y),0.f),uint(v.w)};
    }
    bool sceneryOuterKnown(float2 uv,texture2d<float,access::read> flags,uint tag) {
        if (tag!=1u && tag!=2u) return false;
        const int2 size=int2(flags.get_width(),flags.get_height());
        const int2 at=int2(floor(uv*float2(size)-.5f));
        if (any(at<int2(0)) || any(at+1>=size)) return false;
        return max(max(flags.read(uint2(at)).r,flags.read(uint2(at+int2(1,0))).r),
                   max(flags.read(uint2(at+int2(0,1))).r,flags.read(uint2(at+1)).r))==0.f;
    }
    fragment half4 sceneryOuterFragment(OuterSceneVertex s [[stage_in]],constant Pose &p [[buffer(0)]],
        constant float4 &footprint [[buffer(20)]],texture2d<float> photo [[texture(28)]],
        texture2d<float> waterMap [[texture(29)]],texture2d<float,access::read> flags [[texture(30)]]
        #ifdef TAILFIN_OUTER_HIGH_PHOTO
        ,texture2d<float> detailedPhoto [[texture(31)]]
        #endif
        #ifdef TAILFIN_OUTER_DRY_SEAM
        ,texture2d<float> fineColor [[texture(5)]]
        #endif
        TERRAIN_AERIAL_ARGS) {
        if(dot(s.world-p.eye.xyz,p.forward.xyz)>TAILFIN_SCENERY_FAR) discard_fragment();
        constexpr sampler local(coord::normalized,address::clamp_to_edge,filter::linear);
        const float2 uv=(s.world.xz-footprint.xy)*footprint.zw;
        const float3 rgb=photo.sample(local,uv).rgb;
        #ifdef TAILFIN_OUTER_HIGH_PHOTO
        constexpr sampler detail(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear,max_anisotropy(16));
        const float3 detailRGB=detailedPhoto.sample(detail,uv,gradient2d(dfdx(uv),dfdy(uv))).rgb;
        #endif
        float3 normal=normalize(cross(dfdx(s.world),dfdy(s.world)));
        normal*=normal.y<0.f ? -1.f:1.f;
        const float rayFootprint=max(length(dfdx(s.world.xz)),length(dfdy(s.world.xz)));
        // Unclassified pixels show only observed aerial color, no assumed wet
        // or dry material, invented sea or invented tile coverage.
        float3 resolved=rgb;
        if (sceneryOuterKnown(uv,flags,s.cellTag)) {
            const float observedWater=waterMap.sample(local,uv).r;
            const float wet=observedWater*(1.f-smoothstep(9.f,38.f,s.coastal.x));
            float3 land=rgb;
            #ifdef TAILFIN_OUTER_HIGH_PHOTO
            // Keep the exact older optical inputs wherever any positively
            // classified water is present, including partially wet banks.
            if(observedWater==0.f) land=detailRGB;
            #endif
            #ifdef TAILFIN_OUTER_DRY_SEAM
            // Match only the photo at the already welded edge, never extend
            // fine geometry/coverage or substitute an inferred shore.
            if(s.cellTag==1u && observedWater==0.f && s.coastal.x>=38.f) {
                const float2 closest=clamp(s.world.xz,p.grid.xy,p.grid.xy+p.grid.z*(p.grid.w-1.f));
                const float2 separation=abs(s.world.xz-closest);
                const float distance=max(separation.x,separation.y);
                const float2 fineUV=((closest-p.grid.xy)/p.grid.z+.5f)/p.grid.w;
                const float4 exact=fineColor.sample(local,fineUV,level(0.f));
                if(exact.a>=.9999f) land=mix(land,exact.rgb,measuredOuterSeamWeight(distance));
            }
            #endif
            resolved=land*(.38f+.62f*max(0.f,dot(normal,p.sun.xyz)*p.sun.w));
            if (wet>.001f) {
                const float3 view=normalize(p.eye.xyz-s.world);
                const float3 im=clamp(rgb*float3(1.07f,1.035f,1.02f),0.f,1.f);
                const OceanOptics sea=oceanColor(s.world.xz,s.coastal.x,view,max(.001f,rayFootprint),
                    p.wind.z,p.ocean.z,p.ocean.w,0.f,im,im,im,im,p.waterWarm.w,p.sun.xyz,
                    p.waterSun.xyz,p.waterHorizon.xyz,p.waterWarm.xyz,p.waterSky.xyz);
                resolved=mix(resolved,oceanComposite(sea,sea.sky),wet);
            }
        }
        return half4(half3(TERRAIN_AERIAL(resolved,s)),1);
    }
    """
}
#endif

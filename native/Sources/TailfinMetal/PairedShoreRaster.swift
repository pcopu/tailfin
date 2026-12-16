import Foundation
import TailfinCore

/// Finer measured local water confidence, independent of paired photo and DEM.
struct PairedShoreRaster:Sendable {
    static let size=1024,textureSlot=28
    static let sourceSHA="42d9ffc16cc738b5215b41dd64af9ce8ba16b631dc58acdfe43c77395a73e48c"
    static let maskSHA="b3e055442457b1bfc7bf4fdda25380562b80344ea82c1e835c27f1e1b2f56a9c"
    struct Descriptor:Codable,Sendable {
        let version,width,height:Int
        let sourceSHA256,heightSHA256,rgbaSHA256,maskSHA256,scope:String
    }
    struct Evidence:Encodable,Sendable {
        let known,unknown,positiveWater:Int
        let descriptor:Descriptor
        let metersPerTexel=22000.0/1024
        let geometryChanged=false
        let imageryChanged=false
        let unknownPolicy="retain-previous-local-coverage-no-new-claim"
    }
    struct SurveyEvidence:Encodable,Sendable {
        let transform="original-browser"
        let scope="finite-known-dry-wet-shore-vote"
        let unknownPolicy="keep-original-local-response"
        let maskSHA256=PairedShoreRaster.maskSHA
    }
    let evidence:Evidence
    private let bytes:Data

    static func load(_ folder:URL,for pair:SurfaceStream.Snapshot)throws->Self {
        let error=FramedCapture.Issue("Shore treatment requires the exact classified Lofoten pair and sealed local 1024-square SCL mask.")
        let root=folder.standardizedFileURL
        guard PairedWaterSunMetal.admits(pair),root.path==root.resolvingSymlinksInPath().path,
              try root.resourceValues(forKeys:[.isDirectoryKey]).isDirectory==true else {throw error}
        func read(_ name:String,_ limit:Int)throws->Data {
            let p=root.appendingPathComponent(name)
            let v=try p.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,let n=v.fileSize,(1...limit).contains(n),
                  p.path==p.resolvingSymlinksInPath().path else {throw error}
            let f=try FileHandle(forReadingFrom:p)
            defer { try? f.close() }
            let data=try f.read(upToCount:n+1) ?? Data()
            guard data.count==n else {throw error}
            return data
        }
        let json=try read("terrain-shore.json",2048)
        guard let table=try JSONSerialization.jsonObject(with:json) as? [String:Any],
              Set(table.keys)==["version","width","height","sourceSHA256","heightSHA256","rgbaSHA256","maskSHA256","scope"]
        else {throw error}
        let d=try JSONDecoder().decode(Descriptor.self,from:json)
        guard d.version==1,d.width==size,d.height==size,d.sourceSHA256==sourceSHA,
              d.heightSHA256==FramedMotion.heightDigest,d.rgbaSHA256==FramedMotion.rgbaDigest,d.maskSHA256==maskSHA,
              d.scope=="positive-known-local-scl-456" else {throw error}
        let data=try read("terrain-shore.rg8",size*size*2)
        guard data.count==size*size*2,LocalDigest.sha256(data)==maskSHA else {throw error}
        let stats=data.withUnsafeBytes { (p:UnsafeRawBufferPointer)->(Int,Int,Int)? in
            var known=0,unknown=0,wet=0
            for i in stride(from:0,to:p.count,by:2) {
                if p[i+1]==255 {known+=1;if p[i]>0 {wet+=1}}
                else {
                    guard p[i+1]==0,p[i]==0 else {return nil}
                    unknown+=1
                }
            }
            return (known,unknown,wet)
        }
        guard let stats,stats==(968367,80209,736237) else {throw error}
        return .init(evidence:.init(known:stats.0,unknown:stats.1,positiveWater:stats.2,descriptor:d),bytes:data)
    }

    // This is not a water color replacement or an inferred dry profile. The
    // four neighbors all need positive observed class validity for a result.
    static let arithmetic="""
    float admittedFineShore(float2 world,float4 grid,texture2d<float,access::read> mask) {
        const float2 uv=(world-grid.xy)/(grid.z*(grid.w-1.f));
        if(any(uv<0.f)||any(uv>1.f)) return -1.f;
        const float2 dim=float2(mask.get_width(),mask.get_height());
        const float2 q=clamp(uv*dim-.5f,float2(0.f),dim-1.f);
        const float2 corner=floor(q),f=q-corner;
        const uint2 lo=uint2(corner),hi=uint2(min(corner+1.f,dim-1.f));
        const float2 a=mask.read(lo).rg,b=mask.read(uint2(hi.x,lo.y)).rg,
            c=mask.read(uint2(lo.x,hi.y)).rg,d=mask.read(hi).rg;
        if(min(min(a.y,b.y),min(c.y,d.y))<.999f) return -1.f;
        return mix(mix(a.x,b.x,f.x),mix(c.x,d.x,f.x),f.y);
    }
    """
    // With full observed trust and no bridge supplied, the original
    // terrain shader suppresses both spectral sea and inferred lake on dry.
    static let trustedArithmetic="""
    #define TAILFIN_SHORE_SURVEY_TRUST 1
    float2 pairedShoreSurvey(float height,float slopeUp,float spectralSea,float observedWater) {
        const float marine=max(1.f-smoothstep(9.f,38.f,height),spectralSea);
        const float sea=observedWater*marine;
        const float lake=observedWater*(1.f-marine)*smoothstep(.67f,.92f,slopeUp);
        return float2(clamp(sea+lake,0.f,1.f),lake);
    }
    """
    static let disabled="""
    #define PAIRED_SHORE_ARGS
    #define PAIRED_SHORE_WET(world,grid) -1.f
    """
    static var shader:String {
        arithmetic+"\n"+"""
    #define PAIRED_SHORE_ARGS ,texture2d<float,access::read> shoreRaster [[texture(28)]]
    #define PAIRED_SHORE_WET(world,grid) admittedFineShore(world,grid,shoreRaster)
    """
    }
}

#if os(macOS)
import Metal
extension PairedShoreRaster {
    func upload(_ gpu:MTLDevice)throws->MTLTexture {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rg8Unorm,width:Self.size,height:Self.size,mipmapped:false)
        d.storageMode = .shared
        d.usage = .shaderRead
        guard let t=gpu.makeTexture(descriptor:d) else {throw CloudRenderGraph.Issue.layout}
        bytes.withUnsafeBytes { p in
            t.replace(region:MTLRegionMake2D(0,0,Self.size,Self.size),mipmapLevel:0,
                      withBytes:p.baseAddress!,bytesPerRow:Self.size*2)
        }
        return t
    }
}
#endif

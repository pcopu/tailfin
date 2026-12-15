// Indexed offline surface and city/night capture resources.
import Foundation
import TailfinCore
#if os(macOS)
import Metal

struct CaptureAncillaryMetal {
    let surface,night:MTLTexture
    let buildings:MTLBuffer?
    let count:Int
    struct Placement {var transform,center:SIMD4<Float>}
    let placement:Placement
    let nightTransform:SIMD4<Float>

    init(_ local:LocalCaptureAncillary.Prepared,device:MTLDevice,anchor:GeoAnchor)throws {
        try local.ensure()
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:1024,height:1024,mipmapped:true)
        d.textureType = .type2DArray;d.arrayLength=9;d.storageMode = .shared;d.usage = .shaderRead
        guard let masks=device.makeTexture(descriptor:d),let queue=device.makeCommandQueue(),
              let command=queue.makeCommandBuffer(),let blit=command.makeBlitCommandEncoder()
        else {throw ShowcasePlan.Issue.detail}
        var bits:UInt32=0
        for item in local.plan.surface {
            let raw=try local.surfaceBytes(item.key)
            guard raw.count==1024*1024*4 else {throw ShowcasePlan.Issue.detail}
            raw.withUnsafeBytes {
                masks.replace(region:MTLRegionMake2D(0,0,1024,1024),mipmapLevel:0,slice:item.layer,
                    withBytes:$0.baseAddress!,bytesPerRow:4096,bytesPerImage:raw.count)
            }
            bits |= UInt32(1)<<UInt32(item.layer)
        }
        blit.generateMipmaps(for:masks);blit.endEncoding();command.commit();command.waitUntilCompleted()
        guard command.status == .completed else {throw ShowcasePlan.Issue.detail}
        surface=masks
        placement=Placement(transform:SIMD4(Float(local.plan.surfaceOrigin.x),Float(local.plan.surfaceOrigin.y),
                                              Float(local.plan.tileScale),Float(bits)),
                            center:SIMD4(Float(local.plan.surfaceCenter.x),Float(local.plan.surfaceCenter.y),0,0))
        let side=local.plan.nightWindow==nil ? 1:768
        var image=Data(repeating:0,count:side*side)
        for item in local.plan.night {
            let raw=try HangarFinishes.read(local.file("night",item.key,"alpha"),cap:65536)
            guard raw.count==65536 else {throw ShowcasePlan.Issue.detail}
            let y=item.layer/3,x=item.layer%3
            for row in 0..<256 {
                let offset=(y*256+row)*768+x*256
                image.replaceSubrange(offset..<(offset+256),with:raw[(row*256)..<((row+1)*256)])
            }
        }
        let luminance=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:side,height:side,mipmapped:false)
        luminance.storageMode = .shared;luminance.usage = .shaderRead
        guard let lights=device.makeTexture(descriptor:luminance) else {throw ShowcasePlan.Issue.detail}
        image.withUnsafeBytes {lights.replace(region:MTLRegionMake2D(0,0,side,side),mipmapLevel:0,
                                                withBytes:$0.baseAddress!,bytesPerRow:side)}
        night=lights
        if let w=local.plan.nightWindow {
            nightTransform=SIMD4(Float(w.uv.x-anchor.center.x*w.scale),Float(w.uv.y-anchor.center.y*w.scale),Float(w.scale),1)
        } else {nightTransform = .zero}
        count=local.city.count
        buildings=count==0 ? nil:local.city.withUnsafeBytes {
            device.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)
        }
        guard count==0 || buildings != nil else {throw ShowcasePlan.Issue.detail}
        try local.ensure()
    }
}
#endif

enum CaptureAncillaryShader {
    static let source="""
    struct CaptureSurfacePlacement {float4 transform;float4 center;};
    #define TAILFIN_CAPTURE_ANCILLARY 1
    #define CAPTURE_ANCILLARY ,constant CaptureSurfacePlacement &captureMap [[buffer(14)]],texture2d_array<float> captureMasks [[texture(24)]]
    float4 captureMask(float2 p,constant CaptureSurfacePlacement &map,texture2d_array<float> masks,float lod) {
        constexpr sampler tile(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        const float2 absolute=p*map.transform.z+map.transform.xy,cell=floor(absolute);
        const float2 dx=dfdx(absolute),dy=dfdy(absolute);
        const float2 ring=cell-floor(cell/3.f)*3.f;
        const uint slice=uint(ring.x+3.f*ring.y);
        if (any(abs(cell-map.center.xy)>1.f) || (uint(map.transform.w)&(1u<<slice))==0u) return float4(0.f);
        const float4 raw=lod>=0.f ? masks.sample(tile,fract(absolute),slice,level(lod))
            : masks.sample(tile,fract(absolute),slice,gradient2d(dx,dy));
        const float2 edge=abs(absolute-map.center.xy-.5f);
        const float weight=(1.f-smoothstep(.96f,1.47f,max(edge.x,edge.y)))*smoothstep(0.f,16.f/255.f,raw.a);
        return float4(raw.r,raw.g,raw.b,weight);
    }
    float3 captureNight(float2 p,float3 photo,float2 grad,float sunY,float slope,
                        constant float4 &view,texture2d<float> alpha,
                        constant CaptureSurfacePlacement &map,texture2d_array<float> masks) {
        const float footprint=max(length(dfdx(p)),length(dfdy(p)));
        const float4 mapped=captureMask(p,map,masks,-1.f),network=captureMask(p,map,masks,5.2f);
        const float2 uv=p*view.z+view.xy;
        if(view.w<.5f || any(uv<0.f) || any(uv>1.f)) return float3(0.f);
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float radiance=alpha.sample(linear,uv,level(0.f)).r;
        const float settlement=max(radiance,smoothstep(.007f,.033f,network.g*network.a)*.51f);
        const float strength=settlement*(1.f-smoothstep(-.125f,.025f,sunY))*smoothstep(.69f,.95f,slope);
        const float luma=dot(photo,float3(.2126f,.7152f,.0722f));
        const float chroma=max(max(photo.x,photo.y),photo.z)-min(min(photo.x,photo.y),photo.z);
        const float masonry=smoothstep(.046f,.25f,luma)*(1.f-smoothstep(.24f,.58f,chroma));
        const float developed=masonry*.61f+smoothstep(.018f,.12f,abs(grad.x)+abs(grad.y))*.38f+.012f;
        const float district=nightNoise(p*.00185f);
        const float3 warm=float3(1,.76f,.52f);
        const float3 street=mix(float3(1,.405f,.092f),warm,smoothstep(.18f,.82f,district));
        const float3 windows=mix(warm,float3(.51f,.75f,1),smoothstep(.54f,.82f,nightNoise(p*.009f)));
        const float3 a=street*(nightLamps(p,footprint,40.f,3.2f)*2.45f+.036f);
        const float3 b=windows*(nightLamps(float2(p.x+.57f*p.y,p.y-.57f*p.x),footprint,25.f,1.35f)*2.2f+.024f)*masonry;
        const float road=mapped.g*mapped.a, bridge=mapped.b*mapped.a;
        const float3 lanes=mix(street,float3(1,.59f,.27f),bridge*.78f)
            *road*(road+.38f)*mix(.55f,1.12f,district);
        const float3 local=(b*.78f+a*.14f)*developed+lanes;
        return mix((a+b)*developed,local,mapped.a)*strength;
    }
    """
    static let disabled="#define CAPTURE_ANCILLARY\n"
}

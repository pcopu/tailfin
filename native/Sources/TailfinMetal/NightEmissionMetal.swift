#if os(macOS)
import Foundation
import Metal
import TailfinCore

@MainActor final class NightEmissionMetal {
    struct View {
        var transform: SIMD4<Float>
    }
    private let device:MTLDevice
    let blank:MTLTexture
    private var current:MTLTexture?,window:NightLightMosaic?,pending:Task<Void,Never>?
    private var generation=0
    init(device:MTLDevice)throws {
        self.device=device
        guard let blank=Self.upload(device,side:1,bytes:Data([0])) else {throw MapzenTerrain.Issue.invalid}
        self.blank=blank
    }
    private static func upload(_ gpu:MTLDevice,side:Int,bytes:Data)->MTLTexture? {
        guard bytes.count==side*side else {return nil}
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:side,height:side,mipmapped:false)
        d.storageMode = .shared;d.usage = .shaderRead
        guard let texture=gpu.makeTexture(descriptor:d) else {return nil}
        bytes.withUnsafeBytes {texture.replace(region:MTLRegionMake2D(0,0,side,side),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:side)}
        return texture
    }
    func prepare(anchor:GeoAnchor,point:SIMD2<Double>,sunY:Double)->(texture:MTLTexture,view:View) {
        let disabled=(blank,View(transform:.zero))
        guard sunY<0.064,let geo=anchor.coordinates(at:point),let plan=NightLightMosaic(latitude:geo.x,longitude:geo.y)
        else {return disabled}
        if plan.key != window?.key {
            pending?.cancel();current=nil;window=plan;generation+=1
            let token=generation
            pending=Task { [weak self] in
                let bytes=try? await plan.load()
                guard let self,self.generation==token,!Task.isCancelled else {return}
                self.pending=nil
                if let bytes {self.current=Self.upload(self.device,side:768,bytes:bytes)}
            }
        }
        guard let current else {return disabled}
        // The app's local projection retains its anchor scale when the aircraft crosses the mosaic.
        guard let reference=anchor.coordinates(at:anchor.center) else {return disabled}
        let projectedScale=plan.scale*cos(geo.x*Double.pi/180)/cos(reference.x*Double.pi/180)
        let u=plan.uv-point*projectedScale
        return (current,View(transform:SIMD4(Float(u.x),Float(u.y),Float(projectedScale),1)))
    }
    static let source = """
    float nightHash(float2 p) {
        float2 local=p-floor(p/512.f)*512.f;
        float3 q=fract(float3(local.x,local.y,local.x)*.1031f);
        q+=dot(q,q.yzx+33.33f);
        return fract((q.x+q.y)*q.z);
    }
    float nightNoise(float2 p) {
        const float2 i=floor(p),f=fract(p),u=f*f*f*(f*(f*6.f-15.f)+10.f);
        return mix(mix(nightHash(i),nightHash(i+float2(1,0)),u.x),
            mix(nightHash(i+float2(0,1)),nightHash(i+float2(1,1)),u.x),u.y);
    }
    float nightLamps(float2 p,float footprint,float spacing,float radius) {
        const float2 g=p/spacing,i=floor(g);
        const float2 position=float2(nightHash(i),nightHash(i+float2(139,49)))-.5f;
        const float2 delta=(fract(g)-.5f-position*.62f)*spacing;
        const float r2=radius*radius,v=footprint*footprint*.18f+r2;
        return mix(exp(-dot(delta,delta)/v)*r2/v,3.14159265f*r2/(spacing*spacing),
            smoothstep(spacing*.23f,spacing*.72f,footprint));
    }
    float3 viirsEmission(float2 p,float3 photo,float sunY,float slope,constant float4 &view,texture2d<float> alpha) {
        const float footprint=max(length(dfdx(p)),length(dfdy(p)));
        const float2 uv=p*view.z+view.xy;
        if(view.w<.5f || any(uv<0.f) || any(uv>1.f)) return float3(0.f);
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear);
        const float mask=alpha.sample(linear,uv,level(0.f)).r;
        const float l=dot(photo,float3(.2126f,.7152f,.0722f));
        const float chroma=max(max(photo.r,photo.g),photo.b)-min(min(photo.r,photo.g),photo.b);
        const float masonry=smoothstep(.046f,.25f,l)*(1.f-smoothstep(.24f,.58f,chroma));
        const float strength=mask*(1.f-smoothstep(-.125f,.025f,sunY))*smoothstep(.69f,.95f,slope);
        const float3 warm=float3(1,.76f,.52f);
        const float3 street=mix(float3(1,.405f,.092f),warm,smoothstep(.18f,.82f,nightNoise(p*.00185f)));
        const float3 windows=mix(warm,float3(.51f,.75f,1),smoothstep(.54f,.82f,nightNoise(p*.009f)));
        const float3 streetLight=street*(nightLamps(p,footprint,40.f,3.2f)*2.45f+.036f);
        const float3 windowLight=windows*(nightLamps(float2(p.x+.57f*p.y,p.y-.57f*p.x),footprint,25.f,1.35f)*2.2f+.024f)*masonry;
        // Surface-map road, bridge and gradient terms require licensed map detail; no fabricated input.
        return (streetLight+windowLight)*(masonry*.61f+.012f)*strength;
    }
    """
}
#endif

// Visible daytime sky from Felix Yang's MIT Tailfin sky-shader.ts.
// This changes only the background draw; it does not shade surfaces or the PMREM.
enum FlightDaylightSkyMetal {
    static func admitsLive(hdr:Bool,originalClouds:Bool)->Bool {hdr && originalClouds}
    struct Evidence:Encodable,Sendable {
        let transform="original-browser"
        let scope="daylight-background-before-clouds"
        let horizonDip,cirrusStrength,sunVisibility:Double
    }
    static let radiance = """
struct FlightSky {float4 camera,sun,solar,zenith,mid,horizon,warm,top,base,wind;};
float3 flightSkyDaylight(float3 dir,constant FlightSky &u,
                         texture2d<float> weather,texture3d<float> iceDetail) {
    const float limb=dir.y+u.horizon.w, up=max(limb,0.f);
    const float high=smoothstep(3000.f,12000.f,u.camera.y);
    const float towardMid=1.f-exp(-up*(high*9.8f+9.2f)),towardZenith=pow(clamp(up,0.f,1.f),.53f);
    const float cosine=dot(dir,u.sun.xyz),positive=max(cosine,0.f),cover=u.sun.w;
    const float warm=pow(clamp(cosine*.5f+.5f,0.f,1.f),3.8f)*(1.f-smoothstep(0.f,.23f,up))*(1.f-cover*.84f);
    const float band=(1.f-smoothstep(0.f,.062f,up))*smoothstep(-.07f,0.f,limb)*high*(1.f-cover*.72f);
    const float anti=pow(clamp(-cosine*.5f+.5f,0.f,1.f),2.4f)*(1.f-smoothstep(0.f,.24f,up))
        *(1.f-smoothstep(.12f,.46f,u.sun.y))*(1.f-cover);
    const float day=smoothstep(-.145f,.05f,u.sun.y);
    const float3 horizon=mix(u.horizon.xyz,u.warm.xyz,warm)+float3(.18f,.38f,.48f)*(band*.14f*day)
        +float3(.12f,.05f,.14f)*(anti*.35f*day);
    float3 sky=mix(mix(horizon,u.mid.xyz,towardMid),u.zenith.xyz,towardZenith);
    sky=mix(sky,u.horizon.xyz*.5f+u.base.xyz*.34f,smoothstep(0.f,.16f,-limb));
    const float mie=pow(positive,12.f)*.13f+pow(positive,145.f)*.72f+pow(positive,1700.f)*1.1f;
    sky+=u.solar.xyz*(mie*mix(1.34f,.72f,smoothstep(.05f,.48f,up))*u.solar.w*smoothstep(-.06f,.02f,limb));
    // The visible ice sheet shares the same wrapped world coordinates as cloud weather.
    if(u.wind.z>.02f && dir.y>.008f) {
        constexpr sampler tile(coord::normalized,address::repeat,filter::linear);
        const float alt=max(900.f,15500.f-u.camera.y);
        const float travel=2.f*alt/(dir.y+sqrt(dir.y*dir.y+alt*((1.f-dir.y*dir.y)*(2.f/6371000.f))));
        const float2 point=float2(u.camera.x,u.camera.z)+float2(u.wind.x,u.wind.y)
            +float2(dir.x,dir.z)*travel+u.camera.w*4.f;
        const float4 w=weather.sample(tile,point*.0000095f,level(0.f));
        const float2 ice=float2(dot(point,float2(.78f,.62f)),dot(point,float2(-.62f,.78f)))
            *float2(.000026f,.000037f)+float2(w.y,w.z)*.29f;
        const float4 drift=iceDetail.sample(tile,float3(ice,.52f),level(0.f));
        const float2 ribbons=float2(ice.x+ice.y*.35f,ice.y-ice.x*.18f)*float2(1.1f,3.4f)
            +float2(drift.y,drift.z)*.092f;
        const float4 filament=iceDetail.sample(tile,float3(ribbons,.15f),level(0.f));
        const float4 fiber=iceDetail.sample(tile,float3(ribbons*float2(1.65f,3.2f)
            +float2(filament.z,filament.w)*.135f,.73f),level(0.f));
        const float glare=smoothstep(.405f,.768f,filament.x*.38f+fiber.x*.23f+drift.x*.39f)
            *smoothstep(.17f,.69f,w.x)*smoothstep(.015f,.25f,dir.y)*u.wind.z*.66f;
        sky=mix(sky,mix(u.top.xyz,u.solar.xyz,pow(positive,3.2f)*.5f+.32f),clamp(glare,0.f,.64f));
    }
    const float outer=smoothstep(.999976f,.999994f,cosine),inner=smoothstep(.999985f,.999999f,cosine);
    return sky+u.solar.xyz*(outer*mix(.62f,1.f,inner)*32.f*u.solar.w*smoothstep(-.015f,.015f,limb));
}
"""
    static let night = """
float3 flightSkyNight(float3 dir,constant FlightSky &u) {
    if(u.sun.y>=-.05f || dir.y<=0.f) return float3(0.f);
    const float night=(1.f-smoothstep(-.19f,-.05f,u.sun.y))*(1.f-u.sun.w)*(1.f-u.wind.w);
    const float3 moon=normalize(float3(-.53f,.29f,-.795f));
    const float align=dot(dir,moon);
    const float disc=smoothstep(.999983f,.999995f,align)*3.8f;
    const float halo=pow(max(align,0.f),200.f)*.065f;
    const float2 cell=float2(dir.x,dir.z)/(dir.y+1.f)*106.f;
    const float2 id=floor(cell);
    float3 seed=fract(float3(id.x,id.y,id.x)*float3(.1031f,.103f,.0973f));
    seed+=float3(dot(seed,float3(seed.y,seed.z,seed.x)+float3(33.33f)));
    const float3 scatter=fract((float3(seed.x,seed.x,seed.y)+float3(seed.y,seed.z,seed.z))*float3(seed.z,seed.y,seed.x));
    const float2 offset=fract(cell)-(float2(scatter.x,scatter.y)*.64f+.18f);
    const float star=exp(dot(offset,offset)*(-154.f))*smoothstep(.984f,1.f,scatter.z)*smoothstep(.02f,.24f,dir.y);
    return float3(.75f,.85f,1.f)*night*(disc+halo+star*.35f);
}
"""
    static func source(celestial:Bool) -> String {
        let additional=celestial ? "#define TAILFIN_SOURCE_SKY_NIGHT 1\n"+night:""
        return """
#include <metal_stdlib>
using namespace metal;
\(radiance)
\(additional)
struct FlightSkyRay {float4 position [[position]]; float2 ndc;};
struct FlightSkyPose {float4 forward,right,up,lens;};
vertex FlightSkyRay flightSkyVertex(uint i [[vertex_id]]) {
    const float2 ndc=float2((i<<1)&2,i&2)*2.f-1.f;
    return {float4(ndc,0.f,1.f),ndc};
}
fragment half4 flightSkyFragment(FlightSkyRay s [[stage_in]],constant FlightSkyPose &p [[buffer(0)]],
                                 constant FlightSky &u [[buffer(1)]],
                                 texture2d<float> weather [[texture(0)]],texture3d<float> ice [[texture(1)]]) {
    const float3 dir=normalize(p.forward.xyz+p.right.xyz*s.ndc.x/p.lens.x+p.up.xyz*s.ndc.y/p.lens.y);
    float3 sky=flightSkyDaylight(dir,u,weather,ice);
    #ifdef TAILFIN_SOURCE_SKY_NIGHT
    sky+=flightSkyNight(dir,u);
    #endif
    return half4(half3(sky),1.f);
}
"""
    }
}

#if os(macOS)
import Metal
import TailfinCore

/// Separate opt-in daylight HDR background. Leaves ordinary sky, surface,
/// weather field, aircraft lights and display pipeline settings untouched.
@MainActor final class FlightDaylightSkyEncoder {
    enum Issue:Error {case pipeline,inputs}
    private let state:MTLRenderPipelineState
    private let celestial:Bool
    init(device:MTLDevice,celestial:Bool=false)throws {
        self.celestial=celestial
        let lib=try device.makeLibrary(source:FlightDaylightSkyMetal.source(celestial:celestial),options:nil)
        let d=MTLRenderPipelineDescriptor()
        guard let vs=lib.makeFunction(name:"flightSkyVertex"),
              let fs=lib.makeFunction(name:"flightSkyFragment") else {throw Issue.pipeline}
        d.vertexFunction=vs; d.fragmentFunction=fs
        d.colorAttachments[0].pixelFormat = .rgba16Float
        d.depthAttachmentPixelFormat = .depth32Float
        state=try device.makeRenderPipelineState(descriptor:d)
    }
    /// The caller must bind the usual sky depth state (depth compare always,
    /// no depth writes), use the established original noise textures and keep
    /// this draw in the same HDR command as terrain/clouds/ACES.
    func encode(_ encoder:MTLRenderCommandEncoder,camera:NativeCloudCamera,sky:SkyRadiance.Input,
                weather:MTLTexture,detail:MTLTexture)throws {
        guard camera.eye==sky.camera,camera.lens.x>0,camera.lens.y>0,(celestial || sky.sun.y>=(-0.05)),
              weather.textureType == .type2D,weather.pixelFormat == .rgba8Unorm,weather.width==256,weather.height==256,
              detail.textureType == .type3D,detail.pixelFormat == .rgba8Unorm,
              detail.width==64,detail.height==64,detail.depth==64 else {throw Issue.inputs}
        func v(_ xyz:SIMD3<Double>,_ w:Double=0)->SIMD4<Float> {SIMD4(SIMD3<Float>(xyz),Float(w))}
        let pose=[v(camera.forward),v(camera.right),v(camera.up),
                  SIMD4(Float(camera.lens.x),Float(camera.lens.y),0,0)]
        let uniforms=[v(sky.camera,sky.elapsed),v(sky.sun,sky.cover),v(sky.sunColor,sky.visibility),
                      v(sky.zenith),v(sky.mid),v(sky.horizon,sky.dip),v(sky.warm),v(sky.cloudTop),v(sky.cloudBase),
                      SIMD4(Float(sky.wind.x),Float(sky.wind.y),Float(sky.cirrus),celestial ? Float(sky.storm):0)]
        guard (pose+uniforms).allSatisfy({$0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite})
        else {throw Issue.inputs}
        encoder.setRenderPipelineState(state)
        pose.withUnsafeBytes {encoder.setFragmentBytes($0.baseAddress!,length:$0.count,index:0)}
        uniforms.withUnsafeBytes {encoder.setFragmentBytes($0.baseAddress!,length:$0.count,index:1)}
        encoder.setFragmentTexture(weather,index:0)
        encoder.setFragmentTexture(detail,index:1)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
    }
}
#endif

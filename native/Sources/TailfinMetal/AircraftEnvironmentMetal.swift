#if os(macOS)
import Foundation
import Metal
import TailfinCore

/// Source cube and r187-style prefilter. No aircraft material samples this until
/// the original environment BRDF is ready and the Apple backend is verified.
final class AircraftEnvironmentMetal {
    private struct Sky {
        let camera,sun,solar,zenith,mid,horizon,warm,cloudTop,cloudBase,ground,inputs:SIMD4<Float>
        init(_ r:AircraftEnvironment.Radiance) {
            let u=r.sky
            func v(_ p:SIMD3<Double>,_ w:Double=0)->SIMD4<Float> {SIMD4(SIMD3<Float>(p),Float(w))}
            camera=v(u.camera,u.elapsed);sun=v(u.sun,u.cover);solar=v(u.sunColor,u.visibility)
            zenith=v(u.zenith);mid=v(u.mid);horizon=v(u.horizon,u.dip);warm=v(u.warm)
            cloudTop=v(u.cloudTop);cloudBase=v(u.cloudBase);ground=v(r.ground)
            inputs=SIMD4(Float(u.wind.x),Float(u.wind.y),Float(u.cirrus),0)
        }
    }
    private let device:MTLDevice,sky:MTLComputePipelineState,filter:MTLComputePipelineState
    init(device:MTLDevice)throws {
        self.device=device
        let lib=try device.makeLibrary(source:Self.source,options:nil)
        guard let a=lib.makeFunction(name:"aircraftEnvironmentSky"),let b=lib.makeFunction(name:"aircraftEnvironmentFilter")
        else {throw CloudRenderGraph.Issue.pipeline}
        sky=try device.makeComputePipelineState(function:a)
        filter=try device.makeComputePipelineState(function:b)
    }
    struct Work {
        // Keep both owners and texture views alive up to command completion.
        let source,cube:MTLTexture
        let views:[MTLTexture]
    }
    func encode(command:MTLCommandBuffer,radiance:AircraftEnvironment.Radiance,weather:MTLTexture,detail:MTLTexture)throws ->Work {
        guard weather.textureType == .type2D,weather.width==256,weather.height==256,weather.pixelFormat == .rgba8Unorm,
              detail.textureType == .type3D,detail.width==64,detail.height==64,detail.depth==64,detail.pixelFormat == .rgba8Unorm
        else {throw CloudRenderGraph.Issue.layout}
        let side=AircraftEnvironment.faceSize
        func cube(_ mips:Int)throws->MTLTexture {
            let d=MTLTextureDescriptor.textureCubeDescriptor(pixelFormat:.rgba16Float,size:side,mipmapped:true)
            d.mipmapLevelCount=mips;d.storageMode = .private
            d.usage=[.shaderRead,.shaderWrite,.pixelFormatView]
            guard let target=device.makeTexture(descriptor:d) else {throw CloudRenderGraph.Issue.layout}
            return target
        }
        func sliceView(_ t:MTLTexture,_ lod:Int)throws->MTLTexture {
            guard let view=t.makeTextureView(pixelFormat:.rgba16Float,textureType:.type2DArray,
                 levels:lod..<(lod+1),slices:0..<6) else {throw CloudRenderGraph.Issue.layout}
            return view
        }
        let src=try cube(9),dst=try cube(AircraftEnvironment.levels.count)
        let base=try sliceView(src,0),views=try AircraftEnvironment.levels.map {try sliceView(dst,$0.index)}
        func dispatch(_ e:MTLComputeCommandEncoder,_ n:Int) {
            e.dispatchThreads(MTLSize(width:n,height:n,depth:6),threadsPerThreadgroup:MTLSize(width:8,height:8,depth:1))
            e.endEncoding()
        }
        guard let capture=command.makeComputeCommandEncoder() else {throw CloudRenderGraph.Issue.encoder}
        var input=Sky(radiance)
        capture.setComputePipelineState(sky)
        capture.setBytes(&input,length:MemoryLayout<Sky>.stride,index:0)
        capture.setTexture(weather,index:0);capture.setTexture(detail,index:1);capture.setTexture(base,index:2)
        dispatch(capture,side)
        guard let blit=command.makeBlitCommandEncoder() else {throw CloudRenderGraph.Issue.encoder}
        blit.generateMipmaps(for:src);blit.endEncoding()
        for (level,target) in zip(AircraftEnvironment.levels,views) {
            guard let e=command.makeComputeCommandEncoder() else {throw CloudRenderGraph.Issue.encoder}
            var info=SIMD4(Float(level.roughness),Float(level.bias),Float(level.index),0)
            e.setComputePipelineState(filter)
            e.setBytes(&info,length:MemoryLayout<SIMD4<Float>>.stride,index:0)
            e.setTexture(src,index:0);e.setTexture(target,index:1)
            dispatch(e,level.side)
        }
        return Work(source:src,cube:dst,views:[base]+views)
    }

    @MainActor final class Live {
        let dfg,fallback:MTLTexture
        private let baker:AircraftEnvironmentMetal,queue:MTLCommandQueue
        private var cadence=AircraftEnvironment.Cadence()
        private var current:MTLTexture?
        private var disabled=false,active=false,busy=false

        init(device:MTLDevice)throws {
            baker=try AircraftEnvironmentMetal(device:device)
            let lut=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rg16Float,width:16,height:16,mipmapped:false)
            lut.storageMode = .shared;lut.usage = .shaderRead
            let placeholder=MTLTextureDescriptor.textureCubeDescriptor(pixelFormat:.rgba16Float,size:1,mipmapped:false)
            placeholder.storageMode = .private;placeholder.usage = .shaderRead
            guard let dfg=device.makeTexture(descriptor:lut),let fallback=device.makeTexture(descriptor:placeholder),
                  let queue=device.makeCommandQueue() else {throw CloudRenderGraph.Issue.layout}
            self.dfg=dfg;self.fallback=fallback;self.queue=queue
            AircraftIBL.table.withUnsafeBytes {
                dfg.replace(region:MTLRegionMake2D(0,0,16,16),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:64)
            }
        }
        func suspend() {
            if active {cadence.invalidate();current=nil;active=false}
        }
        func update(stamp:AircraftEnvironment.Stamp,radiance:AircraftEnvironment.Radiance,
                    weather:MTLTexture,detail:MTLTexture) {
            guard !disabled else {return}
            active=true
            guard !busy,let ticket=cadence.begin(stamp) else {return}
            guard let command=queue.makeCommandBuffer() else {
                _=cadence.finish(ticket,succeeded:false);return
            }
            busy=true
            do {
                let work=try baker.encode(command:command,radiance:radiance,weather:weather,detail:detail)
                command.addCompletedHandler { [weak self] end in
                    let success=end.status == .completed
                    Task { @MainActor [weak self] in
                        guard let self else {return}
                        self.busy=false
                        guard self.cadence.finish(ticket,succeeded:success) else {return}
                        if success {self.current=work.cube}
                        else {self.disabled=true;self.current=nil}
                    }
                }
                command.commit()
            } catch {
                _=cadence.finish(ticket,succeeded:false)
                disabled=true;current=nil;busy=false
            }
        }
        func ready(for stamp:AircraftEnvironment.Stamp)->MTLTexture? {
            guard active,!disabled,let committed=cadence.committed,committed.weather==stamp.weather,
                  stamp.elapsed>=committed.elapsed,abs(stamp.elevation-committed.elevation)<=6 else {return nil}
            return current
        }
    }

    // Deliberate offscreen smoke only. Nothing links the experimental
    // material draw to this result, and no artist or provider data is read.
    static func smoke()throws ->String {
        guard let gpu=MTLCreateSystemDefaultDevice(),let queue=gpu.makeCommandQueue(),
              let command=queue.makeCommandBuffer(),let capture=gpu.makeBuffer(length:6*6*256,options:.storageModeShared)
        else {throw CloudRenderGraph.Issue.layout}
        let wd=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:256,height:256,mipmapped:false)
        let dd=MTLTextureDescriptor()
        dd.textureType = .type3D;dd.pixelFormat = .rgba8Unorm;dd.width=64;dd.height=64;dd.depth=64
        wd.storageMode = .shared;dd.storageMode = .shared
        wd.usage = .shaderRead;dd.usage = .shaderRead
        guard let weather=gpu.makeTexture(descriptor:wd),let detail=gpu.makeTexture(descriptor:dd)
        else {throw CloudRenderGraph.Issue.layout}
        let weatherBytes=[UInt8](repeating:0,count:256*256*4),detailBytes=[UInt8](repeating:0,count:64*64*64*4)
        weatherBytes.withUnsafeBytes {
            weather.replace(region:MTLRegionMake2D(0,0,256,256),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:1024)
        }
        detailBytes.withUnsafeBytes {
            detail.replace(region:MTLRegionMake3D(0,0,0,64,64,64),mipmapLevel:0,slice:0,withBytes:$0.baseAddress!,
                           bytesPerRow:256,bytesPerImage:16_384)
        }
        let r=AircraftEnvironment.Radiance(weather:.skyClear,enabled:false,effects:false,cockpit:false,coverage:0,
            camera:SIMD3(0,1500,0),elevation:52,azimuth:180,elapsed:0,wind:.zero)
        let staged=try AircraftEnvironmentMetal(device:gpu).encode(command:command,radiance:r,weather:weather,detail:detail)
        guard let copy=command.makeBlitCommandEncoder() else {throw CloudRenderGraph.Issue.encoder}
        for l in AircraftEnvironment.levels {for face in 0..<6 {
            copy.copy(from:staged.cube,sourceSlice:face,sourceLevel:l.index,sourceOrigin:MTLOrigin(x:l.side/2,y:l.side/2,z:0),
                      sourceSize:MTLSize(width:1,height:1,depth:1),to:capture,destinationOffset:(l.index*6+face)*256,
                      destinationBytesPerRow:256,destinationBytesPerImage:256)
        }}
        copy.endEncoding();command.commit();command.waitUntilCompleted()
        guard command.status == .completed else {if let error=command.error {throw error};throw CloudRenderGraph.Issue.encoder}
        let pixels=capture.contents().assumingMemoryBound(to:UInt16.self)
        func halfValue(_ bits:UInt16)->Double {
            let exponent=Int(bits>>10&31),mantissa=Double(bits&1023)/1024
            let sign=bits&0x8000 == 0 ? 1.0 : -1.0
            if exponent==31 {return mantissa==0 ? sign * .infinity : .nan}
            return exponent==0 ? sign*mantissa/16384 : sign*(1+mantissa)*pow(2,Double(exponent-15))
        }
        for i in 0..<36 {
            let p=(0..<4).map {halfValue(pixels[i*128+$0])}
            guard p.allSatisfy({$0.isFinite && $0>=0}),p[3]==1,p[0]+p[1]+p[2]>0
            else {throw CloudRenderGraph.Issue.layout}
        }
        let v=1.0/Double(AircraftEnvironment.faceSize)
        let down=r.sample(SIMD3(v,-1,-v),weather:{_ in .zero},detail:{_ in .zero})
        let up=r.sample(SIMD3(v,1,v),weather:{_ in .zero},detail:{_ in .zero})
        for (face,want) in [(2,up),(3,down)] {
            for c in 0..<3 {
                let got=halfValue(pixels[face*128+c])
                guard abs(got-want[c])<0.003 else {throw CloudRenderGraph.Issue.layout}
            }
        }
        return "Aircraft environment cube: 6 faces × 6 levels, finite radiance and verified level-zero zenith/ground probes. No material BRDF."
    }

    static let source="""
    #include <metal_stdlib>
    using namespace metal;
    struct AircraftSky {float4 camera,sun,solar,zenith,mid,horizon,warm,cloudTop,cloudBase,ground,inputs;};
    float3 aircraftCubeDirection(uint3 i,uint side) {
        const float2 v=(float2(i.xy)+.5f)*2.f/float(side)-1.f;
        if(i.z==0u)return normalize(float3(1,-v.y,-v.x));
        if(i.z==1u)return normalize(float3(-1,-v.y,v.x));
        if(i.z==2u)return normalize(float3(v.x,1,v.y));
        if(i.z==3u)return normalize(float3(v.x,-1,-v.y));
        if(i.z==4u)return normalize(float3(v.x,-v.y,1));
        return normalize(float3(-v.x,-v.y,-1));
    }
    float3 aircraftEnvironmentRadiance(float3 n,constant AircraftSky &u,texture2d<float> weather,texture3d<float> detail) {
        const float limb=n.y+u.horizon.w,up=max(limb,0.f),high=smoothstep(3000.f,12000.f,u.camera.y);
        const float mid=1.f-exp(-up*(high*9.8f+9.2f)),zenith=pow(clamp(up,0.f,1.f),.53f);
        const float c=dot(n,u.sun.xyz),positive=max(c,0.f);
        const float warm=pow(clamp(c*.5f+.5f,0.f,1.f),3.8f)*(1.f-smoothstep(0.f,.23f,up))*(1.f-u.sun.w*.84f);
        const float band=(1.f-smoothstep(0.f,.062f,up))*smoothstep(-.07f,0.f,limb)*high*(1.f-u.sun.w*.72f);
        const float anti=pow(clamp(-c*.5f+.5f,0.f,1.f),2.4f)*(1.f-smoothstep(0.f,.24f,up))
            *(1.f-smoothstep(.12f,.46f,u.sun.y))*(1.f-u.sun.w);
        const float day=smoothstep(-.145f,.05f,u.sun.y);
        const float3 horizon=mix(u.horizon.xyz,u.warm.xyz,warm)+float3(.18,.38,.48)*(band*.14f*day)
            +float3(.12,.05,.14)*(anti*.35f*day);
        float3 sky=mix(mix(horizon,u.mid.xyz,mid),u.zenith.xyz,zenith);
        sky=mix(sky,u.horizon.xyz*.5f+u.cloudBase.xyz*.34f,smoothstep(0.f,.16f,-limb));
        const float mie=pow(positive,12.f)*.13f+pow(positive,145.f)*.72f+pow(positive,1700.f)*1.1f;
        sky+=u.solar.xyz*mie*mix(1.34f,.72f,smoothstep(.05f,.48f,up))*u.solar.w*smoothstep(-.06f,.02f,limb);
        if(u.inputs.z>.02f && n.y>.008f) {
            constexpr sampler tile(coord::normalized,address::repeat,filter::linear);
            const float alt=max(900.f,15500.f-u.camera.y),radial=(1.f-n.y*n.y)*(2.f/6371000.f);
            const float t=2.f*alt/(n.y+sqrt(n.y*n.y+alt*radial));
            const float2 p=u.camera.xz+u.inputs.xy+n.xz*t+u.camera.w*4.f;
            const float4 w=weather.sample(tile,p*.0000095f,level(0.f));
            const float2 ice=float2(dot(p,float2(.78,.62)),dot(p,float2(-.62,.78)))*float2(.000026,.000037)+w.gb*.29f;
            const float4 drift=detail.sample(tile,float3(ice,.52),level(0.f));
            const float2 ribbons=float2(ice.x+ice.y*.35f,ice.y-ice.x*.18f)*float2(1.1,3.4)+drift.gb*.092f;
            const float4 filament=detail.sample(tile,float3(ribbons,.15),level(0.f));
            const float4 fiber=detail.sample(tile,float3(ribbons*float2(1.65,3.2)+filament.ba*.135f,.73),level(0.f));
            const float opacity=smoothstep(.405f,.768f,filament.r*.38f+fiber.r*.23f+drift.r*.39f)
                *smoothstep(.17f,.69f,w.r)*smoothstep(.015f,.25f,n.y)*u.inputs.z*.66f;
            sky=mix(sky,mix(u.cloudTop.xyz,u.solar.xyz,pow(positive,3.2f)*.5f+.32f),clamp(opacity,0.f,.64f));
        }
        return mix(u.ground.xyz,sky,smoothstep(-.4f,.04f,n.y));
    }
    kernel void aircraftEnvironmentSky(texture2d<float> weather [[texture(0)]],texture3d<float> detail [[texture(1)]],
        texture2d_array<half,access::write> out [[texture(2)]],constant AircraftSky &u [[buffer(0)]],
        uint3 i [[thread_position_in_grid]]) {
        if(i.x>=out.get_width() || i.y>=out.get_height() || i.z>=6u) return;
        out.write(half4(half3(aircraftEnvironmentRadiance(aircraftCubeDirection(i,out.get_width()),u,weather,detail)),half(1.f)),i.xy,i.z);
    }
    kernel void aircraftEnvironmentFilter(texturecube<float> src [[texture(0)]],texture2d_array<half,access::write> out [[texture(1)]],
        constant float4 &info [[buffer(0)]],uint3 i [[thread_position_in_grid]]) {
        if(i.x>=out.get_width() || i.y>=out.get_height() || i.z>=6u) return;
        constexpr sampler linear(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        const float3 n=aircraftCubeDirection(i,out.get_width());
        if(info.z<.5f) {out.write(half4(src.sample(linear,n,level(0.f))),i.xy,i.z);return;}
        const float a=info.x*info.x,a2=a*a;
        float3 sum=0;float weights=0;
        if(info.z<2.5f) {
            const float3 t=normalize(cross(abs(n.z)<.999f ? float3(0,0,1):float3(1,0,0),n)),b=cross(n,t);
            for(uint k=0;k<256u;k++) {
                const float x=float(k)/256.f,inv=1.f/(1.f-x+a2*x),nl=(1.f-x-a2*x)*inv;
                if(nl<=0.f) continue;
                const float phi=float(reverse_bits(k))*(6.28318530718f/4294967296.f);
                const float s=a*2.f*sqrt(x*(1.f-x))*inv;
                const float3 ray=n*nl+(t*cos(phi)+b*sin(phi))*s;
                const float lod=max(log2(a2*inv)+info.y,0.f);
                sum+=src.sample(linear,ray,level(lod)).rgb*nl;weights+=nl;
            }
        } else {
            for(uint f=0;f<3u;f++) for(uint y=0;y<16u;y++) for(uint x=0;x<16u;x++) {
                const float2 q=(float2(x,y)+.5f)*.125f-1.f;
                const float3 p=f==0u ? float3(1,q):f==1u ? float3(q.x,1,q.y):float3(q,1);
                const float inv=rsqrt(dot(q,q)+1.f),d=dot(n,p),nl=abs(d)*inv;
                const float denom=a2+1.f+(a2-1.f)*nl,w=nl*inv*inv*inv/(denom*denom);
                sum+=src.sample(linear,d<0.f ? -p:p,level(4.f)).rgb*w;weights+=w;
            }
        }
        out.write(half4(half3(weights>0.f ? sum/weights:src.sample(linear,n,level(0.f)).rgb),half(1.f)),i.xy,i.z);
    }
    """
}
#endif

// Metal translation of the two Tailfin cloud-volume.ts cache bake stages.
// This source is staged independently from the opt-in direct-density preview.
enum CloudCacheMetal {
    static let source = """
struct TailfinCascade {
    float4 placement; // center x/z, horizontal span, base altitude
    float4 dimensions; // side, layers, height, combined extinction
    float4 light; // sun direction xyz
};

float3 tailfinVoxelCenter(uint3 i, TailfinCascade c) {
    return (float3(i)+0.5f)/float3(c.dimensions.x,c.dimensions.x,c.dimensions.y);
}
float3 tailfinVoxelPosition(float3 p, TailfinCascade c) {
    return float3((p.x-0.5f)*c.placement.z+c.placement.x,
                  p.z*c.dimensions.z+c.placement.w,
                  (p.y-0.5f)*c.placement.z+c.placement.y);
}

kernel void tailfinBakeCloudField(texture3d<float,access::sample> noise [[texture(0)]],
                                 texture2d<float,access::sample> weather [[texture(1)]],
                                 texture3d<float,access::write> field [[texture(2)]],
                                 constant CloudFieldUniforms &u [[buffer(0)]],
                                 constant TailfinCascade &c [[buffer(1)]],
                                 uint3 i [[thread_position_in_grid]]) {
    if(any(i >= uint3(field.get_width(),field.get_height(),field.get_depth()))) return;
    field.write(originalCloudField(tailfinVoxelPosition(tailfinVoxelCenter(i,c),c),u,noise,weather),i);
}

// Keep interpolation in Float32. Filter hardware may quantize fractions or
// intermediate UNORM values; the optical path integrates small errors over
// many taps. This is the original clamp-to-edge, normalized, level-zero filter.
struct TailfinCloudAxis { uint lo, hi; float fraction; };
TailfinCloudAxis tailfinCloudAxis(float coordinate, uint size) {
    const float texel=clamp(coordinate,0.0f,1.0f)*float(size)-0.5f;
    const float lower=floor(texel);
    const int last=int(size)-1;
    return {uint(clamp(int(lower),0,last)),uint(clamp(int(lower)+1,0,last)),texel-lower};
}
float tailfinCloudAlpha(texture3d<float,access::read> field,float3 uv) {
    const auto x=tailfinCloudAxis(uv.x,field.get_width());
    const auto y=tailfinCloudAxis(uv.y,field.get_height());
    const auto z=tailfinCloudAxis(uv.z,field.get_depth());
    const float ll=mix(field.read(uint3(x.lo,y.lo,z.lo)).a,field.read(uint3(x.hi,y.lo,z.lo)).a,x.fraction);
    const float lh=mix(field.read(uint3(x.lo,y.hi,z.lo)).a,field.read(uint3(x.hi,y.hi,z.lo)).a,x.fraction);
    const float hl=mix(field.read(uint3(x.lo,y.lo,z.hi)).a,field.read(uint3(x.hi,y.lo,z.hi)).a,x.fraction);
    const float hh=mix(field.read(uint3(x.lo,y.hi,z.hi)).a,field.read(uint3(x.hi,y.hi,z.hi)).a,x.fraction);
    return mix(mix(ll,lh,y.fraction),mix(hl,hh,y.fraction),z.fraction);
}

kernel void tailfinBakeCloudLight(texture3d<float,access::read> field [[texture(0)]],
                                 texture3d<float,access::write> output [[texture(1)]],
                                 constant TailfinCascade &c [[buffer(0)]],
                                 uint3 i [[thread_position_in_grid]]) {
    if(any(i >= uint3(output.get_width(),output.get_height(),output.get_depth()))) return;
    const float3 start=tailfinVoxelCenter(i,c);
    const float3 dir=float3(c.light.xz/c.placement.z,c.light.y/c.dimensions.z);
    constexpr float curvature=0.5f/6371000.0f;
    float sun=0, sky=0, distance=180, step=84;
    for(uint sampleIndex=0;sampleIndex<18;++sampleIndex) {
        const float t=distance+step*0.5f;
        const float3 uv=start+dir*t;
        const float edge=max(abs(uv.x-0.5f),abs(uv.y-0.5f));
        const float inside=1.0f-smoothstep(0.47f,0.5f,edge);
        const float up=t*t*curvature/c.dimensions.z;
        const float hit=tailfinCloudAlpha(field,uv+float3(0,0,up));
        sun+=hit*step*inside;
        if(sampleIndex<11) {
            sky+=tailfinCloudAlpha(field,start+float3(0,0,t/c.dimensions.z))*step;
        }
        distance+=step;
        step*=1.262f;
    }
    const float tau=sun*c.dimensions.w, upTau=sky*c.dimensions.w;
    output.write(exp(float4(tau*(-0.66f),tau*(-0.103f),upTau*(-0.076f),tau*(-0.022f))),i);
}
"""
}

#if os(macOS)
import Foundation
import Metal
import TailfinCore

/// Keeps a native field/light pair and encodes work in a single ordered command buffer.
/// Not used by either interactive renderer until native compute/readback verification.
struct CloudCacheBakeMetal {
    struct Input {
        var layers, style, coverage: SIMD4<Float>
    }
    struct Cascade {
        var placement, dimensions, light: SIMD4<Float>
    }
    let fieldPipeline, lightPipeline:MTLComputePipelineState
    let field, light:MTLTexture
    let grid:MTLSize
    enum Error: Swift.Error { case invalidLayout, unavailable }

    init(device:MTLDevice, side:Int, layers:Int) throws {
        guard (1...256).contains(side),(1...56).contains(layers) else { throw Error.invalidLayout }
        let code="#include <metal_stdlib>\nusing namespace metal;\n"+CloudFieldMetal.source+"\n"+CloudCacheMetal.source
        let lib=try device.makeLibrary(source:code,options:nil)
        guard let f=lib.makeFunction(name:"tailfinBakeCloudField"),let l=lib.makeFunction(name:"tailfinBakeCloudLight")
        else { throw Error.unavailable }
        fieldPipeline=try device.makeComputePipelineState(function:f)
        lightPipeline=try device.makeComputePipelineState(function:l)
        let d=MTLTextureDescriptor()
        d.textureType = .type3D
        d.pixelFormat = .rgba8Unorm
        d.width=side; d.height=side; d.depth=layers
        d.usage=[.shaderRead,.shaderWrite]; d.storageMode = .private
        guard let field=device.makeTexture(descriptor:d),let light=device.makeTexture(descriptor:d) else { throw Error.unavailable }
        self.field=field; self.light=light
        grid=MTLSize(width:side,height:side,depth:layers)
    }

    func encode(fieldInput:Input,cascade:Cascade,noise:MTLTexture,weather:MTLTexture,
                command:MTLCommandBuffer,bakeField:Bool=true,bakeLight:Bool=true) throws {
        var input=fieldInput,c=cascade
        guard c.dimensions.x==Float(grid.width),c.dimensions.y==Float(grid.depth),
              c.placement.z>0,c.dimensions.z>0,!bakeField || bakeLight else { throw Error.invalidLayout }
        if bakeField {
            guard let shape=command.makeComputeCommandEncoder() else {throw Error.unavailable}
            shape.setComputePipelineState(fieldPipeline)
            shape.setTexture(noise,index:0);shape.setTexture(weather,index:1);shape.setTexture(field,index:2)
            shape.setBytes(&input,length:MemoryLayout<Input>.stride,index:0)
            shape.setBytes(&c,length:MemoryLayout<Cascade>.stride,index:1)
            dispatch(shape,fieldPipeline)
            shape.endEncoding()
        }
        if bakeLight {
            guard let optical=command.makeComputeCommandEncoder() else {throw Error.unavailable}
            optical.setComputePipelineState(lightPipeline)
            optical.setTexture(field,index:0);optical.setTexture(light,index:1)
            optical.setBytes(&c,length:MemoryLayout<Cascade>.stride,index:0)
            dispatch(optical,lightPipeline)
            optical.endEncoding()
        }
    }

    private func dispatch(_ e:MTLComputeCommandEncoder,_ p:MTLComputePipelineState) {
        let x=min(grid.width,p.threadExecutionWidth)
        let group=MTLSize(width:x,height:min(4,max(1,p.maxTotalThreadsPerThreadgroup/x)),depth:1)
        e.dispatchThreads(grid,threadsPerThreadgroup:group)
    }
}
#endif

#if os(macOS)
extension CloudCacheBakeMetal {
    /// A small offscreen compiler/dispatch/readback gate; no windows or user inputs.
    @MainActor static func selfCheck() throws -> String {
        guard let device=MTLCreateSystemDefaultDevice(),let queue=device.makeCommandQueue() else { throw Error.unavailable }
        let side=16,layers=8
        let bake=try Self(device:device,side:side,layers:layers)
        let styles: [Weather] = [.goldenCumulus,.overcastRain,.thunderstorm,.imcStorm]
        let noiseBytes=CloudTextures.baseRGBA(),mapBytes=CloudTextures.weatherRGBA()
        let cpu=CloudField(base:noiseBytes,weather:mapBytes)
        let d=MTLTextureDescriptor()
        d.textureType = .type3D; d.pixelFormat = .rgba8Unorm
        d.width=96; d.height=96; d.depth=96; d.storageMode = .shared; d.usage = .shaderRead
        let w=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:256,height:256,mipmapped:false)
        w.storageMode = .shared; w.usage = .shaderRead
        let row=256, image=row*side,length=image*layers
        guard let noise=device.makeTexture(descriptor:d),let weather=device.makeTexture(descriptor:w),
              let actualField=device.makeBuffer(length:length,options:.storageModeShared),
              let actualLight=device.makeBuffer(length:length,options:.storageModeShared)
        else { throw Error.unavailable }
        noiseBytes.withUnsafeBytes {
            noise.replace(region:MTLRegionMake3D(0,0,0,96,96,96),mipmapLevel:0,slice:0,
                withBytes:$0.baseAddress!,bytesPerRow:96*4,bytesPerImage:96*96*4)
        }
        mapBytes.withUnsafeBytes {
            weather.replace(region:MTLRegionMake2D(0,0,256,256),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:256*4)
        }

        let sun=SIMD3<Double>(0.36,0.84,-0.4)
        let hero=SIMD2<Double>(900,-500)
        let layout=CloudCascade.Layout(side:side,layers:layers,spacing:160)
        var maxField=0,maxLight=0
        var lightWorst="none"
        func quantized(_ x:Double)->Int { Int((min(1,max(0,x))*255).rounded(.toNearestOrEven)) }
        for (mode,weatherStyle) in styles.enumerated() {
            let style=weatherStyle.style
            let coverage=[0.22,0.87,0.52,0.95][mode]
            let grid=CloudCascade(layout:layout,focus:SIMD2(Double(mode*2200),Double(mode*(-1903))),
                                  cloudBase:style.cloudBase,cloudTop:style.cloudTop)
            let sigma=style.densityMultiplier*style.extinctionSigma
            let u=Input(layers:SIMD4(Float(style.cloudBase),Float(style.cloudTop),Float(style.stormDarkening),Float(style.overcastMix)),
                        style:SIMD4(Float(hero.x),Float(hero.y),Float(style.heroClearance),Float(style.imcCoreStrength)),
                        coverage:SIMD4(Float(coverage),0,0,0))
            let c=Cascade(placement:SIMD4(Float(grid.center.x),Float(grid.center.y),Float(layout.span),Float(grid.base)),
                          dimensions:SIMD4(Float(side),Float(layers),Float(grid.height),Float(sigma)),
                          light:SIMD4(Float(sun.x),Float(sun.y),Float(sun.z),0))
            guard let command=queue.makeCommandBuffer() else { throw Error.unavailable }
            try bake.encode(fieldInput:u,cascade:c,noise:noise,weather:weather,command:command)
            guard let blit=command.makeBlitCommandEncoder() else { throw Error.unavailable }
            for (src,dst) in [(bake.field,actualField),(bake.light,actualLight)] {
                blit.copy(from:src,sourceSlice:0,sourceLevel:0,sourceOrigin:.init(x:0,y:0,z:0),
                    sourceSize:bake.grid,to:dst,destinationOffset:0,destinationBytesPerRow:row,destinationBytesPerImage:image)
            }
            blit.endEncoding()
            command.commit()
            command.waitUntilCompleted()
            guard command.status == .completed else { throw command.error ?? Error.unavailable }
            let field=UnsafeRawBufferPointer(start:actualField.contents(),count:length)
            let light=UnsafeRawBufferPointer(start:actualLight.contents(),count:length)
            func axis(_ p:Double,_ n:Int)->(Int,Int,Double) {
                let t=max(0,min(1,p))*Double(n)-0.5
                let i=Int(floor(t)); return (min(n-1,max(0,i)),min(n-1,max(0,i+1)),t-Double(i))
            }
            func sampleAlpha(_ p:SIMD3<Double>)->Double {
                let (x,X,tx)=axis(p.x,side),(y,Y,ty)=axis(p.y,side),(z,Z,tz)=axis(p.z,layers)
                func value(_ x:Int,_ y:Int,_ z:Int)->Double { Double(field[z*image+y*row+x*4+3])/255 }
                func mix(_ a:Double,_ b:Double,_ t:Double)->Double { a+(b-a)*t }
                func layer(_ z:Int)->Double {
                    mix(mix(value(x,y,z),value(X,y,z),tx),mix(value(x,Y,z),value(X,Y,z),tx),ty)
                }
                return mix(layer(z),layer(Z),tz)
            }
            for z in 0..<layers {
                for y in 0..<side {
                    for x in 0..<side {
                        let uv=grid.voxel(SIMD3(Int32(x),Int32(y),Int32(z)))
                        let expected=cpu.sample(grid.position(uv),style:style,coverage:coverage,hero:hero)
                        let expectedLight=grid.transmittance(at:uv,light:sun,sigma:sigma,sample:sampleAlpha)
                        let offset=z*image+y*row+x*4
                        for i in 0..<4 {
                            maxField=max(maxField,abs(quantized(expected[i])-Int(field[offset+i])))
                            let expectedCode=quantized(expectedLight[i]),actualCode=Int(light[offset+i])
                            let delta=abs(expectedCode-actualCode)
                            if delta>maxLight {
                                maxLight=delta
                                lightWorst="\(weatherStyle.rawValue) voxel (\(x),\(y),\(z)) channel \(i), CPU \(expectedCode), GPU \(actualCode)"
                            }
                        }
                    }
                }
            }
        }
        guard maxField<=2,maxLight<=2 else {
            throw NSError(domain:"Tailfin cache parity: field \(maxField), light \(maxLight) UNORM codes · worst light: \(lightWorst)",code:8)
        }
        return "\(device.name): \(side*side*layers*styles.count) field and light cells; max \(maxField)/\(maxLight) UNORM codes."
    }
}
#endif

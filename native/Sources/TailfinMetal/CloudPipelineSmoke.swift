#if os(macOS)
import Foundation
import Metal
import simd

/// Bounded, synthetic, offscreen smoke for the staged three-pass graph. No
/// device/window expected in CI on the portable Linux development machine.
@MainActor enum CloudPipelineSmoke {
    struct RawUniforms {
        var camera,rawSetup,weather,optical,sun,solarColor,baseAmbient,topAmbient,groundBounce:SIMD4<Float>
        var cacheNear,cacheFar,history,midSky,horizon,warmSky,zenithSky:SIMD4<Float>
        var nearSpecial,portWing,starboardWing,flash,flashAxis:SIMD4<Float>
        var inverseProjection,cameraWorld:simd_float4x4
        var volumeLightDirection:SIMD4<Float> = .zero
        var volumeLightColor:SIMD4<Float> = .zero
    }
    struct ResolveUniforms {
        var rawAndResolvedSize,subpixelHistory,position,windAndEffects,atmosphere:SIMD4<Float>
        var inverseProjection,cameraWorld,previousViewProjection:simd_float4x4
    }
    enum Failure:LocalizedError {
        case absent(String), mismatch(String)
        var errorDescription:String? {
            switch self {
            case .absent(let n): "Metal cloud smoke could not allocate or load "+n
            case .mismatch(let n): "Metal cloud smoke result disagrees: "+n
            }
        }
    }

    static func run() throws -> String {
        guard let gpu=MTLCreateSystemDefaultDevice(),let queue=gpu.makeCommandQueue() else { throw Failure.absent("Metal device") }
        let code="#include <metal_stdlib>\nusing namespace metal;\n"+CloudMoistureMetal.source+"\n"
            + CloudRawMetal.source+"\n"+CloudTemporalMetal.source+"\n"+CloudCompositeMetal.source
        let library=try gpu.makeLibrary(source:code,options:nil)
        func pipeline(_ n:String)throws->MTLComputePipelineState {
            guard let fn=library.makeFunction(name:n) else { throw Failure.absent(n) }
            return try gpu.makeComputePipelineState(function:fn)
        }
        let rawPipeline=try pipeline("tailfinRawClouds")
        let resolvePipeline=try pipeline("tailfinResolveClouds")
        let compositePipeline=try pipeline("tailfinCompositeClouds")
        let size=8, group=MTLSize(width:size,height:size,depth:1)
        func tex2(_ format:MTLPixelFormat,_ usage:MTLTextureUsage)throws->MTLTexture {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:size,height:size,mipmapped:false)
            d.storageMode = .shared; d.usage=usage
            guard let t=gpu.makeTexture(descriptor:d) else {throw Failure.absent("8×8 texture")}
            return t
        }
        func tex3(_ value:SIMD4<UInt8>)throws->MTLTexture {
            let d=MTLTextureDescriptor()
            d.textureType = .type3D;d.pixelFormat = .rgba8Unorm
            d.width=4;d.height=4;d.depth=4;d.storageMode = .shared;d.usage = .shaderRead
            guard let t=gpu.makeTexture(descriptor:d) else {throw Failure.absent("4³ fixture")}
            Array(repeating:value,count:64).withUnsafeBytes {
                t.replace(region:MTLRegionMake3D(0,0,0,4,4,4),mipmapLevel:0,slice:0,
                    withBytes:$0.baseAddress!,bytesPerRow:16,bytesPerImage:64)
            }
            return t
        }

        let z=try tex2(.r32Float,.shaderRead), src=try tex2(.rgba16Float,.shaderRead), rank=try tex2(.rgba8Unorm,.shaderRead)
        let raw=try tex2(.rgba16Float,[.shaderRead,.shaderWrite]),meta=try tex2(.rgba16Float,[.shaderRead,.shaderWrite])
        let prior=try tex2(.rgba16Float,.shaderRead), resolved=try tex2(.rgba16Float,[.shaderRead,.shaderWrite])
        let target=try tex2(.rgba16Float,[.shaderRead,.shaderWrite]), map=try tex2(.rgba8Unorm,.shaderRead)
        let field=try tex3(SIMD4(255,128,128,180)),light=try tex3(SIMD4(180,205,200,240)),detail=try tex3(SIMD4(240,128,128,128))
        let region=MTLRegionMake2D(0,0,size,size)
        Array(repeating:Float(2300),count:size*size).withUnsafeBytes {
            z.replace(region:region,mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:size*4)
        }
        Array(repeating:SIMD4<Float16>(0.2,0.3,0.4,1),count:size*size).withUnsafeBytes {
            src.replace(region:region,mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:size*8)
        }
        Array(repeating:SIMD4<Float16>(0.6,0.2,0.1,0.38),count:size*size).withUnsafeBytes {
            prior.replace(region:region,mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:size*8)
        }
        Array(repeating:SIMD4<UInt8>(128,104,168,122),count:size*size).withUnsafeBytes {
            rank.replace(region:region,mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:size*4)
            map.replace(region:region,mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:size*4)
        }

        let mid=matrix_identity_float4x4
        var rawU=RawUniforms(camera:SIMD4(0,4000,0,1/Float(size)),
            rawSetup:SIMD4(Float(size),Float(size),0,0),weather:SIMD4(2400,7800,0,0),
            optical:SIMD4(0,1.22,0,0),sun:SIMD4(0,0.8,-0.6,0.4),solarColor:SIMD4(1,0.78,0.57,0.00002),
            baseAmbient:SIMD4(0.25,0.35,0.46,0),topAmbient:SIMD4(0.72,0.82,0.92,0),groundBounce:SIMD4(0.27,0.35,0.42,0),
            cacheNear:SIMD4(0,0,40960,0),cacheFar:SIMD4(0,0,249600,0),history:SIMD4(1,0,0,0),
            midSky:SIMD4(0.4,0.5,0.75,0),horizon:SIMD4(0.51,0.64,0.8,0),
            warmSky:SIMD4(0.77,0.54,0.31,0),zenithSky:SIMD4(0.21,0.37,0.78,0),
            nearSpecial:SIMD4(0,2,0.8,0),portWing:.zero,starboardWing:.zero,flash:.zero,flashAxis:.zero,
            inverseProjection:mid,cameraWorld:mid)
        var resolveU=ResolveUniforms(rawAndResolvedSize:SIMD4(repeating:Float(size)),subpixelHistory:.zero,
            position:SIMD4(0,4000,0,0),windAndEffects:.zero,atmosphere:.zero,inverseProjection:mid,cameraWorld:mid,
            previousViewProjection:mid)
        var compositor:Float=1

        func runStage(_ command:MTLCommandBuffer,_ p:MTLComputePipelineState,_ textures:[MTLTexture],
                      _ configure:(MTLComputeCommandEncoder)->Void) throws {
            guard let e=command.makeComputeCommandEncoder() else {throw Failure.absent("encoder")}
            e.setComputePipelineState(p)
            for (index,texture) in textures.enumerated() {e.setTexture(texture,index:index)}
            configure(e)
            e.dispatchThreads(group,threadsPerThreadgroup:MTLSize(width:8,height:4,depth:1))
            e.endEncoding()
        }
        func read(_ t:MTLTexture)->[SIMD4<Float16>] {
            var result=Array(repeating:SIMD4<Float16>.zero,count:size*size)
            result.withUnsafeMutableBytes {
                t.getBytes($0.baseAddress!,bytesPerRow:size*8,from:region,mipmapLevel:0)
            }
            return result
        }
        for mode in 0..<3 {
            let cloudy=mode>0
            rawU.optical.x=cloudy ? 0.023 : 0
            rawU.history.w=mode==2 ? 0.85 : 0
            rawU.nearSpecial.x=mode==2 ? 0.92 : 0
            guard let command=queue.makeCommandBuffer() else {throw Failure.absent("command buffer")}
            try runStage(command,rawPipeline,[z,rank,field,field,light,light,detail,raw,meta,map,field]) {
                $0.setBytes(&rawU,length:MemoryLayout<RawUniforms>.stride,index:0)
            }
            try runStage(command,resolvePipeline,[raw,meta,prior,z,resolved]) {
                $0.setBytes(&resolveU,length:MemoryLayout<ResolveUniforms>.stride,index:0)
            }
            try runStage(command,compositePipeline,[src,z,resolved,target]) {
                $0.setBytes(&compositor,length:MemoryLayout<Float>.stride,index:0)
            }
            command.commit();command.waitUntilCompleted()
            guard command.status == .completed else {throw command.error ?? Failure.absent("GPU completion")}
            let fields=read(raw),depths=read(meta),resolvedCloud=read(resolved),composed=read(target)
            guard (fields+depths+resolvedCloud+composed).allSatisfy({
                $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite
            }) else {throw Failure.mismatch("nonfinite raw or resolved component")}
            if cloudy {
                guard fields.contains(where:{$0.w<0.85 && $0.x>0}),
                      composed.contains(where:{abs(Float($0.x)-0.2)>0.02})
                else {throw Failure.mismatch("cloud injection did not propagate")}
            } else {
                guard fields.allSatisfy({$0==SIMD4<Float16>(0,0,0,1)}),
                      composed.allSatisfy({abs(Float($0.x)-0.2)<0.001 && $0.w==0})
                else {throw Failure.mismatch("clear scene changed")}
            }
        }
        return "\(gpu.name): verified clear/cloudy/IMC 8×8 raw → resolve → composite smoke."
    }
}
#endif

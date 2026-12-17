#if os(macOS)
import Foundation
import Metal
import simd
import TailfinCore

/// Staged native pass graph. The caller supplies rendered scene color, linear
/// scene distance, and both *completed* cloud cache cascades. The existing
/// FlightView does not opt in until Apple validation.
@MainActor final class CloudRenderGraph {
    typealias Raw = CloudPipelineSmoke.RawUniforms
    typealias Resolve = CloudPipelineSmoke.ResolveUniforms
    enum Issue:Error {case pipeline,texture,layout,encoder}
    /// Actual values bound by this encode, not a reconstructed frame budget.
    /// The caller may use them as evidence only after the owning command completes.
    struct TemporalState:Encodable,Sendable {
        let sample:Int
        let subpixel:[Float]
        let historyValid:Bool
        let motionFactor:Float
        let windStepMetres:[Float]
        let windOffsetMetres:[Float]
        let localInCloud:Float
        let cloudTop:Float
        let rawSize:[Int]
        let resolveSize:[Int]
    }
    struct Encoded {
        let serial:UInt64
        let temporal:TemporalState?
    }
    struct StoredRawDepth {
        let owner:ObjectIdentifier
        let attachment:MTLTexture
    }
    struct Inputs {
        let scene,distance,ranks,nearField,farField,nearLight,farLight,detail,weather,noise:MTLTexture
        var storedRawDepth:StoredRawDepth?=nil
    }
    private struct Targets {
        let raw,metadata:MTLTexture
        let accum:[MTLTexture]
    }
    private let gpu:MTLDevice
    private let storage:MTLStorageMode
    private let rawState,resolveState,compositeState,clearState:MTLComputePipelineState
    private let cockpitWispsState,strictCockpitWispsState,strictRawState:MTLComputePipelineState?
    private var schedule=CloudFrameSchedule()
    private var targets:Targets?
    private var tracking:UInt64?
    private var pendingResolved:MTLTexture?
    func resolvedTexture(serial:UInt64)->MTLTexture? {tracking==serial ? pendingResolved : nil}
    var isEncoding:Bool {tracking != nil}
    private(set) var completedOutput:MTLTexture?

    init(gpu:MTLDevice, storage:MTLStorageMode = .private,cockpitWisps:Bool=false,
         strictRawDepth:Bool=false,strictCockpitWisps:Bool=false) throws {
        self.gpu=gpu;self.storage=storage
        let clear="""
            kernel void tailfinClearCloud(texture2d<float,access::write> image [[texture(0)]],
                                          uint2 pixel [[thread_position_in_grid]]) {
                if(all(pixel<uint2(image.get_width(),image.get_height()))) image.write(float4(0,0,0,1),pixel);
            }
            """
        let shaderParts: [String] = [
            "#include <metal_stdlib>\nusing namespace metal;\n",
            CloudMoistureMetal.source, "\n",
            CloudRawMetal.source, "\n",
            CloudTemporalMetal.source, "\n",
            CloudCompositeMetal.source, "\n",
            (cockpitWisps ? CloudCockpitWispsMetal.source+"\n":""),
            clear
        ]
        let source=shaderParts.joined()
        let lib=try gpu.makeLibrary(source:source,options:nil)
        func named(_ name:String)throws->MTLComputePipelineState {
            guard let f=lib.makeFunction(name:name) else {throw Issue.pipeline}
            return try gpu.makeComputePipelineState(function:f)
        }
        rawState=try named("tailfinRawClouds")
        if strictRawDepth {
            // Optional specialization: compilation failure keeps the old HDR path.
            let strictSource=["#include <metal_stdlib>\nusing namespace metal;",
                "#define TAILFIN_STRICT_RAW_SCENE_DEPTH 1",CloudMoistureMetal.source,
                StrictRawSceneDepth.source,CloudRawMetal.source].joined(separator:"\n")
            if let library=try? gpu.makeLibrary(source:strictSource,options:nil),
               let f=library.makeFunction(name:"tailfinRawClouds") {
                strictRawState=try? gpu.makeComputePipelineState(function:f)
            } else {strictRawState=nil}
        } else {strictRawState=nil}
        resolveState=try named("tailfinResolveClouds")
        compositeState=try named("tailfinCompositeClouds")
        cockpitWispsState=cockpitWisps ? try named("tailfinCompositeCockpitWisps"):nil
        clearState=try named("tailfinClearCloud")
        if strictCockpitWisps {
            // A missing optional strict program never withholds the base HDR graph.
            let strictComposite=source+"\n"+(cockpitWisps ? "" : CloudCockpitWispsMetal.source)
            if let library=try? gpu.makeLibrary(source:strictComposite,options:nil),
               let function=library.makeFunction(name:"tailfinCompositeCockpitWisps") {
                strictCockpitWispsState=try? gpu.makeComputePipelineState(function:function)
            } else {strictCockpitWispsState=nil}
        } else {strictCockpitWispsState=nil}
    }

    func resetHistory() {schedule.reset()}

    /// Returns false if a prior command is in flight or a disabled frame
    /// already has cleared history. The caller retains fallback presentation.
    /// A successful encoding must be committed or explicitly abandoned.
    func encode(_ command:MTLCommandBuffer,inputs:Inputs,target:MTLTexture,quality:FlightQuality,
                history:CloudHistory.Step,enabled:Bool,rawUniform:Raw,resolveUniform:Resolve,observeTemporal:Bool=false,
                cockpitWispsForward:SIMD3<Float>?=nil,strictCockpitWispsForward:SIMD3<Float>?=nil,
                notify:(LiveHDRPolicy.Stage)throws->Void = {_ in}) throws -> Encoded? {
        guard target.width==inputs.scene.width,target.height==inputs.scene.height,
              target.width==inputs.distance.width,target.height==inputs.distance.height,
              target !== inputs.scene,target !== inputs.distance else {throw Issue.layout}
        guard let work=schedule.begin(width:target.width,height:target.height,quality:quality,
                                      enabled:enabled,history:history) else { return nil }
        let temporal:TemporalState?
        do {
            let textures:Targets
            if !work.allocate,let targets {textures=targets}
            else {
                textures=try make(work.size)
                targets=textures
            }
            if work.kind == .clear {
                temporal=nil
                for texture in [textures.raw,textures.metadata]+textures.accum {
                    try stage(command,clearState,[texture],width:texture.width,height:texture.height){_ in}
                }
            } else {
                var raw=rawUniform,resolve=resolveUniform
                raw.rawSetup=SIMD4(Float(work.size.raw.x),Float(work.size.raw.y),Float(work.jitter.x),Float(work.jitter.y))
                raw.camera.w=1/Float(work.size.raw.y)
                raw.history.x=Float(history.sample)
                resolve.rawAndResolvedSize=SIMD4(Float(work.size.raw.x),Float(work.size.raw.y),
                                                Float(work.size.resolved.x),Float(work.size.resolved.y))
                resolve.subpixelHistory=SIMD4(Float(work.jitter.x),Float(work.jitter.y),work.historyValid ? 1 : 0,Float(history.motion))
                resolve.windAndEffects.x=Float(history.wind.x);resolve.windAndEffects.y=Float(history.wind.y)
                let prev=history.previous
                resolve.previousViewProjection=simd_float4x4(columns:(SIMD4<Float>(prev.c0),SIMD4<Float>(prev.c1),
                    SIMD4<Float>(prev.c2),SIMD4<Float>(prev.c3)))
                let rawProgram:MTLComputePipelineState,storedDepth:MTLTexture?
                if let strictRawState,let stored=inputs.storedRawDepth,stored.owner==ObjectIdentifier(command),
                   stored.attachment.device === gpu,stored.attachment.pixelFormat == .depth32Float,
                   stored.attachment.textureType == .type2D,stored.attachment.sampleCount==1,
                   stored.attachment.usage.contains(.shaderRead),stored.attachment.width==inputs.distance.width,
                   stored.attachment.height==inputs.distance.height {
                    rawProgram=strictRawState;storedDepth=stored.attachment
                } else {rawProgram=rawState;storedDepth=nil}
                try notify(.raw)
                try stage(command,rawProgram,[inputs.distance,inputs.ranks,inputs.nearField,inputs.farField,
                    inputs.nearLight,inputs.farLight,inputs.detail,textures.raw,textures.metadata,inputs.weather,inputs.noise],
                    width:textures.raw.width,height:textures.raw.height) {
                        if let storedDepth {$0.setTexture(storedDepth,index:StrictRawSceneDepth.textureSlot)}
                        $0.setBytes(&raw,length:MemoryLayout<Raw>.stride,index:0)
                }
                let resolved=textures.accum[work.writeSlot]
                try notify(.resolve)
                try stage(command,resolveState,[textures.raw,textures.metadata,textures.accum[work.readSlot],inputs.distance,resolved],
                    width:resolved.width,height:resolved.height) {
                        $0.setBytes(&resolve,length:MemoryLayout<Resolve>.stride,index:0)
                }
                if observeTemporal {
                    temporal=TemporalState(sample:Int(raw.history.x),
                        subpixel:[resolve.subpixelHistory.x,resolve.subpixelHistory.y],
                        historyValid:resolve.subpixelHistory.z>0.5,motionFactor:resolve.subpixelHistory.w,
                        windStepMetres:[resolve.windAndEffects.x,resolve.windAndEffects.y],
                        windOffsetMetres:[raw.weather.z,raw.weather.w],localInCloud:resolve.atmosphere.x,cloudTop:raw.weather.y,
                        rawSize:[textures.raw.width,textures.raw.height],resolveSize:[resolved.width,resolved.height])
                } else {temporal=nil}
            }
            pendingResolved=textures.accum[work.writeSlot]
            try notify(.composite)
            var encodedStrictWisps=false
            if enabled,cockpitWispsForward==nil,let forward=strictCockpitWispsForward,
               let strictCockpitWispsState,rawUniform.nearSpecial.x>Float(0.16),rawUniform.nearSpecial.y<6,
               forward.x.isFinite,forward.y==0,forward.z.isFinite {
                var raw=rawUniform,axis=SIMD4(forward,0)
                // stage can fail only before creating the encoder; no partly
                // encoded wisp pass can precede this ordinary fallback.
                do {
                    try stage(command,strictCockpitWispsState,
                              [inputs.scene,inputs.distance,textures.accum[work.writeSlot],target,inputs.detail],
                              width:target.width,height:target.height) {
                        $0.setBytes(&raw,length:MemoryLayout<Raw>.stride,index:0)
                        $0.setBytes(&axis,length:MemoryLayout<SIMD4<Float>>.stride,index:1)
                    }
                    encodedStrictWisps=true
                } catch Issue.encoder {}
            }
            if enabled,let forward=cockpitWispsForward {
                guard let cockpitWispsState,rawUniform.nearSpecial.y<6,
                      forward.x.isFinite,forward.y.isFinite,forward.z.isFinite else {throw Issue.layout}
                var raw=rawUniform,axis=SIMD4(forward,0)
                try stage(command,cockpitWispsState,[inputs.scene,inputs.distance,textures.accum[work.writeSlot],target,inputs.detail],
                          width:target.width,height:target.height) {
                    $0.setBytes(&raw,length:MemoryLayout<Raw>.stride,index:0)
                    $0.setBytes(&axis,length:MemoryLayout<SIMD4<Float>>.stride,index:1)
                }
            } else if !encodedStrictWisps {
                var enable:Float=enabled ? 1 : 0
                try stage(command,compositeState,[inputs.scene,inputs.distance,textures.accum[work.writeSlot],target],
                    width:target.width,height:target.height) {
                        $0.setBytes(&enable,length:MemoryLayout<Float>.stride,index:0)
                }
            }
        } catch {
            _=schedule.finish(serial:work.serial,succeeded:false)
            // A failed allocation/replacement must not stand in for the formerly
            // active size, even if the next frame returns to that old size.
            targets=nil;pendingResolved=nil
            throw error
        }
        tracking=work.serial
        command.addCompletedHandler { [weak self] finished in
            let success=finished.status == .completed
            Task { @MainActor [weak self] in
                guard let self,self.tracking==work.serial else {return}
                self.tracking=nil;self.pendingResolved=nil
                if self.schedule.finish(serial:work.serial,succeeded:success) { self.completedOutput=target }
            }
        }
        return Encoded(serial:work.serial,temporal:temporal)
    }

    func abandon(serial:UInt64) {
        guard tracking==serial else {return}
        tracking=nil;pendingResolved=nil
        _=schedule.finish(serial:serial,succeeded:false)
        targets=nil
    }

    private func make(_ size:CloudFrameSchedule.Size)throws->Targets {
        func image(_ d:SIMD2<Int32>)throws->MTLTexture {
            let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,
                    width:Int(d.x),height:Int(d.y),mipmapped:false)
            descriptor.storageMode=storage;descriptor.usage=[.shaderRead,.shaderWrite]
            guard let texture=gpu.makeTexture(descriptor:descriptor) else {throw Issue.texture}
            return texture
        }
        return try Targets(raw:image(size.raw),metadata:image(size.raw),
                           accum:[image(size.resolved),image(size.resolved)])
    }

    private func stage(_ command:MTLCommandBuffer,_ p:MTLComputePipelineState,_ textures:[MTLTexture],
                       width:Int,height:Int,_ set:(MTLComputeCommandEncoder)->Void) throws {
        guard let e=command.makeComputeCommandEncoder() else {throw Issue.encoder}
        e.setComputePipelineState(p)
        for (i,t) in textures.enumerated() {e.setTexture(t,index:i)}
        set(e)
        let x=min(p.threadExecutionWidth,width)
        let y=max(1,min(p.maxTotalThreadsPerThreadgroup/x,8,height))
        e.dispatchThreads(MTLSize(width:width,height:height,depth:1),threadsPerThreadgroup:.init(width:x,height:y,depth:1))
        e.endEncoding()
    }
}
#endif

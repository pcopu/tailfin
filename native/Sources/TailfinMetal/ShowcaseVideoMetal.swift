#if os(macOS)
import AVFoundation
import CoreVideo
import Foundation
import Metal
import TailfinCore

/// Experimental, offline single-drawable exporter; no frame-sized file sequence.
@MainActor final class ShowcaseVideoMetal {
    private let writer:AVAssetWriter?,input:AVAssetWriterInput?,adaptor:AVAssetWriterInputPixelBufferAdaptor?
    private let source:ShowcaseX264Pipe?
    private let sourceFrame:ShowcaseSourceFrame
    private let expectedBloom:[SIMD2<Int>]?
    private let buffer:MTLBuffer,stage:URL,temporary:URL,destination:URL
    private var policy:ShowcaseExportPolicy
    private var ending=false,terminated=false,sourcePending=false
    private static let outputLimit=1_073_741_824
    private var progress=ProcessInfo.processInfo.systemUptime
    private let finish:@MainActor (Result<URL,Error>)->Void
    var ready:Bool { !ending && !sourcePending && (source?.ready ?? input?.isReadyForMoreMediaData ?? false) }
    var next:Int { policy.next }
    var sceneQuality:FlightQuality {policy.quality}
    var requiresFullHDR:Bool {policy.raster == .originalUltra}
    func admitsHDR(scene:MTLTexture?,depth:MTLTexture?,drawable:MTLTexture)->Bool {
        guard requiresFullHDR else {return true}
        guard let scene,let depth,scene.pixelFormat == .rgba16Float,depth.pixelFormat == .depth32Float else {return false}
        return policy.admitsHDR(scene:SIMD2(scene.width,scene.height),depth:SIMD2(depth.width,depth.height),
                               drawable:SIMD2(drawable.width,drawable.height))
    }

    /// Validate the actual encoded textures, not a requested flag or nominal quality.
    func admitsBloom(_ actual:[SIMD2<Int>]?)->Bool {actual==expectedBloom}

    init(gpu:MTLDevice,policy:ShowcaseExportPolicy,destination:URL,sourceExecutable:URL?=nil,sourceFrame:ShowcaseSourceFrame = .losslessPNG,
         bloom:FlightBloomPlan?=nil,finish:@escaping @MainActor (Result<URL,Error>)->Void)throws {
        guard (sourceFrame == .losslessPNG || sourceExecutable != nil),
              bloom.map({policy.raster == .originalUltra && $0.drawable==SIMD2(policy.width,policy.height)}) ?? true
        else {throw ShowcaseExportPolicy.Issue.invalid}
        expectedBloom=bloom?.levels.map(\.size)
        self.sourceFrame=sourceFrame
        let manager=FileManager.default,url=destination.standardizedFileURL
        let parent=url.deletingLastPathComponent()
        let properties=try parent.resourceValues(forKeys:[.isDirectoryKey,.volumeAvailableCapacityKey])
        let byteRate=sourceExecutable == nil ? 3_000_000:Double(ShowcaseX264.peakMegabits(policy))*125_000
        let estimated=Int(ceil(Double(policy.frames)/Double(policy.fps)*byteRate))
        let reserve=(sourceExecutable == nil ? estimated : min(Self.outputLimit,estimated))+160_000_000
        guard url.pathExtension.lowercased()=="mp4",properties.isDirectory==true,
              (properties.volumeAvailableCapacity ?? 0)>=reserve,
              parent.resolvingSymlinksInPath()==parent,
              !manager.fileExists(atPath:url.path),
              let buffer=gpu.makeBuffer(length:policy.byteCount,options:.storageModeShared)
        else {throw ShowcaseExportPolicy.Issue.invalid}
        let stage=parent.appendingPathComponent(".tailfin-take-"+UUID().uuidString,isDirectory:true)
        try manager.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        let partial=stage.appendingPathComponent("output.mp4")
        do {
            if let sourceExecutable {
                self.source=try ShowcaseX264Pipe(executable:sourceExecutable,policy:policy,stage:stage,frame:sourceFrame)
                self.writer=nil;self.input=nil;self.adaptor=nil;self.buffer=buffer
                self.policy=policy;self.stage=stage;temporary=partial;self.destination=url;self.finish=finish
                return
            }
            source=nil
            let writer=try AVAssetWriter(outputURL:partial,fileType:.mp4)
            writer.shouldOptimizeForNetworkUse=true
            writer.movieTimeScale=Int32(policy.fps)
            let input=AVAssetWriterInput(mediaType:.video,outputSettings:[
                AVVideoCodecKey:AVVideoCodecType.h264,
                AVVideoWidthKey:policy.width, AVVideoHeightKey:policy.height,
                AVVideoColorPropertiesKey:[
                    AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
                    AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2],
                AVVideoCompressionPropertiesKey:[
                    AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel,
                    AVVideoAverageBitRateKey:12_000_000, AVVideoAllowFrameReorderingKey:false]
            ])
            input.expectsMediaDataInRealTime=false
            input.mediaTimeScale=Int32(policy.fps)
            let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
                kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String:policy.width,kCVPixelBufferHeightKey as String:policy.height
            ])
            guard writer.canAdd(input) else {throw ShowcaseExportPolicy.Issue.invalid}
            writer.add(input)
            guard writer.startWriting() else {throw writer.error ?? ShowcaseExportPolicy.Issue.invalid}
            writer.startSession(atSourceTime:.zero)
            self.writer=writer;self.input=input;self.adaptor=adaptor;self.buffer=buffer
            self.policy=policy;self.stage=stage;temporary=partial;self.destination=url;self.finish=finish
        } catch {try? manager.removeItem(at:stage);throw error}
    }

    func deadline() {
        if !ending,source?.running==false {fail(ShowcaseX264.Issue.failed);return}
        let age=ProcessInfo.processInfo.systemUptime-progress
        if (!ending && age>20) || (ending && age>120) { fail(writer?.error ?? ShowcaseExportPolicy.Issue.incomplete) }
    }

    func readback(_ drawable:MTLTexture,command:MTLCommandBuffer,frame:Int)throws {
        try policy.reserve(frame:frame,width:drawable.width,height:drawable.height)
        guard drawable.pixelFormat == .bgra8Unorm,let blit=command.makeBlitCommandEncoder()
        else {throw ShowcaseExportPolicy.Issue.invalid}
        blit.copy(from:drawable,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(),
                  sourceSize:MTLSize(width:policy.width,height:policy.height,depth:1),
                  to:buffer,destinationOffset:0,destinationBytesPerRow:policy.stride,destinationBytesPerImage:policy.byteCount)
        blit.endEncoding()
    }

    func consume(frame:Int,command:MTLCommandBuffer) {
        command.waitUntilCompleted() // No second draw or retained frame can overwrite this staging buffer.
        do {
            guard command.status == .completed else {throw command.error ?? ShowcaseExportPolicy.Issue.incomplete}
            if let source {
                guard source.ready,!sourcePending else {throw ShowcaseExportPolicy.Issue.sequence}
                // Hold the completed drawable until its selected source
                // frame reaches the subprocess. The next draw cannot overwrite it.
                sourcePending=true
                let width=policy.width,height=policy.height,stride=policy.stride,format=sourceFrame
                let pixels=Data(bytes:buffer.contents(),count:policy.byteCount)
                let finished:@Sendable (Result<Void,Error>)->Void = { [weak self] result in
                    Task { @MainActor in self?.sourceFrame(frame,result:result) }
                }
                DispatchQueue.global(qos:.utility).async {
                    do {
                        let bytes = format == .draftJPEG
                            ? try FlightPhotoMetal.showcaseJPEG(pixels,width:width,height:height,stride:stride)
                            : try FlightPhotoMetal.losslessPNG(pixels,width:width,height:height,stride:stride)
                        try source.append(bytes,finished:finished)
                    } catch {finished(.failure(error))}
                }
                return
            }
            guard let input,let adaptor,input.isReadyForMoreMediaData,let pool=adaptor.pixelBufferPool
            else {throw writer?.error ?? ShowcaseExportPolicy.Issue.incomplete}
            var out:CVPixelBuffer?
            // The encoder can retain buffers internally, but may not grow the pool without bound.
            let limit=[kCVPixelBufferPoolAllocationThresholdKey as String:12] as CFDictionary
            guard CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil,pool,limit,&out)==kCVReturnSuccess,
                  let out,CVPixelBufferLockBaseAddress(out,[])==kCVReturnSuccess else {throw ShowcaseExportPolicy.Issue.incomplete}
            if let dest=CVPixelBufferGetBaseAddress(out) {
                let row=CVPixelBufferGetBytesPerRow(out)
                for y in 0..<policy.height {
                    dest.advanced(by:y*row).copyMemory(from:buffer.contents().advanced(by:y*policy.stride),byteCount:policy.width*4)
                }
                CVPixelBufferUnlockBaseAddress(out,[])
            } else {CVPixelBufferUnlockBaseAddress(out,[]);throw ShowcaseExportPolicy.Issue.incomplete}
            guard adaptor.append(out,withPresentationTime:CMTime(value:Int64(frame),timescale:Int32(policy.fps)))
            else {throw writer?.error ?? ShowcaseExportPolicy.Issue.sequence}
            try committedFrame(frame)
        } catch {fail(error)}
    }

    private func sourceFrame(_ frame:Int,result:Result<Void,Error>) {
        guard !terminated,sourcePending else {return}
        sourcePending=false
        do {try result.get();try committedFrame(frame)}catch {fail(error)}
    }

    private func committedFrame(_ frame:Int)throws {
        try policy.append(frame:frame,bytes:policy.byteCount);progress=ProcessInfo.processInfo.systemUptime
        if frame%policy.fps==0 {
            let bytes=(try? temporary.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0
            guard bytes<=Self.outputLimit else {throw ShowcaseExportPolicy.Issue.invalid}
        }
        if policy.next==policy.frames {try complete()}
    }

    private func complete()throws {
        ending=true
        if let source {
            try source.finish { result in
                Task { @MainActor [weak self] in
                    guard let self,!self.terminated else {return}
                    do {try result.get();await self.verifyAndPublish()}catch {self.fail(error)}
                }
            }
            return
        }
        guard let writer,let input else {throw ShowcaseExportPolicy.Issue.incomplete}
        input.markAsFinished()
        writer.endSession(atSourceTime:CMTime(value:Int64(policy.frames),timescale:Int32(policy.fps)))
        writer.finishWriting { [weak self] in
            Task { @MainActor in await self?.verifyAndPublish() }
        }
    }

    private func verifyAndPublish() async {
        guard !terminated else {return}
        do {
            guard source != nil || writer?.status == .completed else {throw writer?.error ?? ShowcaseExportPolicy.Issue.incomplete}
            if source != nil {
                let item=try temporary.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
                guard item.isRegularFile==true,item.isSymbolicLink != true,let bytes=item.fileSize,
                      (1...Self.outputLimit).contains(bytes) else {throw ShowcaseExportPolicy.Issue.invalid}
            }
            let asset=AVURLAsset(url:temporary)
            if source != nil, !(try await asset.loadTracks(withMediaType:.audio)).isEmpty {
                throw ShowcaseExportPolicy.Issue.sequence
            }
            let tracks=try await asset.loadTracks(withMediaType:.video)
            guard tracks.count==1,let track=tracks.first else {throw ShowcaseExportPolicy.Issue.incomplete}
            let size=try await track.load(.naturalSize)
            guard size.width==CGFloat(policy.width),size.height==CGFloat(policy.height) else {throw ShowcaseExportPolicy.Issue.sequence}
            let duration=try await asset.load(.duration)
            guard CMTimeCompare(duration,CMTime(value:Int64(policy.frames),timescale:Int32(policy.fps)))==0
            else {throw ShowcaseExportPolicy.Issue.incomplete}
            let reader=try AVAssetReader(asset:asset)
            let data=AVAssetReaderTrackOutput(track:track,outputSettings:nil)
            guard reader.canAdd(data) else {throw ShowcaseExportPolicy.Issue.incomplete}
            reader.add(data)
            guard reader.startReading() else {throw reader.error ?? ShowcaseExportPolicy.Issue.incomplete}
            var count=0,stamps=[CMTime]()
            while let frame=data.copyNextSampleBuffer() {
                let pts=CMSampleBufferGetPresentationTimeStamp(frame)
                guard count<policy.frames,CMSampleBufferGetNumSamples(frame)==1,pts.isNumeric else {throw ShowcaseExportPolicy.Issue.sequence}
                if source != nil {stamps.append(pts)}
                else if !matchesTimestamp(pts,frame:count) {throw ShowcaseExportPolicy.Issue.sequence}
                count+=1
            }
            if source != nil {
                stamps.sort {CMTimeCompare($0,$1)<0}
                guard stamps.enumerated().allSatisfy({matchesTimestamp($0.element,frame:$0.offset)})
                else {throw ShowcaseExportPolicy.Issue.sequence}
            }
            guard reader.status == .completed else {throw reader.error ?? ShowcaseExportPolicy.Issue.incomplete}
            try policy.finish(verifiedFrames:count)
            guard !terminated else {return}
            // linkItem is same-filesystem and refuses an existing destination: no overwrite or partial movie.
            try FileManager.default.linkItem(at:temporary,to:destination)
            try? FileManager.default.removeItem(at:stage)
            terminated=true;finish(.success(destination))
        } catch {fail(error)}
    }

    private func matchesTimestamp(_ timestamp:CMTime,frame:Int)->Bool {
        CMTimeCompare(timestamp,CMTime(value:Int64(frame),timescale:Int32(policy.fps)))==0
    }

    func fail(_ error:Error) {
        guard !terminated else {return}
        terminated=true;ending=true
        if writer?.status == .writing {writer?.cancelWriting()}
        source?.cancel()
        try? FileManager.default.removeItem(at:stage)
        finish(.failure(error))
    }
}
#endif

#if os(macOS)
import AVFoundation
import CoreVideo
import Foundation
import Metal
import TailfinCore

/// Experimental, offline single-drawable exporter; no frame-sized file sequence.
@MainActor final class ShowcaseVideoMetal {
    private let writer:AVAssetWriter,input:AVAssetWriterInput,adaptor:AVAssetWriterInputPixelBufferAdaptor
    private let buffer:MTLBuffer,stage:URL,temporary:URL,destination:URL
    private var policy:ShowcaseExportPolicy
    private var ending=false,terminated=false
    private var progress=ProcessInfo.processInfo.systemUptime
    private let finish:@MainActor (Result<URL,Error>)->Void
    var ready:Bool { !ending && input.isReadyForMoreMediaData }
    var next:Int { policy.next }
    var sceneQuality:FlightQuality {policy.quality}
    var requiresFullHDR:Bool {policy.raster == .originalUltra}
    func admitsHDR(scene:MTLTexture?,depth:MTLTexture?,drawable:MTLTexture)->Bool {
        guard requiresFullHDR else {return true}
        guard let scene,let depth,scene.pixelFormat == .rgba16Float,depth.pixelFormat == .depth32Float else {return false}
        return policy.admitsHDR(scene:SIMD2(scene.width,scene.height),depth:SIMD2(depth.width,depth.height),
                               drawable:SIMD2(drawable.width,drawable.height))
    }

    init(gpu:MTLDevice,policy:ShowcaseExportPolicy,destination:URL,
         finish:@escaping @MainActor (Result<URL,Error>)->Void)throws {
        let manager=FileManager.default,url=destination.standardizedFileURL
        let parent=url.deletingLastPathComponent()
        let properties=try parent.resourceValues(forKeys:[.isDirectoryKey,.volumeAvailableCapacityKey])
        let reserve=Int(ceil(Double(policy.frames)/Double(policy.fps)*3_000_000))+160_000_000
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
        let age=ProcessInfo.processInfo.systemUptime-progress
        if (!ending && age>20) || (ending && age>120) { fail(writer.error ?? ShowcaseExportPolicy.Issue.incomplete) }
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
            guard command.status == .completed,input.isReadyForMoreMediaData,let pool=adaptor.pixelBufferPool
            else {throw command.error ?? writer.error ?? ShowcaseExportPolicy.Issue.incomplete}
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
            else {throw writer.error ?? ShowcaseExportPolicy.Issue.sequence}
            try policy.append(frame:frame,bytes:policy.byteCount);progress=ProcessInfo.processInfo.systemUptime
            if frame%policy.fps==0 {
                let bytes=(try? temporary.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0
                guard bytes<=1_073_741_824 else {throw ShowcaseExportPolicy.Issue.invalid}
            }
            if policy.next==policy.frames { complete() }
        } catch {fail(error)}
    }

    private func complete() {
        ending=true
        input.markAsFinished()
        writer.endSession(atSourceTime:CMTime(value:Int64(policy.frames),timescale:Int32(policy.fps)))
        writer.finishWriting { [weak self] in
            Task { @MainActor in await self?.verifyAndPublish() }
        }
    }

    private func verifyAndPublish() async {
        guard !terminated else {return}
        do {
            guard writer.status == .completed else {throw writer.error ?? ShowcaseExportPolicy.Issue.incomplete}
            let asset=AVURLAsset(url:temporary)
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
            var count=0
            while let frame=data.copyNextSampleBuffer() {
                guard count<policy.frames,CMSampleBufferGetNumSamples(frame)==1,
                      CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(frame),
                                    CMTime(value:Int64(count),timescale:Int32(policy.fps)))==0
                else {throw ShowcaseExportPolicy.Issue.sequence}
                count+=1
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

    func fail(_ error:Error) {
        guard !terminated else {return}
        terminated=true;ending=true
        if writer.status == .writing {writer.cancelWriting()}
        try? FileManager.default.removeItem(at:stage)
        finish(.failure(error))
    }
}
#endif

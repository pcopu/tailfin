#if os(macOS)
import Foundation
import AppKit
import CoreGraphics
import ImageIO
import Metal
import TailfinCore
import UniformTypeIdentifiers

enum FlightPhotoMetal {
    private enum Issue:Error {case allocation,encoding}
    /// A completed GPU frame can survive a failed thumbnail, receipt or album write.
    /// It is not an album record and must never be counted as a verified capture.
    struct OriginalOnly:LocalizedError {
        let png:Data,captured:Date,reason:String
        var errorDescription:String? {reason}

        @MainActor func offerSave()->String {
            let failure="\nPhoto not added to album: "+reason
            guard let name=try? PhotoCollage.suggestedName(milliseconds:captured.timeIntervalSince1970*1000,collage:false)
            else {return failure}
            let panel=NSSavePanel()
            panel.allowedContentTypes=[.png]
            panel.nameFieldStringValue=name
            panel.prompt="Save PNG"
            panel.message="Could not save this photo to the album. Save just the image instead? There will be no capture receipt or saved flight view."
            while panel.runModal() == .OK,let url=panel.url {
                do {
                    try PhotoCollage.atomicExport(png,to:url,extensions:["png"])
                    return "\nPNG saved separately · no album entry or capture receipt"
                } catch {
                    let alert=NSAlert()
                    alert.messageText="Could not save this PNG"
                    alert.informativeText="Choose a new filename in a writable local folder. Existing files are never replaced."
                    alert.addButton(withTitle:"Choose another location")
                    alert.addButton(withTitle:"Cancel")
                    if alert.runModal() != .alertFirstButtonReturn {break}
                }
            }
            return failure
        }
    }

    static func enqueue(command:MTLCommandBuffer,texture:MTLTexture,album:FlightAlbum,
                        frame:FlightAlbum.Frame,capture:FlightCapture,motionBudget:FramedMotion.WriteBudget?=nil,
                        finished:@escaping @Sendable (Result<FlightAlbum.Photo,Error>)->Void)throws {
        try enqueueFrame(command:command,texture:texture) { result in
            do {
                let (image,original,captured)=try result.get()
                do {
                    let thumb=try thumbnail(image)
                    try motionBudget?.check(original:original.count,thumbnail:thumb.count,at:album.directory)
                    let photo=try album.save(original:original,thumbnail:thumb,frame:frame,captured:captured) {
                        try capture.receipt(for:$0,png:original)
                    }
                    finished(.success(photo))
                } catch {
                    finished(.failure(OriginalOnly(png:original,captured:captured,reason:error.localizedDescription)))
                }
            } catch {finished(.failure(error))}
        }
    }

    static func enqueueScenery(command:MTLCommandBuffer,texture:MTLTexture,
                              finished:@escaping @Sendable (Result<Data,Error>)->Void)throws {
        try enqueueFrame(command:command,texture:texture) {result in
            finished(result.map {$0.1})
        }
    }

    private static func enqueueFrame(command:MTLCommandBuffer,texture:MTLTexture,
        finished:@escaping @Sendable (Result<(CGImage,Data,Date),Error>)->Void)throws {
        let width=texture.width,height=texture.height
        guard (1...4096).contains(width),(1...4096).contains(height),
              texture.pixelFormat == .bgra8Unorm else {throw Issue.allocation}
        let stride=(width*4+255)&(~255)
        guard let buffer=texture.device.makeBuffer(length:stride*height,options:.storageModeShared),
              let blit=command.makeBlitCommandEncoder() else {throw Issue.allocation}
        blit.copy(from:texture,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(),
                  sourceSize:MTLSize(width:width,height:height,depth:1),to:buffer,destinationOffset:0,
                  destinationBytesPerRow:stride,destinationBytesPerImage:stride*height)
        blit.endEncoding()
        let captured=Date()
        command.addCompletedHandler { result in
            guard result.status == .completed else {finished(.failure(result.error ?? Issue.encoding));return}
            // Own the pixel storage before scheduling PNG encoding away from Metal's callback.
            let pixels=Data(bytes:buffer.contents(),count:stride*height)
            DispatchQueue.global(qos:.utility).async {
                do {
                    let image=try makeImage(pixels,width,height,stride)
                    finished(.success((image,try png(image),captured)))
                } catch {finished(.failure(error))}
            }
        }
    }
    static func losslessPNG(_ bytes:Data,width:Int,height:Int,stride:Int)throws -> Data {
        guard (1...8192).contains(width),(1...8192).contains(height),width*4<=stride,
              stride<=32768,bytes.count==stride*height else {throw Issue.encoding}
        return try png(makeImage(bytes,width,height,stride))
    }
    static func showcaseJPEG(_ bytes:Data,width:Int,height:Int,stride:Int)throws -> Data {
        guard (1...8192).contains(width),(1...8192).contains(height),width*4<=stride,
              stride<=32768,bytes.count==stride*height else {throw Issue.encoding}
        let data=NSMutableData()
        guard let encoder=CGImageDestinationCreateWithData(data,UTType.jpeg.identifier as CFString,1,nil)
        else {throw Issue.encoding}
        let image=try makeImage(bytes,width,height,stride)
        CGImageDestinationAddImage(encoder,image,[kCGImageDestinationLossyCompressionQuality as String:0.98] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else {throw Issue.encoding}
        return data as Data
    }
    private static func makeImage(_ bytes:Data,_ w:Int,_ h:Int,_ stride:Int)throws -> CGImage {
        let color=CGColorSpace(name:CGColorSpace.sRGB)!
        let info=CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue))
        guard let provider=CGDataProvider(data:bytes as CFData),
              let image=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:stride,
                                space:color,bitmapInfo:info,provider:provider,decode:nil,
                                shouldInterpolate:false,intent:.defaultIntent) else {throw Issue.encoding}
        return image
    }
    private static func thumbnailSize(_ w:Int,_ h:Int)->(Int,Int) {
        let factor=min(1,560/Double(max(w,h)))
        return (max(1,Int((Double(w)*factor).rounded())),max(1,Int((Double(h)*factor).rounded())))
    }
    private static func thumbnail(_ image:CGImage)throws -> Data {
        guard let color=image.colorSpace else {throw Issue.encoding}
        let info=image.bitmapInfo
        let (tw,th)=thumbnailSize(image.width,image.height)
        guard let context=CGContext(data:nil,width:tw,height:th,bitsPerComponent:8,bytesPerRow:0,
                                    space:color,bitmapInfo:info.rawValue) else {throw Issue.encoding}
        context.interpolationQuality = .high
        context.draw(image,in:CGRect(x:0,y:0,width:CGFloat(tw),height:CGFloat(th)))
        guard let thumbnail=context.makeImage() else {throw Issue.encoding}
        return try png(thumbnail)
    }
    private static func png(_ image:CGImage)throws -> Data {
        let d=NSMutableData()
        guard let writer=CGImageDestinationCreateWithData(d,UTType.png.identifier as CFString,1,nil) else {throw Issue.encoding}
        CGImageDestinationAddImage(writer,image,nil)
        guard CGImageDestinationFinalize(writer) else {throw Issue.encoding}
        return d as Data
    }
}
#endif

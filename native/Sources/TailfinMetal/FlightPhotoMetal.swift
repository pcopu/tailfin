#if os(macOS)
import Foundation
import CoreGraphics
import ImageIO
import Metal
import TailfinCore
import UniformTypeIdentifiers

enum FlightPhotoMetal {
    private enum Issue:Error {case allocation,encoding}
    static func enqueue(command:MTLCommandBuffer,texture:MTLTexture,album:FlightAlbum,
                        frame:FlightAlbum.Frame,capture:FlightCapture,
                        finished:@escaping @Sendable (Result<FlightAlbum.Photo,Error>)->Void)throws {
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
                    let (original,thumb)=try images(pixels,width,height,stride)
                    let photo=try album.save(original:original,thumbnail:thumb,frame:frame,captured:captured) {
                        try capture.receipt(for:$0,png:original)
                    }
                    finished(.success(photo))
                } catch {finished(.failure(error))}
            }
        }
    }
    private static func images(_ bytes:Data,_ w:Int,_ h:Int,_ stride:Int)throws -> (Data,Data) {
        let color=CGColorSpace(name:CGColorSpace.sRGB)!
        let info=CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue))
        guard let provider=CGDataProvider(data:bytes as CFData),
              let image=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:stride,
                                space:color,bitmapInfo:info,provider:provider,decode:nil,
                                shouldInterpolate:false,intent:.defaultIntent) else {throw Issue.encoding}
        let factor=min(1,560/Double(max(w,h)))
        let tw=max(1,Int(Double(w)*factor)),th=max(1,Int(Double(h)*factor))
        guard let context=CGContext(data:nil,width:tw,height:th,bitsPerComponent:8,bytesPerRow:0,
                                    space:color,bitmapInfo:info.rawValue) else {throw Issue.encoding}
        context.interpolationQuality = .high
        context.draw(image,in:CGRect(x:0,y:0,width:CGFloat(tw),height:CGFloat(th)))
        guard let thumbnail=context.makeImage() else {throw Issue.encoding}
        func png(_ image:CGImage)throws -> Data {
            let d=NSMutableData()
            guard let writer=CGImageDestinationCreateWithData(d,UTType.png.identifier as CFString,1,nil) else {throw Issue.encoding}
            CGImageDestinationAddImage(writer,image,nil)
            guard CGImageDestinationFinalize(writer) else {throw Issue.encoding}
            return d as Data
        }
        return try (png(image),png(thumbnail))
    }
}
#endif

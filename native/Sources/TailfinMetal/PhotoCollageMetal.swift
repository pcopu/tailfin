#if os(macOS)
import CoreGraphics
import Foundation
import ImageIO
import TailfinCore
import UniformTypeIdentifiers

enum PhotoCollageMetal {
    static func export(_ plan:PhotoCollage,album:FlightAlbum,to destination:URL)throws {
        guard let sRGB=CGColorSpace(name:CGColorSpace.sRGB),
              let ctx=CGContext(data:nil,width:plan.width,height:plan.height,bitsPerComponent:8,bytesPerRow:0,
                  space:sRGB,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {throw PhotoCollage.Issue.image}
        ctx.setFillColor(red:0,green:0,blue:0,alpha:1)
        ctx.fill(CGRect(x:0,y:0,width:CGFloat(plan.width),height:CGFloat(plan.height)))
        ctx.interpolationQuality = .high
        for tile in plan.tiles {
            try autoreleasepool {
                let bytes=try album.image(tile.id)
                guard let provider=CGImageSourceCreateWithData(bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
                      CGImageSourceGetCount(provider)==1,
                      let kind=CGImageSourceGetType(provider),(kind as String)==UTType.png.identifier,
                      let picture=CGImageSourceCreateImageAtIndex(provider,0,nil) else {throw PhotoCollage.Issue.image}
                // Clip the target, then map the full source so the fractional crop
                // remains exact, without CGImage.cropping's integral rounding.
                let crop=try PhotoCollage.crop(width:picture.width,height:picture.height)
                let dst=tile.output,tall=Double(plan.height)
                guard crop==tile.crop else {throw PhotoCollage.Issue.image}
                let sx=dst.width/crop.width,sy=dst.height/crop.height
                let visible=CGRect(x:dst.x,y:tall-dst.y-dst.height,width:dst.width,height:dst.height)
                let bottom=Double(picture.height)-crop.y-crop.height
                let src=CGRect(x:dst.x-crop.x*sx,y:tall-dst.y-dst.height-bottom*sy,
                               width:Double(picture.width)*sx,height:Double(picture.height)*sy)
                ctx.saveGState()
                ctx.clip(to:visible);ctx.draw(picture,in:src)
                ctx.restoreGState()
            }
        }
        let data=NSMutableData()
        guard let output=ctx.makeImage(),let encoder=CGImageDestinationCreateWithData(data,UTType.jpeg.identifier as CFString,1,nil)
        else {throw PhotoCollage.Issue.image}
        CGImageDestinationAddImage(encoder,output,[kCGImageDestinationLossyCompressionQuality:0.95] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else {throw PhotoCollage.Issue.image}
        try PhotoCollage.atomicExport(data as Data,to:destination,extensions:["jpg","jpeg"])
    }
}
#endif

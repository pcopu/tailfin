#if os(macOS)
import CoreGraphics
import CoreText
import Foundation
import TailfinCore

/// Draws the authored carrier with CoreGraphics. Browser and CoreText shadow
/// and glyph rasterization differ; the shared geometry plan is renderer-free.
enum AirbusCarrierMetal {
    static func image()->CGImage? {
        let width=AirbusCarrier.width,height=AirbusCarrier.height
        guard let space=CGColorSpace(name:CGColorSpace.sRGB),
              let cg=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                               space:space,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
        else {return nil}
        let sx=CGFloat(width)/2592,sy=CGFloat(height)/681
        func ink(_ value:UInt32)->CGColor {
            CGColor(srgbRed:CGFloat(value>>16)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:1)
        }
        cg.translateBy(x:0,y:CGFloat(height));cg.scaleBy(x:sx,y:-sy)
        cg.translateBy(x:1296,y:957)
        guard let strip=CGGradient(colorsSpace:space,colors:AirbusCarrier.gradientInks.map(ink) as CFArray,
                                   locations:AirbusCarrier.gradient.map {CGFloat($0)})
        else {return nil}
        cg.drawLinearGradient(strip,start:CGPoint(x:0,y:-957),end:CGPoint(x:0,y:-276),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        for mark in AirbusCarrier.plan() {
            cg.saveGState()
            if let label=mark.text {
                let font=CTFontCreateWithName("Arial-BoldMT" as CFString,CGFloat(mark.w),nil)
                guard CTFontCopyPostScriptName(font) as String=="Arial-BoldMT" else {cg.restoreGState();return nil}
                let attributes:[NSAttributedString.Key:Any]=[
                    NSAttributedString.Key(kCTFontAttributeName as String):font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String):ink(mark.ink)]
                let line=CTLineCreateWithAttributedString(NSAttributedString(string:label,attributes:attributes) as CFAttributedString)
                var a:CGFloat=0,d:CGFloat=0
                let width=CTLineGetTypographicBounds(line,&a,&d,nil)
                cg.translateBy(x:CGFloat(mark.x)-CGFloat(width)/2,y:CGFloat(mark.y)+(a-d)/2)
                cg.scaleBy(x:1,y:-1)
                cg.textPosition = .zero
                CTLineDraw(line,cg)
            } else {
                if mark.blur>0 {
                    cg.setShadow(offset:CGSize(width:0,height:-CGFloat(mark.blur)*0.4),
                                 blur:CGFloat(mark.blur),color:CGColor(gray:0,alpha:0.75))
                }
                let rect=CGRect(x:CGFloat(mark.x),y:CGFloat(mark.y),width:CGFloat(mark.w),height:CGFloat(mark.h))
                let radius=min(CGFloat(mark.r),rect.width/2,rect.height/2)
                cg.addPath(CGPath(roundedRect:rect,cornerWidth:radius,cornerHeight:radius,transform:nil))
                cg.setFillColor(ink(mark.ink));cg.fillPath()
            }
            cg.restoreGState()
        }
        return cg.makeImage()
    }
}
#endif

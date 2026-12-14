#if os(macOS)
import AppKit
import CoreGraphics
import CoreText
import TailfinCore

@MainActor enum AirlinerWingPreview {
    static func raster(_ scheme:AircraftFinish.Scheme)->NSImage? {
        raster(AirlinerWingPaint.draw(scheme))
    }
    static func fin(_ finish:AircraftFinish)->NSImage? {AirlinerFinPaint.draw(finish).flatMap {raster($0)}}
    static func body(_ finish:AircraftFinish)->NSImage? {AirlinerBodyPaint.draw(finish).flatMap {raster($0,width:4096)}}
    private static func lettering(_ text:String,_ v:[CGFloat],_ ink:CGColor,_ context:CGContext)->Bool {
        if text.isEmpty {return true}
        let font=CTFontCreateWithName("Arial-BoldMT" as CFString,100,nil)
        guard CTFontCopyPostScriptName(font) as String == "Arial-BoldMT" else {return false}
        let attrs:[NSAttributedString.Key:Any]=[NSAttributedString.Key(kCTFontAttributeName as String):font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String):ink]
        let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs) as CFAttributedString)
        let advance=CTLineGetTypographicBounds(line,nil,nil,nil)
        let bounds=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds])
        let metrics=PaintLettering.Metrics(left:advance/2-Double(bounds.minX),right:Double(bounds.maxX)-advance/2,
                                          above:Double(bounds.maxY),below:-Double(bounds.minY),advance:advance)
        guard let fit=PaintLettering.fit(metrics,width:Double(v[2]),height:Double(v[3]),italic:v[4] != 0) else {return false}
        context.saveGState();defer {context.restoreGState()}
        context.translateBy(x:v[0],y:v[1])
        context.scaleBy(x:CGFloat(fit.sx),y:CGFloat(fit.sy))
        context.concatenate(CGAffineTransform(a:1,b:0,c:CGFloat(fit.slant),d:1,tx:0,ty:0))
        // After cancelling the canvas y-down convention, draw CoreText on its baseline.
        context.translateBy(x:CGFloat(fit.dx-advance/2),y:CGFloat(fit.dy))
        context.scaleBy(x:1,y:-1)
        context.textMatrix = .identity;context.textPosition = .zero
        CTLineDraw(line,context);return true
    }
    private static func raster(_ ops:[AirlinerWingPaint.Command],width:Int=2048)->NSImage? {
        let w=width,h=AirlinerWingPaint.height
        guard let rgb=CGColorSpace(name:CGColorSpace.sRGB),
              let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                    space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
        else {return nil}
        context.translateBy(x:0,y:CGFloat(h));context.scaleBy(x:1,y:-1)
        context.setLineCap(.butt)
        func ink(_ value:UInt32)->CGColor {
            CGColor(srgbRed:CGFloat((value>>16)&255)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:1)
        }
        for op in ops {
            let v=op.args.map { CGFloat($0) },color=ink(op.ink)
            context.setFillColor(color);context.setStrokeColor(color)
            func rect()->CGRect {CGRect(x:v[0],y:v[1],width:v[2],height:v[3])}
            switch op.kind {
            case "glyph":
                guard let text=op.text,let contours=PaintGlyph.polygons(text) else {return nil}
                context.beginPath()
                for contour in contours {
                    guard let p=contour.first else {continue}
                    context.move(to:CGPoint(x:CGFloat(p.x),y:CGFloat(p.y)))
                    for q in contour.dropFirst() {context.addLine(to:CGPoint(x:CGFloat(q.x),y:CGFloat(q.y)))}
                    context.closePath()
                }
                context.fillPath(using:.evenOdd)
            case "lettering":guard let t=op.text,lettering(t,v,color,context) else {return nil}
            case "stroke":context.setLineWidth(v[0]);context.setAlpha(v.count>1 ? v[1]:1)
                context.strokePath();context.setAlpha(1)
            case "save":context.saveGState()
            case "restore":context.restoreGState()
            case "translate":context.translateBy(x:v[0],y:v[1])
            case "scale":context.scaleBy(x:v[0],y:v[1])
            case "transform":context.concatenate(CGAffineTransform(a:v[0],b:v[1],c:v[2],d:v[3],tx:v[4],ty:v[5]))
            case "clipRect":context.clip(to:rect())
            case "begin":context.beginPath();context.move(to:CGPoint(x:v[0],y:v[1]))
            case "to":context.addLine(to:CGPoint(x:v[0],y:v[1]))
            case "curve":context.addCurve(to:CGPoint(x:v[4],y:v[5]),control1:CGPoint(x:v[0],y:v[1]),control2:CGPoint(x:v[2],y:v[3]))
            case "fill":context.fillPath()
            case "gradient":
                guard let g=CGGradient(colorsSpace:rgb,colors:[color,ink(UInt32(v[8]))] as CFArray,locations:[0,1]) else {return nil}
                context.saveGState();context.clip(to:rect())
                context.drawLinearGradient(g,start:CGPoint(x:v[4],y:v[5]),end:CGPoint(x:v[6],y:v[7]),options:[])
                context.restoreGState()
            case "fillRect":context.fill(rect())
            case "roundRect":
                context.setLineWidth(v[5]);context.addPath(CGPath(roundedRect:rect(),cornerWidth:v[4],cornerHeight:v[4],transform:nil));context.strokePath()
            case "strokeRect":context.setLineWidth(v[4]);context.stroke(rect())
            case "circle":
                context.setLineWidth(v[3]);context.strokeEllipse(in:CGRect(x:v[0]-v[2],y:v[1]-v[2],width:2*v[2],height:2*v[2]))
            case "polygon","line":
                context.beginPath();context.move(to:CGPoint(x:v[0],y:v[1]))
                let end=op.kind=="line" ? 4:v.count
                for i in stride(from:2,to:end,by:2) {context.addLine(to:CGPoint(x:v[i],y:v[i+1]))}
                if op.kind=="line" {context.setLineWidth(v[4]);context.strokePath()}
                else {context.closePath();context.fillPath()}
            default:return nil
            }
        }
        return context.makeImage().map {NSImage(cgImage:$0,size:NSSize(width:CGFloat(w),height:CGFloat(h)))}
    }
}
#endif

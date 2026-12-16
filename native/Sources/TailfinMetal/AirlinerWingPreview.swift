#if os(macOS)
import AppKit
import CoreGraphics
import CoreText
import ImageIO
import TailfinCore

@MainActor enum AirlinerWingPreview {
    static func raster(_ scheme:AircraftFinish.Scheme)->NSImage? {
        raster(AirlinerWingPaint.draw(scheme))
    }
    static func fin(_ finish:AircraftFinish)->NSImage? {AirlinerFinPaint.draw(finish).flatMap {raster($0)}}
    static func body(_ finish:AircraftFinish,art:LocalSponsorArt=LocalSponsorArt())->NSImage? {
        guard art.has(finish) else {return nil}
        return AirlinerBodyPaint.draw(finish).flatMap {raster($0,width:4096,art:art)}
    }
    static func cirrus(_ finish:AircraftFinish,base:URL,art:LocalSponsorArt)->NSImage? {
        if let original=try? LocalCirrusBase.inspectionAtlas(in:base.deletingLastPathComponent()) {
            return cirrus(finish,original:original,art:art)
        }
        guard let verified=try? LocalCirrusBase.read(base) else {return nil}
        return cirrus(finish,verified:verified,art:art)
    }
    static func cirrus(_ finish:AircraftFinish,verified:(Data,LocalCirrusBase.Size),art:LocalSponsorArt)->NSImage? {
        let (bytes,bound)=verified
        guard art.has(finish),let source=CGImageSourceCreateWithData(bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let imageType=CGImageSourceGetType(source),imageType as String == "public.png",CGImageSourceGetCount(source)==1,
              let image=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCache:false] as CFDictionary),
              image.width==bound.width,image.height==bound.height else {return nil}
        return CirrusPaint.draw(finish).flatMap {raster($0,width:4096,height:4096,art:art,image:image,surface:.cirrus)}
    }
    static func cirrus(_ finish:AircraftFinish,original:LocalCirrusBase.InspectionAtlas,art:LocalSponsorArt)->NSImage? {
        guard art.has(finish),
              let source=CGImageSourceCreateWithData(original.bytes as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetCount(source)==1,
              let image=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCache:false] as CFDictionary),
              image.width==4096,image.height==4096
        else {return nil}
        return CirrusPaint.draw(finish).flatMap {raster($0,width:4096,height:4096,art:art,image:image,surface:.cirrus)}
    }
    static func cirrusWing(_ service:SponsorPaint.Service,finish:AircraftFinish,art:LocalSponsorArt,forUpload:Bool=false)->NSImage? {
        guard let wing=CirrusPaint.wing(service,finish:finish) else {return nil}
        return raster(wing.commands,width:wing.width,height:wing.height,art:art,surface:.wing,transparent:true,flipY:forUpload && wing.flipY)
    }
    private static func textLine(_ text:String,_ ink:CGColor)->CTLine? {
        let font=CTFontCreateWithName("Arial-BoldMT" as CFString,100,nil)
        guard CTFontCopyPostScriptName(font) as String == "Arial-BoldMT" else {return nil}
        let attrs:[NSAttributedString.Key:Any]=[NSAttributedString.Key(kCTFontAttributeName as String):font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String):ink]
        return CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attrs) as CFAttributedString)
    }
    private static func lettering(_ text:String,_ v:[CGFloat],_ ink:CGColor,_ context:CGContext)->Bool {
        if text.isEmpty {return true}
        guard let line=textLine(text,ink) else {return false}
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
    private static func sponsor(_ service:SponsorPaint.Service,_ surface:SponsorPaint.Surface,_ text:String,_ v:[CGFloat],
                                _ art:LocalSponsorArt,_ accent:CGColor,_ context:CGContext)->Bool {
        let ink=surface == .cirrus
          ? CGColor(srgbRed:245/255,green:248/255,blue:247/255,alpha:1)
          : CGColor(srgbRed:16/255,green:36/255,blue:62/255,alpha:1)
        guard let line=textLine(service == .x ? "@"+text:text,ink),
              let layout=SponsorPaint.layout(service,surface,text:text,advance:CTLineGetTypographicBounds(line,nil,nil,nil)),
              let outline=service == .github ? art.github:art.x else {return false}
        let d=CGFloat(layout.diameter),group=CGFloat(layout.group),span=CGFloat(layout.span)
        context.saveGState();defer {context.restoreGState()}
        context.translateBy(x:v[0],y:v[1]);context.scaleBy(x:v[2]/6,y:v[3]);context.translateBy(x:-group/2,y:0)
        context.saveGState()
        if service == .x {context.translateBy(x:d/2,y:0);context.scaleBy(x:d,y:1)}
        else {context.scaleBy(x:d/23,y:1/23);context.translateBy(x:-0.5,y:-12)}
        let path=CGMutablePath()
        for segment in outline {
            let a=segment.values.map {CGFloat($0)}
            switch segment.op {
            case "M":path.move(to:CGPoint(x:a[0],y:a[1]))
            case "L":path.addLine(to:CGPoint(x:a[0],y:a[1]))
            case "C":path.addCurve(to:CGPoint(x:a[4],y:a[5]),control1:CGPoint(x:a[0],y:a[1]),control2:CGPoint(x:a[2],y:a[3]))
            case "A":path.addRelativeArc(center:CGPoint(x:a[0],y:a[1]),radius:a[2],startAngle:a[3],delta:a[4])
            case "Z":path.closeSubpath()
            default:context.restoreGState();return false
            }
        }
        context.setFillColor(ink);context.addPath(path);context.fillPath(using:.evenOdd);context.restoreGState()
        if layout.showWord {
            guard lettering("GitHub",[d+1.15,0,1.99,0.74,0],ink,context) else {return false}
            context.setFillColor(accent);context.fill(CGRect(x:d+2.28,y:-0.42,width:0.056,height:0.84))
        }
        return lettering(layout.label,[group-span/2,0,span,0.76,0],ink,context)
    }
    private static func raster(_ ops:[AirlinerWingPaint.Command],width:Int=2048,height:Int=1024,
                               art:LocalSponsorArt=LocalSponsorArt(),image:CGImage?=nil,
                               surface:SponsorPaint.Surface = .airliner,transparent:Bool=false,flipY:Bool=false)->NSImage? {
        let w=width,h=height
        guard let rgb=CGColorSpace(name:CGColorSpace.sRGB),
              let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                    space:rgb,bitmapInfo:(transparent ? CGImageAlphaInfo.premultipliedLast:CGImageAlphaInfo.noneSkipLast).rawValue)
        else {return nil}
        if !flipY {context.translateBy(x:0,y:CGFloat(h));context.scaleBy(x:1,y:-1)}
        context.setLineCap(.butt)
        func ink(_ value:UInt32)->CGColor {
            CGColor(srgbRed:CGFloat((value>>16)&255)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:1)
        }
        for op in ops {
            let v=op.args.map { CGFloat($0) },color=ink(op.ink)
            context.setFillColor(color);context.setStrokeColor(color)
            func rect()->CGRect {CGRect(x:v[0],y:v[1],width:v[2],height:v[3])}
            switch op.kind {
            case "github","x":
                guard let text=op.text,let service=SponsorPaint.Service(rawValue:op.kind),
                      sponsor(service,surface,text,v,art,color,context) else {return nil}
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
            case "close":context.closePath()
            case "base":
                guard let image else {return nil}
                context.saveGState();context.translateBy(x:0,y:v[3]);context.scaleBy(x:1,y:-1)
                context.draw(image,in:rect());context.restoreGState()
            case "pathGradient":
                guard let g=CGGradient(colorsSpace:rgb,colors:[color,ink(UInt32(v[4])),ink(UInt32(v[4])),ink(UInt32(v[5]))] as CFArray,
                                       locations:[0,0.34,0.63,1]) else {return nil}
                context.saveGState();context.clip()
                context.drawLinearGradient(g,start:CGPoint(x:v[0],y:v[1]),end:CGPoint(x:v[2],y:v[3]),
                                           options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                context.restoreGState()
            case "fillRoundRect":
                context.addPath(CGPath(roundedRect:rect(),cornerWidth:v[4],cornerHeight:v[4],transform:nil))
                context.fillPath()
            case "begin":context.beginPath();context.move(to:CGPoint(x:v[0],y:v[1]))
            case "to":context.addLine(to:CGPoint(x:v[0],y:v[1]))
            case "curve":context.addCurve(to:CGPoint(x:v[4],y:v[5]),control1:CGPoint(x:v[0],y:v[1]),control2:CGPoint(x:v[2],y:v[3]))
            case "fill":context.fillPath()
            case "gradient":
                guard let g=CGGradient(colorsSpace:rgb,colors:[color,ink(UInt32(v[8]))] as CFArray,locations:[0,1]) else {return nil}
                context.saveGState();context.clip(to:rect())
                context.drawLinearGradient(g,start:CGPoint(x:v[4],y:v[5]),end:CGPoint(x:v[6],y:v[7]),options:[])
                context.restoreGState()
            case "clear":context.clear(rect())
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

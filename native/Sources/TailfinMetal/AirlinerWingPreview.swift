#if os(macOS)
import AppKit
import CoreGraphics
import TailfinCore

@MainActor enum AirlinerWingPreview {
    static func raster(_ scheme:AircraftFinish.Scheme)->NSImage? {
        let w=AirlinerWingPaint.width,h=AirlinerWingPaint.height
        guard let rgb=CGColorSpace(name:CGColorSpace.sRGB),
              let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                    space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
        else {return nil}
        context.translateBy(x:0,y:CGFloat(h));context.scaleBy(x:1,y:-1)
        context.setLineCap(.butt)
        for op in AirlinerWingPaint.draw(scheme) {
            let v=op.args.map { CGFloat($0) }
            let color=CGColor(srgbRed:CGFloat((op.ink>>16)&255)/255,green:CGFloat((op.ink>>8)&255)/255,
                              blue:CGFloat(op.ink&255)/255,alpha:1)
            context.setFillColor(color);context.setStrokeColor(color)
            func rect()->CGRect {CGRect(x:v[0],y:v[1],width:v[2],height:v[3])}
            switch op.kind {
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

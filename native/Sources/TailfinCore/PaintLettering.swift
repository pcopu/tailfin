// Ink-centric fit from Felix Yang's MIT src/aircraft/lettering.ts.
import Foundation

public enum PaintLettering {
    public struct Metrics:Sendable {
        public let left,right,above,below,advance:Double
        public init(left:Double,right:Double,above:Double,below:Double,advance:Double) {
            (self.left,self.right,self.above,self.below,self.advance)=(left,right,above,below,advance)
        }
    }
    public struct Fit:Encodable,Sendable {
        public let sx,sy,slant,dx,dy:Double
    }
    public static func fit(_ m:Metrics,width:Double,height:Double,italic:Bool)->Fit? {
        guard [m.left,m.right,m.above,m.below,m.advance,width,height].allSatisfy(\.isFinite),
              width>0,height>0,m.advance>=0 else {return nil}
        let slant=italic ? -0.18:0
        let inkWidth=max(m.left+m.right,m.advance,1),inkHeight=max(m.above+m.below,72)
        let sx=min(width/(inkWidth+abs(slant)*inkHeight),(height/inkHeight)*(italic ? 1.45:1.35))
        let sy=min(height/inkHeight,sx*(italic ? 1.16:1.95))
        return Fit(sx:sx,sy:sy,slant:slant,dx:(m.left-m.right)/2,dy:(m.above-m.below)/2)
    }
}

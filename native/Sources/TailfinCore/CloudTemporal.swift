// Scalar translation of Felix Yang's MIT Tailfin cloud-resolve-shader.ts.
import Foundation

public enum CloudTemporal {
    public struct Tap:Sendable {
        public let cloud:SIMD4<Double>
        public let hitKilometres,logDepth:Double
        public init(cloud:SIMD4<Double>,hitKilometres:Double,logDepth:Double) {
            (self.cloud,self.hitKilometres,self.logDepth)=(cloud,hitKilometres,logDepth)
        }
    }
    public struct Input:Sendable {
        public let uv,rawResolution,resolveResolution,subpixel: SIMD2<Double>
        public let sceneDistance,motion,lightning,strobe,inCloud:Double
        public let historyValid:Bool
        public init(uv:SIMD2<Double>,rawResolution:SIMD2<Double>,resolveResolution:SIMD2<Double>,
                    subpixel:SIMD2<Double>,sceneDistance:Double,historyValid:Bool,motion:Double,
                    lightning:Double=0,strobe:Double=0,inCloud:Double=0) {
            (self.uv,self.rawResolution,self.resolveResolution,self.subpixel)=(uv,rawResolution,resolveResolution,subpixel)
            (self.sceneDistance,self.historyValid,self.motion)=(sceneDistance,historyValid,motion)
            (self.lightning,self.strobe,self.inCloud)=(lightning,strobe,inCloud)
        }
    }

    public static func resolve(_ u:Input, raw:(SIMD2<Double>)->Tap,
                               history:(SIMD2<Double>)->SIMD4<Double>,
                               reproject:(Double)->SIMD4<Double>) -> SIMD4<Double> {
        let rawPixel=u.uv*u.rawResolution-u.subpixel
        let center=SIMD2(floor(rawPixel.x)+0.5,floor(rawPixel.y)+0.5)
        let depth=log2(u.sceneDistance+1)
        let foreground=smooth(4.6,6,depth)
        let sharpening=mix(1.39,2.88,u.historyValid ? (1-u.motion*0.6) : 0)
        var moment=SIMD3<Double>.zero, momentSquared=SIMD3<Double>.zero
        var minT=1.0,maxT=0.0,minLog=depth,maxLog=depth
        var accum=SIMD4<Double>.zero, weight=0.0,hit=0.0,hitWeight=0.0,validWeight=0.0
        for y in -1...1 {
            for x in -1...1 {
                let xy=center+SIMD2(Double(x),Double(y))
                let tap=raw(xy/u.rawResolution)
                let diff=abs(depth-tap.logDepth)
                let similarity=exp(diff*(-4.6))
                let valid=1-smooth(0.3,1.3,diff)
                let square=lengthSquared(xy-rawPixel)
                let w=similarity*exp(-sharpening*square)
                accum+=tap.cloud*w;weight+=w
                let h=similarity/(square+0.54)
                hit+=tap.hitKilometres*h;hitWeight+=h
                let c=rgb(tap.cloud),k=1/(luminance(c)*0.35+1)
                let v=toYCoCg(c*k)
                moment+=v*valid;momentSquared+=v*v*valid;validWeight+=valid
                if valid>0.05 {minT=min(minT,tap.cloud.w);maxT=max(maxT,tap.cloud.w)}
                minLog=min(minLog,tap.logDepth);maxLog=max(maxLog,tap.logDepth)
            }
        }
        let current=weight>0.00008 ? accum/max(weight,0.00008) : SIMD4(0,0,0,1)
        guard validWeight>0.85,u.historyValid,foreground>0 else { return current }
        let metres=hit/max(hitWeight,0.0001)*1000
        let clip=reproject(metres)
        let prev=SIMD2(clip.x/max(abs(clip.w),0.0001)*0.5+0.5,0.5-clip.y/max(abs(clip.w),0.0001)*0.5)
        guard clip.w>0.0001,prev.x>0.002,prev.x<0.998,prev.y>0.002,prev.y<0.998 else { return current }

        let count=max(validWeight,0.001), mean=moment/count
        let variation=nonnegative(momentSquared/count-mean*mean)+SIMD3(repeating:1e-7)
        let sd=SIMD3(sqrt(variation.x),sqrt(variation.y),sqrt(variation.z))
        let edge=smooth(0.32,1,maxLog-minLog)*(1-smooth(5.8,9.2,minLog))
        let flash=clamp(max(u.lightning,u.strobe*u.inCloud),0,1)
        let gamma=mix(1.88,0.75,max(edge,flash*0.55)),r=sd*gamma
        let previous=cubic(at:prev,resolution:u.resolveResolution,sample:history)
        let p=rgb(previous), scaled=toYCoCg(p/(luminance(p)*0.35+1))
        let clipped=clipToBox(scaled,min:mean-r,max:mean+r), inverse=fromYCoCg(clipped)
        let color=nonnegative(inverse/max(0.05,1-luminance(inverse)*0.35))
        let tSlack=0.015*(1-edge)
        let alpha=clamp(previous.w,max(0,minT-tSlack),min(1,maxT+tSlack))
        let confidence=smooth(0.02,0.42,lengthSquared(center-rawPixel))
        let base=mix(confidence*0.075+0.858,0.72,max(u.motion,u.inCloud*0.18))
        let mixFactor=base*mix(1,0.26,edge)*foreground*(1-flash*0.41)
        return current+(SIMD4(color.x,color.y,color.z,alpha)-current)*mixFactor
    }

    public static func cubic(at uv:SIMD2<Double>,resolution:SIMD2<Double>,
                             sample:(SIMD2<Double>)->SIMD4<Double>)->SIMD4<Double> {
        let pixel=uv*resolution
        let corner=SIMD2(floor(pixel.x-0.5)+0.5,floor(pixel.y-0.5)+0.5)
        let f=pixel-corner, one=SIMD2<Double>(repeating:1)
        let w0=f*(-0.5)*(one-f)*(one-f),w3=f*f*(-0.5)*(one-f),w12=one-(w0+w3)
        let w2=f*(f*(f*(-1.5)+SIMD2(repeating:2))+SIMD2(repeating:0.5))
        let center=corner+w2/w12
        let wc=w12.x*w12.y
        func weighted(_ point:SIMD2<Double>,_ weight:Double)->SIMD4<Double> {
            let color=sample(point/resolution)
            return color*SIMD4<Double>(repeating:weight)
        }
        let first=weighted(SIMD2<Double>(corner.x-1,center.y),w0.x*w12.y)
        let next=weighted(SIMD2<Double>(corner.x+2,center.y),w3.x*w12.y)
        let top=weighted(SIMD2<Double>(center.x,corner.y-1),w0.y*w12.x)
        let end=weighted(SIMD2<Double>(center.x,corner.y+2),w3.y*w12.x)
        let neighbours=first+next+top+end
        let v=(weighted(center,wc)+neighbours)/SIMD4<Double>(repeating:w12.x+w12.y-wc)
        return SIMD4(max(0,v.x),max(0,v.y),max(0,v.z),max(0,v.w))
    }

    private static func rgb(_ x:SIMD4<Double>)->SIMD3<Double> {SIMD3(x.x,x.y,x.z)}
    private static func luminance(_ c:SIMD3<Double>)->Double {c.x*0.2126+c.y*0.7152+c.z*0.0722}
    private static func lengthSquared(_ v:SIMD2<Double>)->Double {v.x*v.x+v.y*v.y}
    private static func toYCoCg(_ c:SIMD3<Double>)->SIMD3<Double> {
        SIMD3(c.x*0.25+c.y*0.5+c.z*0.25,c.x*0.5-c.z*0.5,c.x*(-0.25)+c.y*0.5-c.z*0.25)
    }
    private static func fromYCoCg(_ c:SIMD3<Double>)->SIMD3<Double> {SIMD3(c.x+c.y-c.z,c.x+c.z,c.x-c.y-c.z)}
    private static func clipToBox(_ p:SIMD3<Double>,min low:SIMD3<Double>,max high:SIMD3<Double>)->SIMD3<Double> {
        let center=(low+high)*0.5,ext=(high-low)*0.5+SIMD3(repeating:1e-6),d=p-center
        let ratio=d/ext, m=max(abs(ratio.x),abs(ratio.y),abs(ratio.z))
        return m>1 ? center+d/m : p
    }
    private static func nonnegative(_ c:SIMD3<Double>)->SIMD3<Double> {SIMD3(max(0,c.x),max(0,c.y),max(0,c.z))}
    private static func mix(_ a:Double,_ b:Double,_ x:Double)->Double {a+(b-a)*x}
    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}

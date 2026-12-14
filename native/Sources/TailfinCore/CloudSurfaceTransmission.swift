// Surface receiver projection from Felix Yang's MIT Tailfin cloud-volume.ts.
import Foundation

public enum CloudSurfaceTransmission {
    public struct Footprint:Encodable,Sendable {
        public let entry,nearCoordinate,farCoordinate:SIMD3<Double>
        public let weight,edge:Double
    }
    public static func projection(surface:SIMD3<Double>,eye:SIMD2<Double>,wind:SIMD2<Double>,
                                  base:Double,sun:SIMD3<Double>,near:CloudCascade,far:CloudCascade)->Footprint? {
        guard sun.y>0,[surface.x,surface.y,surface.z,eye.x,eye.y,wind.x,wind.y,base,sun.x,sun.y,sun.z].allSatisfy(\.isFinite)
        else {return nil}
        let p=surface+SIMD3(wind.x,70,wind.y)
        let lift=max(0,base-375-p.y),t=lift/max(sun.y,0.038)
        let entry=p+SIMD3(sun.x*t,lift,sun.z*t)
        let d=SIMD2(entry.x,entry.z)-eye-wind
        let uv=far.coordinate(entry)
        let edge=smooth(0.39,0.49,max(abs(uv.x-0.5),abs(uv.y-0.5)))
        return Footprint(entry:entry,nearCoordinate:near.coordinate(entry),farCoordinate:uv,
                         weight:CloudCascade.farWeight(distanceSquared:d.x*d.x+d.y*d.y),edge:edge)
    }
    public static func blend(_ p:Footprint,near:(SIMD3<Double>)->SIMD4<Double>,
                             far:(SIMD3<Double>)->SIMD4<Double>)->Double {
        var v=SIMD4<Double>.zero
        if p.weight<1 {v=near(p.nearCoordinate)}
        if p.weight>0 {v+=(far(p.farCoordinate)-v)*p.weight}
        let transmission=v.x*0.55+v.y*0.34+v.w*0.11
        return min(1,max(0,0.24+0.76*(transmission+(1-transmission)*p.edge)))
    }
    private static func smooth(_ a:Double,_ b:Double,_ v:Double)->Double {
        let t=min(1,max(0,(v-a)/(b-a)));return t*t*(3-2*t)
    }
}

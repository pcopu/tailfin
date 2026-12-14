// Rationalized paraboloid layer roots from Felix Yang's MIT Tailfin raymarch.
import Foundation

public enum CloudRayGeometry {
    public static let curvature=0.5/6_371_000
    public static let distanceLimit=115_000.0

    public static func intersect(y:Double,vertical:Double,bottom:Double,top:Double)->SIMD2<Double> {
        let a=(1-vertical*vertical)*curvature
        let hi=vertical*vertical + a*4*(top-y), lo=vertical*vertical+a*4*(bottom-y)
        let upper=sqrt(max(hi,0)),lower=sqrt(max(lo,0)),eps=1e-9
        let descending=vertical<0,above=y>top,below=y<bottom
        let entryTop=(y-top)*2/max(eps,upper-vertical)
        let entryBottom=(bottom-y)*2/max(eps,lower+vertical)
        let entry=above ? entryTop : below ? entryBottom : 3.6
        let exitTop=descending ? (upper-vertical)/max(eps,a*2) : (top-y)*2/max(eps,upper+vertical)
        let hitsBase=descending && y>=bottom && lo>0
        let exitBase=(y-bottom)*2/max(eps,lower-vertical)
        let end=hitsBase ? exitBase : exitTop
        return SIMD2(min(entry,distanceLimit),hi>0 && (!above || descending) ? min(end,distanceLimit) : 0)
    }
}

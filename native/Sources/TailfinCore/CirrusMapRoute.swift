// Closed original GPS tour overlay. No route is drawn in heading-only flight.
import Foundation

public struct CirrusMapRoute:Sendable {
    public struct Fix:Sendable {
        public let point:SIMD2<Double>,label:String,active:Bool
    }
    public let fixes:[Fix]
    public init?(route:ScenicRoute?,map:CirrusMFD.Map) {
        guard let route,route.waypoints.count<=256 else {return nil}
        fixes=route.waypoints.enumerated().map { i,waypoint in
            let raw=String(i+1)
            return Fix(point:map.pixel(world:waypoint.point),label:"WPT"+(raw.count<2 ? "0" : "")+raw,active:i==route.index)
        }
        guard fixes.allSatisfy({abs($0.point.x)<100_000 && abs($0.point.y)<100_000}) else {return nil}
    }
    /// Clip to the original MFD view after heading-up transformation; partial route stays visible.
    public static func clip(from a:SIMD2<Double>,to b:SIMD2<Double>)->(SIMD2<Double>,SIMD2<Double>)? {
        let d=b-a
        var lo=0.0,hi=1.0
        let right=510.5,bottom=302.5
        for (p,q) in [(-d.x,a.x-125),(d.x,right-a.x),(-d.y,a.y-27),(d.y,bottom-a.y)] {
            if p==0 {if q<0 {return nil};continue}
            let t=q/p
            if p<0 {lo=max(lo,t)} else {hi=min(hi,t)}
            if hi<lo {return nil}
        }
        return (a+d*lo,a+d*hi)
    }
}

import Foundation

public struct CityShadowProjection:Sendable {
    public static let width=12_288.0,pixels=2048.0
    public let origin:SIMD3<Double>
    public let incline:SIMD2<Double>
    public let active:Bool

    public init?(focus:SIMD3<Double>,sun:SIMD3<Double>,terrainVisible:Bool,hasCaster:Bool) {
        guard [focus.x,focus.y,focus.z,sun.x,sun.y,sun.z].allSatisfy(\.isFinite) else {return nil}
        let grid=Self.width/Self.pixels
        func snap(_ n:Double)->Double {floor(n/grid+0.5)*grid}
        origin=SIMD3(snap(focus.x),snap(focus.y),snap(focus.z))
        incline=SIMD2(sun.x,sun.z)/max(sun.y,0.105)
        active=terrainVisible && hasCaster && sun.y>0.035
    }
    public func uv(_ point:SIMD3<Double>)->SIMD2<Double> {
        let p=point-origin
        return (SIMD2(p.x,p.z)-incline*p.y)/Self.width+SIMD2(repeating:0.5)
    }
    public static let taps=[SIMD2(0.55,0.19),SIMD2(-0.19,0.55),SIMD2(-0.55,-0.19),SIMD2(0.19,-0.55)]
    public func visibility(uv:SIMD2<Double>,height:Double,depths:SIMD4<Double>)->Double {
        guard active else {return 1}
        func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
            let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
        }
        let valid=1-smooth(0.42,0.495,max(abs(uv.x-0.5),abs(uv.y-0.5)))
        let shadow=(0..<4).reduce(0.0) {$0+smooth(4,15,depths[$1]-height)}
        return min(1,max(0.15,1-shadow*valid*0.206))
    }
}

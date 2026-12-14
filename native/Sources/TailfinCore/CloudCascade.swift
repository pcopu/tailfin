// Layout and light-cache integration from Felix Yang's MIT Tailfin cloud-volume.ts.
import Foundation

public struct CloudCascade: Sendable {
    public struct Layout: Sendable {
        public let side,layers:Int
        public let spacing:Double
        public init(side:Int,layers:Int,spacing:Double) {
            precondition(side>0 && layers>0 && spacing.isFinite && spacing>0)
            (self.side,self.layers,self.spacing)=(side,layers,spacing)
        }
        public static let near=Layout(side:256,layers:56,spacing:160)
        public static let far=Layout(side:208,layers:32,spacing:1200)
        public var span:Double { Double(side)*spacing }
        public var count:Int { side*side*layers }
    }
    public let layout:Layout
    public let center:SIMD2<Double>
    public let base,height:Double

    public init(layout:Layout, focus:SIMD2<Double>,cloudBase:Double,cloudTop:Double) {
        self.layout=layout
        let snap=layout.spacing*16
        center=SIMD2(floor(focus.x/snap+0.5)*snap,floor(focus.y/snap+0.5)*snap)
        base=cloudBase-400
        height=cloudTop-base+280
    }

    public func voxel(_ i:SIMD3<Int32>)->SIMD3<Double> {
        SIMD3((Double(i.x)+0.5)/Double(layout.side),
              (Double(i.y)+0.5)/Double(layout.side),
              (Double(i.z)+0.5)/Double(layout.layers))
    }

    public func position(_ uv:SIMD3<Double>)->SIMD3<Double> {
        SIMD3((uv.x-0.5)*layout.span+center.x,uv.z*height+base,(uv.y-0.5)*layout.span+center.y)
    }

    public func coordinate(_ p:SIMD3<Double>)->SIMD3<Double> {
        SIMD3((p.x-center.x)/layout.span+0.5,(p.z-center.y)/layout.span+0.5,(p.y-base)/height)
    }

    public static func farWeight(distanceSquared:Double)->Double { smooth(11500*11500,18600*18600,distanceSquared) }

    public func transmittance(at uv:SIMD3<Double>,light:SIMD3<Double>,sigma:Double,
                              sample:(SIMD3<Double>)->Double)->SIMD4<Double> {
        let dir=SIMD3(light.x/layout.span,light.z/layout.span,light.y/height)
        var sun=0.0,sky=0.0,distance=180.0,step=84.0
        for i in 0..<18 {
            let t=distance+step*0.5, projected=uv+dir*t
            let edge=max(abs(projected.x-0.5),abs(projected.y-0.5))
            let inside=1-Self.smooth(0.47,0.5,edge)
            let hit=projected+SIMD3(0,0,t*t*CloudRayGeometry.curvature/height)
            sun+=sample(hit)*step*inside
            if i<11 { sky+=sample(uv+SIMD3(0,0,t/height))*step }
            distance+=step
            step*=1.262
        }
        let tau=sun*sigma,up=sky*sigma
        return SIMD4(exp(-0.66*tau),exp(-0.103*tau),exp(-0.076*up),exp(-0.022*tau))
    }

    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
    }
}

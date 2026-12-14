// Original Tailfin terrain-imagery.ts per-ring color-tap stage.
import Foundation

public enum TerrainImageTaps {
    public struct Footprint:Encodable,Sendable {
        public let gx,gy,radius:SIMD2<Double>
        public init(dx:SIMD2<Double>,dy:SIMD2<Double>,side:Double) {
            gx=dx*0.84;gy=dy*0.84
            func r(_ a:Double,_ b:Double)->Double {min(6/side,max(1.2/side,max(abs(a),abs(b))*1.15))}
            radius=SIMD2(r(gx.x,gy.x),r(gx.y,gy.y))
        }
    }
    public struct Result:Encodable,Sendable {
        public let center:SIMD3<Double>,detail:Double,grad:SIMD2<Double>
    }
    public static func sample(uv:SIMD2<Double>,footprint:Footprint,read:(SIMD2<Double>)->SIMD3<Double>)->Result {
        func luma(_ c:SIMD3<Double>)->Double {c.x*0.2126+c.y*0.7152+c.z*0.0722}
        let x=SIMD2(footprint.radius.x,0),y=SIMD2(0,footprint.radius.y)
        let cx=read(uv),n=read(uv-y),s=read(uv+y),e=read(uv+x),w=read(uv-x)
        let l=luma(cx)
        let contrast=(l-luma((n+s+e+w)*0.25))/(l+0.028)
        return Result(center:cx,detail:min(0.24,max(-0.16,contrast*0.61)),grad:SIMD2(luma(e-w),luma(s-n)))
    }
}

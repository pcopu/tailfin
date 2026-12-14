// Eight same-mid-grid horizon probes from MIT Tailfin terrain-dem-sampler.ts.
import Foundation

public enum TerrainHorizonShadow {
    public static let distances:[Double]=[125,260,510,950,1600,2600,4100,6400]
    public static func sampled(receiver:SIMD2<Double>,worldUVScale:Double,sun:SIMD3<Double>,midWeight:Double,
                               height:(SIMD2<Double>)->Double)->Double {
        guard midWeight>0,worldUVScale>0,worldUVScale.isFinite else {return 1}
        let ground=max(height(receiver),0)+5
        var horizon = -1.0
        for distance in distances {
            let p=receiver+SIMD2(sun.x,sun.z)*(worldUVScale*distance)
            horizon=max(horizon,(height(p)-ground)/distance)
        }
        let t=min(1,max(0,(sun.y-horizon+0.055)/0.110))
        let light=t*t*(3-2*t)
        return 1+(light-1)*midWeight*0.8
    }
}

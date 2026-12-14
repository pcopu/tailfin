import Foundation

/// Inverts the native development renderer's infinite reverse-Z projection.
/// The raymarch/resolve contract uses Euclidean ray distance, not depth or z.
public enum SceneDistance {
    public static let sky=115000.0
    public static func fromReverseDepth(_ depth:Double,uv:SIMD2<Double>,lens:SIMD2<Double>,
                                        near:Double=0.08,clip:Double=sky)->Double {
        guard depth.isFinite,depth>0,near.isFinite,near>0,
              lens.x.isFinite,lens.y.isFinite,lens.x>0,lens.y>0,
              uv.x.isFinite,uv.y.isFinite,clip.isFinite,clip>0 else {return sky}
        let x=(uv.x*2-1)/lens.x,y=(1-uv.y*2)/lens.y
        return min(clip,near/depth*sqrt(1+x*x+y*y))
    }
}

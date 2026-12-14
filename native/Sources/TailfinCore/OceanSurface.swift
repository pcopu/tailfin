// Native port of the pinned MIT Tailfin spectral coast and gravity-wave decisions.
import Foundation

public enum OceanSurface {
    public static let swells:[SIMD3<Double>]=[
        SIMD3(329,0.65,0.011),SIMD3(206,1.23,0.017),SIMD3(138,0.41,0.022),SIMD3(91,0.92,0.025),
        SIMD3(63,-0.54,0.019),SIMD3(43,0.78,0.023),SIMD3(26,1.39,0.022),SIMD3(17,0.17,0.018)
    ]
    public static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
    }
    /// Coast equations; caller provides linear imagery and actual coverage, not blue-pixel guesswork alone.
    public static func classify(height h:Double,land:Double,photo c:SIMD3<Double>,reference r:SIMD3<Double>,
                                imagery:Double,tropical:Double)->SIMD2<Double> {
        let evidence=smooth(0.002,0.042,min(c.z,c.y)-c.x*1.09)
        let navy=smooth(0.16,0.41,(c.z-max(c.x,c.y))/(c.z+0.004))*smooth(0.004,0.012,c.z)*(1-smooth(0.04,0.12,c.x))
        let signal=max(evidence,navy)*imagery
        let cyan=smooth(0.04,0.16,min(c.z,c.y)-c.x)
        let blue=smooth(0.002,0.022,r.z-r.x)*(1-smooth(0.006,0.034,r.x))
        let offshore=max(blue,1-smooth(0.006,0.032,max(r.x,r.y)))*(1-smooth(0.002,0.018,c.y-c.z))*(1-smooth(0.04,0.16,c.x-c.z))
        let lagoon=max(navy,cyan,offshore)*tropical*(1-smooth(58,148,h))*imagery
        let tidal=1-smooth(2,12,h)
        let edge=land+(1-signal-0.5)*0.38
        return SIMD2(max(1-smooth(0.16,0.84,edge),tidal*signal,lagoon),evidence)
    }
    public static func visible(mask:Double,land:Bool,ocean:Bool)->Bool {
        let a=land ? 1.0 : 0,b=ocean ? 1.0 : 0
        return a+(b-a)*mask >= 0.5
    }
    public static func linearDepth(height:Double,patch:Double,tropical:Double)->Double {
        max(-height,10)*(patch*0.56+0.72)+(1-tropical)*3.5
    }
    public static func fresnel(cosine:Double)->Double {
        pow(1-min(1,max(0.025,cosine)),5)*0.96+0.0204
    }
    public static func swell(at p:SIMD2<Double>,seconds:Double,footprint:Double)->SIMD2<Double> {
        var slope=SIMD2<Double>.zero
        for wave in swells {
            let d=SIMD2(cos(wave.y),sin(wave.y)),k=2*Double.pi/wave.x
            let phase=(p.x*d.x+p.y*d.y)*k-seconds*sqrt(9.81*k)
            slope += d*(cos(phase)*wave.z*(1-smooth(0.16*wave.x,0.54*wave.x,footprint)))
        }
        return slope
    }
}

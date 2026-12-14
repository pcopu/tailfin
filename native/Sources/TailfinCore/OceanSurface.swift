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
    /// Wet-surface material partition after the upstream coast classifier.
    /// Unavailable reference layers must use zero confidence, not an invented survey.
    public static func partition(sea spectral:Double,evidence:Double,height h:Double,slopeUp:Double,
                                 photo c:SIMD3<Double>,snow:Double,mid:Double,tropical:Double,
                                 surveyed:Double,trust:Double,bridge:Double)->SIMD3<Double> {
        let marine=max(1-smooth(9,38,h),spectral)
        let sea=spectral+(surveyed*marine-spectral)*trust
        let luma=c.x*0.2126+c.y*0.7152+c.z*0.0722
        let inferred=(1-sea)*smooth(0.993,0.9998,slopeUp)*evidence*smooth(1,9,h)*(1-smooth(0.12,0.26,luma))*(1-snow)
        let surveyedLake=surveyed*(1-marine)*smooth(0.67,0.92,slopeUp)
        let inland=inferred+(surveyedLake-inferred)*trust
        let deck=smooth(0.034,0.107,c.x)*(1-smooth(0.012,0.055,c.y-c.x))*(1-smooth(0.02,0.09,c.z-c.x))
        let structures=deck*(1-evidence)*(1-trust)*(1-tropical)*mid
        let wet=min(1,max(0,sea*(1-structures)+inland))
        return SIMD3(wet*(1-bridge),inland,bridge*max(wet,surveyed*trust))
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

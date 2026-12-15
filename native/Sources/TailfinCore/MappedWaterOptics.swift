// Felix Yang's MIT Tailfin coastal, surveyed inland and shore-light expressions.
public enum MappedWaterOptics {
    public struct Water:Encodable {
        public let sea,inland,span,mask,dryDeck,evidence:Double
    }
    public static func classify(height h:Double,coverage:Double,raw:SIMD3<Double>,reference r:SIMD3<Double>,
                                base:Double,tropical:Double,slope:Double,luma:Double,snow:Double,
                                water:Double,trust:Double,bridge:Double,mid:Double)->Water {
        let evidence=smooth(0.002,0.042,min(raw.z,raw.y)-raw.x*1.09)
        let navy=smooth(0.16,0.41,(raw.z-max(raw.x,raw.y))/(raw.z+0.004)) *
            smooth(0.004,0.012,raw.z)*(1-smooth(0.04,0.12,raw.x))
        let signal=max(evidence,navy)*base
        let cyan=smooth(0.04,0.16,min(raw.z,raw.y)-raw.x)
        let blue=smooth(0.002,0.022,r.z-r.x)*(1-smooth(0.006,0.034,r.x))
        let offshore=max(blue,1-smooth(0.006,0.032,max(r.y,r.x))) *
            (1-smooth(0.002,0.018,raw.y-raw.z))*(1-smooth(0.04,0.16,raw.x-raw.z))
        let lagoon=max(max(navy,cyan),offshore)*tropical*(1-smooth(58,148,h))*base
        let tidal=1-smooth(2,12,h),edge=coverage+((1-signal)-0.5)*0.38
        let spectral=max(1-smooth(0.16,0.84,edge),max(tidal*signal,lagoon))
        let marine=max(1-smooth(9,38,h),spectral)
        let sea=mix(spectral,water*marine,trust)
        let inferred=(1-sea)*smooth(0.993,0.9998,slope)*evidence*smooth(1,9,h)*(1-smooth(0.12,0.26,luma))*(1-snow)
        let surveyed=water*(1-marine)*smooth(0.67,0.92,slope)
        let inland=mix(inferred,surveyed,trust)
        let deck=smooth(0.034,0.107,raw.x)*(1-smooth(0.012,0.055,raw.y-raw.x))*(1-smooth(0.02,0.09,raw.z-raw.x))
        let structures=deck*(1-evidence)*(1-trust)*(1-tropical)*mid
        let wet=min(1,max(0,sea*(1-structures)+inland))
        return Water(sea:sea,inland:inland,span:bridge*max(wet,water*trust),mask:wet*(1-bridge),dryDeck:deck,evidence:evidence)
    }

    public struct Sample {
        public let red,green,alpha,water,trust,lamps:Double
        public init(red:Double,green:Double,alpha:Double,water:Double,trust:Double,lamps:Double) {
            (self.red,self.green,self.alpha,self.water,self.trust,self.lamps)=(red,green,alpha,water,trust,lamps)
        }
    }

    /// Sample order and coordinate units are kept separate from the sources:
    /// mid color at LOD 0.5, night at LOD 0, mapped surface at LOD 1.6.
    public static func shore(world:SIMD2<Double>,view:SIMD3<Double>,midUV:SIMD2<Double>,midScale:Double,
                             weight:Double,sunY:Double,ripple:Double,
                             lookup:(SIMD2<Double>,SIMD2<Double>)->Sample?)->SIMD3<Double> {
        if sunY>=0.025 || weight<=0.001 {return .zero}
        let slope=max(view.y,0.075)
        var coast=0.0
        for (h,k) in [(20.0,0.43),(58,0.32),(158,0.18),(345,0.07)] {
            let d=SIMD2(view.x,view.z)*(-h)/slope
            guard let s=lookup(world+d,midUV+d*midScale) else {continue}
            let dry=smooth(0.032,0.14,s.red)*(1-smooth(0.02,0.11,s.green-s.red))
            let shoreline=max(dry*(1-s.trust*s.water),s.lamps*2.8)
            coast+=shoreline*s.alpha*k
        }
        let light=min(1,max(0,1-slope))*0.29+0.018
        let dusk=1-smooth(-0.11,0.025,sunY)
        return SIMD3(1,0.58,0.28)*(min(1,coast)*weight*light*(ripple*ripple+0.04)*dusk)
    }

    private static func mix(_ a:Double,_ b:Double,_ t:Double)->Double {a+(b-a)*t}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
    }
}

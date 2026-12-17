// Midway Basin formulas ported from Felix Yang's MIT Tailfin hydrothermal.ts.
import Foundation

public enum HydrothermalBasin {
    public static func origin(in anchor:GeoAnchor)->SIMD2<Double>? {
        anchor.world(latitude:44.525075,longitude:-110.83818)
    }

    /// A locked showcase must own the entire source 280 m receiver on its
    /// current detail tile, including its circumscribed square at the seam.
    public static func coveredOrigin(in anchor:GeoAnchor,rings:TerrainCascade)->SIMD2<Double>? {
        guard let point=origin(in:anchor),let detail=rings.detail,detail.opacity==1 else {return nil}
        for dx in [-280.0,280.0] { for dz in [-280.0,280.0] {
            guard detail.weight(at:point+SIMD2(dx,dz))>0 else {return nil}
        }}
        return point
    }

    public static func shade(local:SIMD2<Double>,photo:SIMD3<Double>,lit:SIMD3<Double>,
                             view:SIMD3<Double>,sky:SIMD3<Double>,sunColor:SIMD3<Double>,
                             sunY:Double,transmission:Double,footprint:Double,elapsed:Double,wind:Double)->SIMD3<Double> {
        let range=hypot(local.x,local.y)
        guard range<280,footprint<17 else {return lit}
        let near=1-smooth(3,17,footprint)
        let light=sky*0.41+sunColor*(max(sunY,0)*transmission)
        let luma=photo.x*0.213+photo.y*0.715+photo.z*0.072
        let micro=TerrainBiome.fractal(local*0.77)-0.5
        let pool=smooth(-0.025,0.24,(photo.y-photo.x)/max(photo.y,0.035))*(1-smooth(51,66,range))
        let edge=min(1,max(0,luma*1.24+range*0.0087-0.124+micro*0.036))
        let depth=mix(SIMD3(0.001,0.05,0.212),SIMD3(0.003,0.422,0.46),smooth(0.268,0.69,edge))
        let blue=mix(depth,SIMD3(0.289,0.57,0.185),smooth(0.585,1,edge))*light+lit*0.12
        let warmth=(photo.x-photo.z)/(luma+0.08)
        let cover=smooth(-0.009,0.196,warmth+micro*0.058)*(1-smooth(74,157,range))
        let ochre=mix(SIMD3(0.569,0.112,0.011),SIMD3(0.95,0.342,0.026),smooth(0.22,0.62,luma))
        let rim=smooth(0.41,0.67,luma)*(1-smooth(48,63,range))
        let mat=mix(ochre,SIMD3(0.86,0.552,0.076),rim)*light*(luma*1.31+0.31+micro*0.24)
        let water=mix(mix(lit,mat,cover*0.88),blue,pool)
        let breeze=SIMD2(0.84,0.54)*min(2.2,max(0.35,wind))
        let ray=SIMD2(view.x,view.z)/max(view.y,0.16)
        var mist=0.0
        for h in [3.0,10,19] {
            let p=local+ray*h-breeze*(h*1.9)
            let drift=p-breeze*(elapsed*(1.7+h*0.048))
            let curl=TerrainBiome.fractal(drift*0.043+h*2.5)
            let billows=TerrainBiome.fractal(drift*0.103+curl*2.8+h*19)
            let flecks=TerrainBiome.noise(drift*0.68+billows*4)
            let density=smooth(0.43,0.75,curl*0.53+billows*0.37+flecks*0.1)
            let heat=1-smooth(12,55+h*0.8,hypot(p.x,p.y))
            let vent=1-smooth(10,46+h*0.6,hypot(p.x-102,p.y+134))
            mist+=density*(heat*0.075+vent*0.34)*(1.18-h*0.029)
        }
        return mix(lit,mix(water,light*SIMD3(0.69,0.795,0.81),mist),near)
    }

    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ t:Double)->SIMD3<Double> {a+(b-a)*t}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)}
}

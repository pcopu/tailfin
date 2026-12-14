// Air shaft, rain-column and foreground compositing operators from MIT Tailfin.
import Foundation

public enum CloudAtmosphericPasses {
    public struct Air:Sendable {
        public let camera,sun,sunColor,midSky,horizon,cloudBaseColor,cloudTopColor:SIMD3<Double>
        public let cloudBase,cloudTop,rainColumn,aerialExtinction,lightning:Double
        public init(camera:SIMD3<Double>,sun:SIMD3<Double>,sunColor:SIMD3<Double>,midSky:SIMD3<Double>,horizon:SIMD3<Double>,
                    cloudBaseColor:SIMD3<Double>,cloudTopColor:SIMD3<Double>,cloudBase:Double,cloudTop:Double,
                    rainColumn:Double,aerialExtinction:Double,lightning:Double) {
            (self.camera,self.sun,self.sunColor,self.midSky,self.horizon)=(camera,sun,sunColor,midSky,horizon)
            (self.cloudBaseColor,self.cloudTopColor,self.cloudBase,self.cloudTop)=(cloudBaseColor,cloudTopColor,cloudBase,cloudTop)
            (self.rainColumn,self.aerialExtinction,self.lightning)=(rainColumn,aerialExtinction,lightning)
        }
    }

    public static func shafts(_ u:Air,ray:SIMD3<Double>,start:Double,end:Double,phase:Double,
                               toWeather:(SIMD3<Double>)->SIMD3<Double>,sunlight:(SIMD3<Double>)->Double,
                               water:(SIMD3<Double>)->Double,streak:(SIMD2<Double>)->SIMD2<Double>)->SIMD4<Double> {
        let span=end-start
        guard span>240 && (u.sun.y > -0.07 || u.rainColumn>0) else { return SIMD4(0,0,0,1) }
        let taps=u.rainColumn>0.01 ? 19 : 7,step=span/Double(taps),mu=max(0,dot(ray,u.sun))
        let mie=pow(mu,7)*1.34+pow(mu,34)*3.08+0.19
        let amber=u.sunColor*mie,haze=u.midSky*0.52+u.horizon*0.08
        let rainColor=u.cloudBaseColor*0.72+u.cloudTopColor*0.22+SIMD3(0.39,0.54,0.88)*u.lightning
        let depth=u.cloudTop-u.cloudBase,source=u.cloudBase+depth*0.28
        var light=SIMD3<Double>.zero,trans=1.0
        for i in 0..<taps {
            let f=phase+Double(i)*0.75487767,dist=start+(Double(i)+(f-floor(f)))*step
            let p=toWeather(u.camera+ray*dist),visibility=sunlight(p),drop=source-p.y
            var rain=0.0
            if u.rainColumn>0.01 && drop>0 {
                let q=SIMD2(p.x,p.z)+SIMD2(0.39,-0.26)*drop
                let sourceWater=water(SIMD3(q.x,source,q.y))
                let shear=SIMD2(q.x*0.68-q.y*0.47,q.x*0.56+q.y*0.83)*SIMD2(0.00013,0.00038)
                let variation=streak(shear)
                rain=smooth(0.27,0.94,sourceWater)*smooth(0,depth*0.14,drop) *
                      smooth(0.16,0.78,variation.x*0.61+variation.y*0.39)*u.rainColumn
            }
            let load=rain*0.000175
            let air=exp(max(0,p.y)*(-1.0/4900))*u.aerialExtinction*1.13
            let sigma=air+load,t=exp(-sigma*step)
            let wet=clamp(load/max(1e-8,sigma),0,1)
            let scattered=haze+(rainColor-haze)*wet+amber*visibility
            light+=scattered*trans*(1-t);trans*=t
        }
        return SIMD4(light.x,light.y,light.z,trans)
    }

    public static func application(cloud:SIMD4<Double>,air:SIMD4<Double>)->SIMD4<Double> {
        SIMD4(cloud.x*air.w+air.x,cloud.y*air.w+air.y,cloud.z*air.w+air.z,cloud.w*air.w)
    }

    /// Premultiplied cloud over the scene. Transient lightning and windscreen
    /// processing belong after this stage, outside temporal history.
    public static func composite(scene:SIMD3<Double>,cloud:SIMD4<Double>,sceneDistance:Double,
                                 cloudsEnabled:Bool)->SIMD4<Double> {
        let mask=cloudsEnabled ? smooth(2.5,5.8,sceneDistance) : 0
        let trans=1+(clamp(cloud.w,0,1)-1)*mask
        let rgb=scene*trans+SIMD3(max(0,cloud.x),max(0,cloud.y),max(0,cloud.z))*mask
        let airframe=smooth(1.1,2.2,sceneDistance)*(1-smooth(255,371,sceneDistance))
        return SIMD4(rgb.x,rgb.y,rgb.z,airframe)
    }
    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}

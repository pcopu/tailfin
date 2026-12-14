// Portable form of Felix Yang's MIT Tailfin sky-shader.ts and celestial direction.
import Foundation

public enum SkyRadiance {
    public struct Input:Sendable {
        public let camera,sun,sunColor,zenith,mid,horizon,warm,cloudTop,cloudBase:SIMD3<Double>
        public let elapsed,dip,cover,storm,visibility,cirrus,aerial:Double
        public let wind:SIMD2<Double>

        public init(camera:SIMD3<Double>,sun:SIMD3<Double>,sunColor:SIMD3<Double>,zenith:SIMD3<Double>,mid:SIMD3<Double>,
                    horizon:SIMD3<Double>,warm:SIMD3<Double>,cloudTop:SIMD3<Double>,cloudBase:SIMD3<Double>,
                    elapsed:Double,dip:Double,cover:Double,storm:Double,visibility:Double,cirrus:Double,aerial:Double,wind:SIMD2<Double>) {
            (self.camera,self.sun,self.sunColor,self.zenith,self.mid)=(camera,sun,sunColor,zenith,mid)
            (self.horizon,self.warm,self.cloudTop,self.cloudBase)=(horizon,warm,cloudTop,cloudBase)
            (self.elapsed,self.dip,self.cover,self.storm,self.visibility,self.cirrus,self.aerial,self.wind) =
                (elapsed,dip,cover,storm,visibility,cirrus,aerial,wind)
        }
    }
    private static let moon=unit(SIMD3(-0.53,0.29,-0.795))

    public static func evaluate(_ u:Input,ray:SIMD3<Double>,disc:Bool=false,cirrus:Bool=false,
                                weather:(SIMD2<Double>)->SIMD4<Double>={_ in .zero},
                                detail:(SIMD3<Double>)->SIMD4<Double>={_ in .zero})->SIMD3<Double> {
        let dir=unit(ray),limb=dir.y+u.dip,up=max(0,limb)
        let high=smooth(3000,12000,u.camera.y), falloff=high*9.8+9.2
        let midBlend=1-exp(-up*falloff),zenithBlend=pow(clamp(up,0,1),0.53)
        let cosSun=dot(dir,u.sun),sunAlign=clamp(cosSun*0.5+0.5,0,1)
        let warm=pow(sunAlign,3.8)*(1-smooth(0,0.23,up))*(1-u.cover*0.84)
        let band=(1-smooth(0,0.062,up))*smooth(-0.07,0,limb)*high*(1-u.cover*0.72)
        let low=1-smooth(0.12,0.46,u.sun.y)
        let anti=pow(clamp(-cosSun*0.5+0.5,0,1),2.4)*(1-smooth(0,0.24,up))*low*(1-u.cover)
        let day=smooth(-0.145,0.05,u.sun.y)
        let horizon=mix(u.horizon,u.warm,warm)+SIMD3(0.18,0.38,0.48)*(band*0.14*day)
            + SIMD3(0.12,0.05,0.14)*(anti*0.35*day)
        var base=mix(mix(horizon,u.mid,midBlend),u.zenith,zenithBlend)
        base=mix(base,u.horizon*0.5+u.cloudBase*0.34,smooth(0,0.16,-limb))
        let cosPos=max(0,cosSun)
        let mie=pow(cosPos,12)*0.13+pow(cosPos,145)*0.72+pow(cosPos,1700)*1.1
        let boost=mix(1.34,0.72,smooth(0.05,0.48,up))
        base+=u.sunColor*(mie*boost*u.visibility*smooth(-0.06,0.02,limb))

        if cirrus && u.cirrus>0.02 && dir.y>0.008 {
            let alt=max(900,15500-u.camera.y),radial=(1-dir.y*dir.y)*(2.0/6371000)
            let t=alt*2/(dir.y+sqrt(dir.y*dir.y+alt*radial))
            let point=SIMD2(u.camera.x,u.camera.z)+u.wind+SIMD2(dir.x,dir.z)*t+SIMD2(repeating:u.elapsed*4)
            let p=SIMD2(point.x*0.78+point.y*0.62,-point.x*0.62+point.y*0.78)
            let w=weather(point*0.0000095)
            let ice=p*SIMD2(0.000026,0.000037)+SIMD2(w.y,w.z)*0.29
            let drift=detail(SIMD3(ice.x,ice.y,0.52))
            let ribbon=SIMD2(ice.x+ice.y*0.35,ice.y-ice.x*0.18)*SIMD2(1.1,3.4)+SIMD2(drift.y,drift.z)*0.092
            let filaments=detail(SIMD3(ribbon.x,ribbon.y,0.15))
            let fibreUV=ribbon*SIMD2(1.65,3.2)+SIMD2(filaments.z,filaments.w)*0.135
            let fibre=detail(SIMD3(fibreUV.x,fibreUV.y,0.73))
            let streaks=filaments.x*0.38+fibre.x*0.23+drift.x*0.39
            let wisp=smooth(0.405,0.768,streaks)*smooth(0.17,0.69,w.x)
            let opacity=wisp*smooth(0.015,0.25,dir.y)*u.cirrus*0.66
            let hue=mix(u.cloudTop,u.sunColor,pow(cosPos,3.2)*0.5+0.32)
            base=mix(base,hue,clamp(opacity,0,0.64))
        }
        if disc {
            if u.sun.y < -0.05 && dir.y>0 {
                let night=(1-smooth(-0.19,-0.05,u.sun.y))*(1-u.cover)*(1-u.storm)
                let alignment=dot(dir,moon)
                let lunar=smooth(0.999983,0.999995,alignment)*3.8+pow(max(alignment,0),200)*0.065
                let cell=SIMD2(dir.x,dir.z)/(dir.y+1)*106
                let x=floor(cell.x),y=floor(cell.y)
                var seed=fract(SIMD3(x,y,x)*SIMD3(0.1031,0.103,0.0973))
                seed+=SIMD3(repeating:dot(seed,SIMD3(seed.y,seed.z,seed.x)+SIMD3(repeating:33.33)))
                let scatter=fract((SIMD3(seed.x,seed.x,seed.y)+SIMD3(seed.y,seed.z,seed.z))*SIMD3(seed.z,seed.y,seed.x))
                let offset=SIMD2(cell.x-x,cell.y-y)-(SIMD2(scatter.x,scatter.y)*0.64+SIMD2(repeating:0.18))
                let star=exp((offset.x*offset.x+offset.y*offset.y)*(-154))*smooth(0.984,1,scatter.z)*smooth(0.02,0.24,dir.y)
                base+=SIMD3(0.75,0.85,1)*(night*(lunar+star*0.35))
            }
            let outer=smooth(0.999976,0.999994,cosSun),core=smooth(0.999985,0.999999,cosSun)
            base+=u.sunColor*(outer*mix(0.62,1,core)*32*u.visibility*smooth(-0.015,0.015,limb))
        }
        return base
    }

    public static func aerial(_ u:Input,surface:SIMD3<Double>,at point:SIMD3<Double>)->SIMD3<Double> {
        let d=point-u.camera,dist=sqrt(dot(d,d)),ray=d/max(dist,0.001)
        let altitude=max(0,point.y),vertical=max(1,u.camera.y-altitude)
        func column(_ scale:Double)->Double {exp(altitude/(-scale))*(1-exp(vertical/(-scale)))*scale/vertical}
        let ext=(SIMD3(0.38,0.72,1.42)*column(8200)+SIMD3(repeating:column(1500)*1.75))
            * u.aerial*(smooth(10000,65000,dist)*0.67+1.08)
        let tr=SIMD3(exp(-ext.x*dist),exp(-ext.y*dist),exp(-ext.z*dist))
        let limb=evaluate(u,ray:SIMD3(ray.x,max(ray.y,-u.dip-0.008),ray.z))
        let horizontal=hypot(d.x,d.z), fade=smooth(44000,138000,horizontal)
        let near=mix(u.mid,limb,0.35)*0.68
        let inscatter=mix(near,limb,smooth(9000,104000,horizontal))
        return inscatter+(surface-inscatter)*tr*(1-fade)
    }

    private static func unit(_ d:SIMD3<Double>)->SIMD3<Double> {d/max(1e-12,sqrt(dot(d,d)))}
    private static func fract(_ d:SIMD3<Double>)->SIMD3<Double> {SIMD3(d.x-floor(d.x),d.y-floor(d.y),d.z-floor(d.z))}
    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    private static func mix(_ a:Double,_ b:Double,_ x:Double)->Double {a+(b-a)*x}
    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ x:Double)->SIMD3<Double> {a+(b-a)*x}
    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}

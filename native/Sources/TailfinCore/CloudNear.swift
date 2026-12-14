// Swift translation of the MIT Tailfin near-field IMC and fringe ray loops.
import Foundation

public enum CloudNear {
    public struct Input:Sendable {
        public let camera,ray,top,base,directSun,port,starboard:SIMD3<Double>
        public let sceneDistance,nearStart,localCloud,imc,jitter,sunVisibility,strobe,wingLights:Double
        public init(camera:SIMD3<Double>,ray:SIMD3<Double>,top:SIMD3<Double>,base:SIMD3<Double>,directSun:SIMD3<Double>,
                    port:SIMD3<Double>,starboard:SIMD3<Double>,sceneDistance:Double,nearStart:Double,localCloud:Double,
                    imc:Double,jitter:Double,sunVisibility:Double,strobe:Double,wingLights:Double) {
            (self.camera,self.ray,self.top,self.base,self.directSun,self.port,self.starboard)=(camera,ray,top,base,directSun,port,starboard)
            (self.sceneDistance,self.nearStart,self.localCloud,self.imc,self.jitter)=(sceneDistance,nearStart,localCloud,imc,jitter)
            (self.sunVisibility,self.strobe,self.wingLights)=(sunVisibility,strobe,wingLights)
        }
    }
    public struct Volume:Sendable {
        public var radiance=SIMD3<Double>.zero,transmittance=1.0,hitSum=0.0,hitWeight=0.0
        public var taps=0
        public init() {}
        mutating func accumulate(_ light:SIMD3<Double>,_ trans:Double,_ distance:Double) {
            let w=transmittance*(1-trans)
            radiance+=light*w;hitSum+=distance*w;hitWeight+=w;transmittance*=trans
            taps+=1
        }
    }
    public static func run(_ u:Input,toWeather:(SIMD3<Double>)->SIMD3<Double>,
                           noise:(SIMD3<Double>)->SIMD4<Double>,detail:(SIMD3<Double>)->SIMD4<Double>,
                           lightning:(SIMD3<Double>)->SIMD3<Double>)->Volume {
        var out=Volume()
        if u.imc>0.05 && u.sceneDistance>u.nearStart {
            let axis=SIMD3<Double>(0.34,0.84,-0.42), storm=axis/sqrt(dot(axis,axis))
            let bias=clamp(dot(u.ray,storm)*0.5+0.5,0,1)
            for i in 0..<18 {
                let f0=Double(i)*(1.0/18),f1=Double(i+1)*(1.0/18)
                let t0=u.nearStart+210*(f0*0.2+f0*f0*0.8),t1=u.nearStart+210*(f1*0.2+f1*f1*0.8)
                guard t0<u.sceneDistance,out.transmittance>0.0022 else { continue }
                let t=mix(t0,t1,u.jitter),length=max(0.8,min(t1,u.sceneDistance)-t0)
                let near=u.camera+u.ray*t,adv=toWeather(near),relative=t-u.nearStart
                let cell=noise(adv*(1.0/560)),mid=detail(adv*(1.0/125))
                let macro=smooth(0.24,0.76,cell.x*0.64+cell.y*0.36), roll=mid.x*0.56+mid.y*0.28+mid.w*0.16
                let gate=smooth(u.nearStart,u.nearStart+10.5,t)
                let density=max(smooth(0.44,0.66,macro*0.48+roll*0.52),smooth(92,175,relative)*0.92)*gate
                let tap=noise((adv+storm*85)*(1.0/560)).x
                let occlusion=clamp(tap*0.66+mid.z*0.34,0,1)
                let light=exp(-occlusion*3.5)*mix(0.14,1,macro)*mix(0.46,1.52,bias)
                let ridge=smooth(0.38,0.74,roll)*0.36
                let shade=clamp(pow(clamp(light*1.72,0,1),1.08)+ridge*mix(0.3,1,macro),0,1)
                let silver=u.top*2.8+u.directSun*0.085
                var color=mix(u.top*0.42,silver,shade)+u.directSun*(u.sunVisibility*0.08*shade)
                color+=lightning(near)*(shade*0.58+0.12)
                let p=near-u.port,s=near-u.starboard,port=dot(p,p),star=dot(s,s)
                let xenon=exp(-0.026*port)+exp(-0.026*star)
                color+=(SIMD3(0.88,0.95,1)*(xenon*u.strobe*1.85)
                        + SIMD3(1,0.14,0.1)*(exp(-0.22*port)*0.18)
                        + SIMD3(0.1,1,0.36)*(exp(-0.22*star)*0.18))*u.wingLights
                let extinction=mix(0.0035,0.108,density)*gate*u.imc
                out.accumulate(color,exp(-extinction*length),t)
            }
        } else if u.localCloud>0.05 && u.sceneDistance>6 {
            for (center,length) in [(12.0,16.0),(36.0,32.0),(84.0,58.0)] {
                let t=center+(u.jitter-0.5)*(length*0.7)
                guard t<u.sceneDistance,out.transmittance>0.02 else {continue}
                let p=u.camera+u.ray*t,d=detail(toWeather(p)*(1.0/135))
                let color=mix(u.base*0.65,u.top*1.02,d.y)+u.directSun*(u.sunVisibility*0.28)+lightning(p)
                let extinction=u.localCloud*u.localCloud*d.x*0.012
                out.accumulate(color,exp(-extinction*length),t)
            }
        }
        return out
    }

    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    private static func mix(_ a:Double,_ b:Double,_ x:Double)->Double {a+(b-a)*x}
    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ x:Double)->SIMD3<Double> {a+(b-a)*x}
    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}

// Scalar scattering and local-light counterparts of MIT Tailfin cloud-scattering.ts.
import Foundation

public enum CloudLight {
    public struct Palette:Sendable {
        public let bottom,top,bounce:SIMD3<Double>
        public let storm,skyCover,sunHeight:Double
        public init(bottom:SIMD3<Double>,top:SIMD3<Double>,bounce:SIMD3<Double>,
                    storm:Double,skyCover:Double,sunHeight:Double) {
            (self.bottom,self.top,self.bounce,self.storm,self.skyCover,self.sunHeight) =
                (bottom,top,bounce,storm,skyCover,sunHeight)
        }
    }
    public static func phase(cosine:Double)->SIMD3<Double> {
        func hg(_ g:Double)->Double {
            let g2=g*g
            return (1-g2)/(pow(max(0.045,1+g2-g*2*cosine),1.5)*(4*Double.pi))
        }
        let single=(min(hg(0.83),4.85)*0.38+hg(0.44)*0.36+hg(-0.33)*0.26)*17.7
        return SIMD3(single,mix(0.079577,hg(0.3),0.61)*5.95,0.216)
    }

    public static func radiance(phase phaseV:SIMD3<Double>,light:SIMD4<Double>,field:SIMD4<Double>,
                                directSun:SIMD3<Double>,density:Double,palette:Palette)->SIMD3<Double> {
        let tower=palette.storm*(smooth(0.15,0.83,field.z)*(-0.55)+0.63)
        let height=smooth(0.02,0.92,field.y), skyView=light.z*0.85+0.15
        let core=smooth(0.001,0.014,density),above=height*0.47+skyView*0.53
        let energy=phaseV.x*light.x*(core*0.3+0.91)+phaseV.y*light.y*(above*0.48+0.52)+phaseV.z*light.w*above
        let lowLight=1-smooth(-0.035,0.18,palette.sunHeight)
        let tint=mix(SIMD3(0.53,0.29,0.13),SIMD3(1.35,1.24,0.96),field.z)
        let direct=directSun*energy*(1-tower)*mix(SIMD3(repeating:1),tint,lowLight)
        let sky=mix(palette.bottom,palette.top,height)
        let cool=smooth(0.02,0.32,field.z), diffuse=palette.skyCover*(cool*0.23+0.047)*(skyView*(-0.28)+1)
        let ambient=sky*(skyView*0.435+0.113+diffuse)*(1-tower)
        let b=clamp(1-field.y,0,1), ground=palette.bounce*pow(b,2)*(1-palette.storm*0.7)*0.205
        return direct+ambient+ground
    }

    public static func local(position p:SIMD3<Double>,sun:SIMD3<Double>,jitter:Double,density:Double,
                             field:SIMD4<Double>,sigma:Double,baseDensity:Double,broad:SIMD4<Double>,
                             sample:(SIMD3<Double>)->SIMD4<Double>,
                             moisture:(SIMD3<Double>,SIMD4<Double>)->Double)->SIMD4<Double> {
        guard sun.y > -0.069 else {return broad}
        let start=jitter-0.5
        let near=p+sun*(start*16+26),far=p+sun*(start*70+106)
        let farField=sample(far),nearField=field+(farField-field)*0.245
        let nearDensity=moisture(near,nearField)
        let optical=(density*6+nearDensity*62+farField.w*baseDensity*112)*sigma
        let up=p+SIMD3(0,start*34+64,0)
        let vertical=sample(up).w*baseDensity*19*sigma
        return broad*SIMD4(exp(-1.38*optical),exp(-0.39*optical),exp(-vertical),exp(-0.093*optical))
    }
    private static func mix(_ a:Double,_ b:Double,_ x:Double)->Double {a+(b-a)*x}
    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ x:Double)->SIMD3<Double> {a+(b-a)*x}
    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}

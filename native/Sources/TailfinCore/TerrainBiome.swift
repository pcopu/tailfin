// Land material terms from Felix Yang's MIT Tailfin terrain-shader.ts.
import Foundation

public enum TerrainBiome {
    public struct Surface:Encodable,Sendable {
        public let snow,rock,forest,wet,roughness,relief,bump:Double
        public let albedo:SIMD3<Double>
    }
    public struct Features:Sendable {
        public let a,b,c,macro,med,fine,canopyA,canopyB:Double
        public init(a:Double,b:Double,c:Double,macro:Double,med:Double,fine:Double,canopyA:Double,canopyB:Double) {
            (self.a,self.b,self.c,self.macro,self.med,self.fine,self.canopyA,self.canopyB)=(a,b,c,macro,med,fine,canopyA,canopyB)
        }
        public init(at p:SIMD2<Double>) {
            func noise(_ scale:Double,_ x:Double,_ z:Double)->Double {TerrainBiome.noise(p*scale+SIMD2(x,z))}
            func ridge(_ scale:Double,_ x:Double,_ z:Double)->Double {1-abs(noise(scale,x,z)*2-1)}
            self.init(a:TerrainBiome.fractal(p*0.0045+SIMD2(3.7,-5.1)),b:noise(0.022,-8.2,6.4),c:noise(0.068,11.3,-9.7),
                      macro:ridge(0.0092,4.1,-2.7),med:ridge(0.026,-7.3,5.9),fine:ridge(0.064,9.4,-6.2),
                      canopyA:noise(0.048,2.3,8.1),canopyB:noise(0.108,-6.4,3.7))
        }
    }
    public static func shade(photo rgb:SIMD3<Double>,height h:Double,slope:Double,distance:Double,rain:Double,inland:Double,
                             microShade:Double,bridge:Double=0,dryDeck:Double=0,features f:Features)->Surface {
        let near=1-smooth(12_000,42_000,distance),mid=1-smooth(22_000,88_000,distance)
        let rockStrata=smooth(0.24,0.76,sin(h*0.115+f.macro*3.4+f.a*2.6)*0.5+0.5)
        let luma=rgb.x*0.2126+rgb.y*0.7152+rgb.z*0.0722
        let maximum=max(rgb.x,rgb.y,rgb.z),minimum=min(rgb.x,rgb.y,rgb.z)
        let chroma=(maximum-minimum)/max(maximum,0.005)
        let rawSnow=smooth(0.24,0.52,luma)*(1-smooth(0.14,0.36,chroma))*smooth(820,1520,h)
        let ribs=(1-smooth(0.42,0.68,slope))*smooth(0.42,0.76,f.med)*mid
        let snow=rawSnow*(1-ribs*0.62)
        let rock=(1-smooth(0.6,0.86,slope))*(1-snow)*(1-inland)
        let green=rgb.y-max(rgb.x,rgb.z)*0.88
        let forest=smooth(0.006,0.042,green)*((1-smooth(0.03,0.24,luma))*0.65+0.35)*(1-snow)*(1-inland)*(1-rock*0.7)
        let canopy=f.canopyA*0.6+f.canopyB*0.4*near
        let strata=f.macro*f.macro*0.38+f.med*f.med*0.32+rockStrata*0.18+f.fine*0.12*near
        let crevasse=pow(f.med*0.62+f.fine*0.38*near,2.2)
        let soil=f.a*0.42+f.b*0.34+f.c*0.24*near
        let relief=mix(mix(mix(soil,canopy,forest),strata,rock),crevasse,snow*0.75)+luma*0.62
        let bump=mix(mix(0.11,0.18,forest),0.34,max(rock,snow*0.48))*(1-inland)*mid
        let shore=(1-smooth(0,4.5,h+(f.a-0.5)*2.2))*smooth(-0.7,0.15,h)
        let wet=max(rain,shore*0.74)*(1-snow*0.92)*(1-inland)
        let cliff=mix(color(0x35393f),color(0x575856),rockStrata),ice=mix(rgb,color(0xb9d2ea),0.24)
        var albedo=mix(mix(rgb,cliff,rawSnow*ribs*0.58),ice,snow*(1-crevasse)*mid*0.42)
        albedo *= mix(1,0.68,wet)*mix(1,0.9,-(microShade-1))
        let rockMod=mix(0.84,1.15,rockStrata*0.55+f.med*0.45)
        let generalMod=mix(0.9,1.1,f.b*0.45+f.a*0.35+f.c*0.2)
        let mod=mix(mix(generalMod,mix(0.88,1.12,canopy),forest),rockMod,rock)
        albedo *= mix(1,mod,mid*0.72*(1-inland)*(1-snow*0.65))
        let asphalt=mix(SIMD3(0.071,0.079,0.089),SIMD3(0.21,0.203,0.19),f.c)
        albedo=mix(albedo,mix(asphalt,rgb,dryDeck*0.53),bridge)
        let rough=min(0.96,max(0.08,mix(mix(mix(mix(0.95,0.92,forest),0.86,rock),0.93,snow),0.22,wet*0.82)))
        return Surface(snow:snow,rock:rock,forest:forest,wet:wet,roughness:mix(rough,0.07,inland),relief:relief,bump:bump,albedo:albedo)
    }
    public static func noise(_ p:SIMD2<Double>)->Double {
        func fract(_ a:Double)->Double {a-floor(a)}
        func hash(_ x:Double,_ z:Double)->Double {
            let a=fract((x-floor(x/512)*512)*0.1031),b=fract((z-floor(z/512)*512)*0.1031)
            let d=a*(b+33.33)+b*(a+33.33)+a*(a+33.33)
            return fract((a+d+b+d)*(a+d))
        }
        func curve(_ a:Double)->Double {a*a*a*(a*(a*6-15)+10)}
        let x=floor(p.x),z=floor(p.y),u=curve(fract(p.x)),v=curve(fract(p.y))
        return mix(mix(hash(x,z),hash(x+1,z),u),mix(hash(x,z+1),hash(x+1,z+1),u),v)
    }
    public static func fractal(_ p0:SIMD2<Double>)->Double {
        var p=p0,norm=0.0,sum=0.0,a=0.54
        for _ in 0..<3 {
            sum+=noise(p)*a;norm+=a;p=SIMD2(p.x*1.6-p.y*1.2+13.7,p.x*1.2+p.y*1.6-9.3);a*=0.48
        }
        return sum/norm
    }
    private static func color(_ i:UInt32)->SIMD3<Double> {
        func lin(_ k:UInt32)->Double {let x=Double(k&255)/255;return x<=0.04045 ? x/12.92:pow((x+0.055)/1.055,2.4)}
        return SIMD3(lin(i>>16),lin(i>>8),lin(i))
    }
    private static func mix(_ a:Double,_ b:Double,_ t:Double)->Double {a+(b-a)*t}
    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ t:Double)->SIMD3<Double> {a+(b-a)*t}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)}
}

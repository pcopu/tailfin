import Foundation

public enum CirrusProceduralCabin {
    public struct Carbon:Sendable {
        public let color:SIMD3<Double>
        public let roughness,height,ao:Double
    }
    static func smooth(_ x:Double,_ a:Double,_ b:Double)->Double {
        let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)
    }
    static func mix(_ x:Double,_ y:Double,_ v:Double)->Double {x+(y-x)*v}
    static func color(_ rgb:Int)->SIMD3<Double> {
        func c(_ x:Int)->Double {
            let v=Double(x&255)/255
            return v<0.04045 ? v*0.0773993808:pow(v*0.9478672986+0.0521327014,2.4)
        }
        return SIMD3(c(rgb>>16),c(rgb>>8),c(rgb))
    }
    public static func carbon(metric p:SIMD3<Double>,normal n:SIMD3<Double>,footprint fp:Double,vertexAO:Double=1)->Carbon {
        let x=abs(n.x),y=abs(n.y),z=abs(n.z)
        let uv=y>z && y>x ? SIMD2(p.x,p.z) : x>z && x>=y ? SIMD2(p.z,p.y):SIMD2(p.x,p.y)
        let t=uv/0.003,ix=floor(t.x),iy=floor(t.y)
        let u=sin((t.x-ix)*Double.pi),v=sin((t.y-iy)*Double.pi)
        let bands=ix+iy,warp=(bands-floor(bands/4)*4)<2
        let h=warp ? u*(0.76+v*0.24):v*(0.76+u*0.24)*0.84
        let tow=warp ? 0.35+u*0.65:v*0.48,aa=1-smooth(fp,0.0009,0.0024)
        let recess=smooth(hypot(max(0,abs(abs(p.x+0.05)-0.205)-0.176),max(0,abs(p.y-0.154)-0.122)),0,0.026)
        let brow=smooth(p.y,0.25,0.34),w=mix(0.42,tow,aa)
        let darkest=color(0x1f2023),lightest=color(0x45464a)
        return Carbon(color:darkest+(lightest-darkest)*w,roughness:min(0.38,max(0.26,0.32+(0.5-h)*aa*0.08)),
                      height:h*aa,ao:vertexAO*mix(0.48,1,recess)*(1-brow*0.52))
    }
    public static func brushedTangent(_ v:SIMD3<Double>)->SIMD4<Double> {
        let norm=sqrt(v.x*v.x+v.y*v.y+v.z*v.z)
        guard norm>0,norm.isFinite else {return SIMD4(0,1,0,1)}
        let n=v/norm
        let t=abs(n.x)<0.9 ? SIMD3(0,n.z,-n.y):SIMD3(n.y,-n.x,0)
        let squared=t.x*t.x+t.y*t.y+t.z*t.z
        return squared<1e-6 ? SIMD4(0,1,0,1):SIMD4(t/sqrt(squared),1)
    }
}

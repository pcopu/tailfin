// Swift port of the MIT procedural texture generator in Tailfin cloud-noise.ts.
import Foundation

public enum CloudTextures {
    public static let baseSize=96
    public static let weatherSize=256

    private static func axis(_ x: Double,_ size: Int,_ smooth: Bool) -> (Int,Int,Double) {
        let wrap = ((x.truncatingRemainder(dividingBy:1)+1).truncatingRemainder(dividingBy:1))*Double(size)
        let lo=Int(floor(wrap)),t=wrap-Double(lo)
        return (lo%size,(lo+1)%size,smooth ? t*t*(3-2*t) : t)
    }
    private static func mix(_ a: Double,_ b: Double,_ t: Double)->Double { a+(b-a)*t }
    private static func unit(_ x:Double)->Double { min(1,max(0,x)) }
    private static func byte(_ x:Double)->UInt8 { UInt8(floor(unit(x)*255+0.5)) }

    private static func value3(_ grid:[Float],_ n:Int,_ u:Double,_ v:Double,_ w:Double,_ smooth:Bool)->Double {
        let (x,X,tx)=axis(u,n,smooth),(y,Y,ty)=axis(v,n,smooth),(z,Z,tz)=axis(w,n,smooth)
        func sample(_ i:Int,_ j:Int,_ k:Int)->Double { Double(grid[(k*n+j)*n+i]) }
        let a=mix(sample(x,y,z),sample(X,y,z),tx),b=mix(sample(x,Y,z),sample(X,Y,z),tx)
        let c=mix(sample(x,y,Z),sample(X,y,Z),tx),d=mix(sample(x,Y,Z),sample(X,Y,Z),tx)
        return mix(mix(a,b,ty),mix(c,d,ty),tz)
    }

    public static func baseRGBA() -> [UInt8] {
        let w4=CloudNoise.worley(size:32,period:4,seed:1337)
        let w6=CloudNoise.worley(size:32,period:6,seed:4219)
        let w11=CloudNoise.worley(size:48,period:11,seed:7919)
        let w18=CloudNoise.worley(size:48,period:18,seed:15485)
        var rng=CloudNoise.Generator(seed:99173)
        let r4=(0..<64).map { _ in rng.next() }
        let r8=(0..<512).map { _ in rng.next() }
        let r16=(0..<4096).map { _ in rng.next() }
        let n=baseSize, inv=1/Double(n)
        var out=[UInt8]()
        out.reserveCapacity(n*n*n*4)
        for z in 0..<n {
            let w=Double(z)*inv
            for y in 0..<n {
                let v=Double(y)*inv
                for x in 0..<n {
                    let u=Double(x)*inv
                    let fbm=value3(r4,4,u,v,w,true)*0.54
                        + value3(r8,8,u+0.37,v+0.19,w+0.61,true)*0.30
                        + value3(r16,16,u+0.71,v+0.43,w+0.29,true)*0.16
                    let a=value3(w4,32,u,v,w,false),b=value3(w6,32,u,v,w,false)
                    let c=value3(w11,48,u,v,w,false),d=value3(w18,48,u,v,w,false)
                    let macro=a*0.6+b*0.4, lower=(1-macro)*0.72
                    let f=unit((fbm-lower)/(1-lower+0.0001))
                    out.append(byte(f*0.62+macro*0.38))
                    out.append(byte(b)); out.append(byte(c)); out.append(byte(d))
                }
            }
        }
        return out
    }

    public static func weatherRGBA() -> [UInt8] {
        func grid(_ n:Int,_ seed:UInt32)->[Float] {
            var rng=CloudNoise.Generator(seed:seed)
            return (0..<n*n).map { _ in rng.next() }
        }
        let g2=grid(2,1777),g3=grid(3,2411),g4=grid(4,3011),g8=grid(8,5023)
        let g16=grid(16,8017),g32=grid(32,12041),t5=grid(5,20021),t7=grid(7,31019)
        func val(_ u:Double,_ v:Double,_ n:Int,_ g:[Float])->Double {
            let (x,X,a)=axis(u,n,true),(y,Y,b)=axis(v,n,true)
            return mix(mix(Double(g[y*n+x]),Double(g[y*n+X]),a),
                       mix(Double(g[Y*n+x]),Double(g[Y*n+X]),a),b)
        }
        var out=[UInt8]()
        let n=weatherSize
        out.reserveCapacity(n*n*4)
        for y in 0..<n {
            let v=Double(y)/Double(n)
            for x in 0..<n {
                let u=Double(x)/Double(n)
                let warpU=(val(u,v,2,g2)-0.5)*0.15+(val(u+0.13,v+0.41,4,g4)-0.5)*0.095
                let warpV=(val(u+0.37,v+0.19,2,g2)-0.5)*0.15+(val(u+0.59,v+0.07,4,g4)-0.5)*0.095
                let a=u+warpU,b=v+warpV
                let n2=val(a,b,2,g2),n3=val(a+0.23,b+0.61,3,g3),n4=val(a+0.41,b+0.17,4,g4)
                let n8=val(a+0.67,b+0.53,8,g8),n16=val(a+0.19,b+0.83,16,g16),n32=val(a+0.73,b+0.37,32,g32)
                let front=n2*0.52+n3*0.48
                let t=unit((front-0.26)/(0.64-0.26)), dry=t*t*(3-2*t)
                let cluster=n4*0.5+n8*0.34+n16*0.16
                let cov=unit((cluster*(0.38+0.62*dry)+front*0.25-0.17)/0.54)
                let tower=unit((val(a,b,5,t5)*0.56+val(a+0.19,b+0.31,16,g16)*0.28+dry*0.16-0.28)/0.48)
                let top=0.24+0.76*pow(unit(val(a,b,7,t7)*0.42+tower*0.42+dry*0.16),1.28)
                let fine=0.5+0.5*(n8*0.32+n16*0.42+n32*0.26)
                out.append(byte(cov)); out.append(byte(tower)); out.append(byte(top)); out.append(byte(fine))
            }
        }
        return out
    }
}

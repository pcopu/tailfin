// Linear-sRGB palette math ported from Felix Yang's MIT Tailfin sky-shader.ts.
import Foundation

public struct SkyLighting:Sendable {
    public let sun,zenith,mid,horizon,warm,cloudTop,cloudBase,ground:SIMD3<Double>
    public let sunIntensity,hemiIntensity,dipRadians:Double

    public init(elevation:Double,altitude:Double,overcast:Double,storm:Double,sunScale:Double,hemiScale:Double) {
        let dip=acos(6371000/(6371000+max(0,altitude)))
        let el=elevation, apparent=el+dip/(Double.pi/180)
        let disc=Self.smooth(-0.4,0.8,apparent),mass=Self.smooth(-0.5,6,apparent)
        let twilight=Self.smooth(-10.5,-3,el),day=Self.smooth(-3,5,el),gold=Self.smooth(2,16,el),noon=Self.smooth(16,48,el)
        let high=Self.clamp((altitude-2500)/9500,0,1), ray=exp(-max(0,altitude)/14500)
        let stormMix=Self.clamp(overcast*0.65+storm*0.55,0,0.96)
        func colors(_ a:Int,_ b:Int,_ c:Int)->SIMD3<Double> {
            Self.mix(Self.mix(Self.linear(a),Self.linear(b),gold),Self.linear(c),noon)
        }
        func time(_ value:SIMD3<Double>,_ evening:Int,_ night:Int)->SIMD3<Double> {
            Self.mix(Self.mix(value,Self.linear(evening),1-day),Self.linear(night),1-twilight)
        }
        var z=Self.mix(Self.mix(colors(0x1b2b51,0x244675,0x234c86),Self.linear(0x102746),high*0.88),
                       Self.linear(0x131c2b),stormMix)*((1+(0.72-1)*high)*(0.84+0.16*ray)*(1-storm*0.44))
        var m=Self.mix(colors(0x54658c,0x39699e,0x3578b4),Self.linear(0x233144),stormMix)*((1+(0.78-1)*high)*(1-storm*0.4))
        var h=Self.mix(colors(0xab877d,0x89aacd,0x9ac2e6),Self.linear(0x4d5f73),stormMix)*(1-storm*0.42)
        var w=Self.mix(colors(0xffa053,0xffca84,0xe8f3fc),Self.linear(0x667789),stormMix)*(1-storm*0.46)
        let s=Self.mix(colors(0xffab60,0xffdb9d,0xfff8ed),Self.linear(0xb0c3d8),stormMix*0.82)
        var top=Self.mix(Self.mix(Self.linear(0x739ccd),Self.linear(0x83abd2),noon),Self.linear(0x3e5066),stormMix)*(1-storm*0.34)
        var base=Self.mix(Self.mix(Self.linear(0x405372),Self.linear(0x516b8c),noon),Self.linear(0x131b28),stormMix)*(1-storm*0.48)
        var bounce=Self.mix(Self.mix(Self.linear(0x5f584d),Self.linear(0x455652),noon),Self.linear(0x151d26),stormMix)
        let diffuse=Self.smooth(0.22,0.88,overcast)*(1-storm*0.51)
        let grey=diffuse*(0.4+0.6*Self.smooth(-3,20,el))
        z=Self.mix(z,Self.linear(0x8e9caa),grey*0.82)
        m=Self.mix(m,Self.linear(0x8e9caa),grey*0.91)
        h=Self.mix(h,Self.linear(0xafbac0),grey*0.9)
        w=Self.mix(w,Self.linear(0xafbac0),grey*0.82)
        base=Self.mix(base,Self.linear(0x98a7b2),diffuse*0.94)
        top=Self.mix(top,Self.linear(0xafbac0),diffuse*0.91)
        bounce=Self.mix(bounce,Self.linear(0x596567),diffuse)
        let daylight=0.086+twilight*0.136+day*0.68
        sun=s*(disc*(0.24+0.76*mass))
        zenith=time(z,0x182541,0x080e1e)
        let mid=time(m,0x445888,0x13213a);self.mid=mid
        let loss=stormMix*(1-day)
        horizon=Self.mix(time(h,0x896b79,0x25334d),mid,loss*0.68)
        warm=Self.mix(time(w,0xf77543,0x25334d),mid,loss*0.88)
        cloudTop=Self.mix(top*daylight,Self.linear(0x13213a),(1-twilight)*0.43)
        cloudBase=Self.mix(base*daylight,Self.linear(0x141926),(1-twilight)*0.38)
        ground=Self.mix(bounce*daylight,Self.linear(0x141926),(1-twilight)*0.62)
        sunIntensity=(2.35+(4.05-2.35)*(gold*0.55+noon*0.45))*sunScale
        hemiIntensity=(0.76+(1.12-0.76)*(gold*0.5+noon*0.5))*hemiScale
        dipRadians=dip
    }

    private static func linear(_ value:Int)->SIMD3<Double> {
        func channel(_ v:Int)->Double { let c=Double(v&255)/255;return c<0.04045 ? c*0.0773993808 : pow(c*0.9478672986+0.0521327014,2.4) }
        return SIMD3(channel(value>>16),channel(value>>8),channel(value))
    }
    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ x:Double)->SIMD3<Double> {a+(b-a)*x}
    private static func clamp(_ x:Double,_ a:Double,_ b:Double)->Double {min(b,max(a,x))}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=clamp((x-a)/(b-a),0,1);return t*t*(3-2*t)}
}

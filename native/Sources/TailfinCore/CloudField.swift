// Scalar reference for Felix Yang's MIT Tailfin createCloudField TSL operator.
// Samples decoded UNORM textures with the normalized, repeat, linear base level.
import Foundation

public struct CloudField: Sendable {
    private let base, weather: [UInt8]
    public init(base:[UInt8],weather:[UInt8]) {
        precondition(base.count == 96*96*96*4 && weather.count == 256*256*4)
        (self.base,self.weather)=(base,weather)
    }
    public init() { self.init(base:CloudTextures.baseRGBA(),weather:CloudTextures.weatherRGBA()) }
    public func sample(_ point:SIMD3<Double>,style:WeatherStyle,coverage:Double,hero:SIMD2<Double> = .zero,heroStrength:Double?=nil)->SIMD4<Double> {
        let x=SIMD2(point.x,point.z), wind=x
        let cb=smooth(0.24,0.56,style.stormDarkening)
        let lift=unit((point.y-style.cloudBase)/(style.cloudTop-style.cloudBase))
        var warp=SIMD2(
            sin(dot(wind,SIMD2(0.000113,0.000067)))*210+cos(dot(wind,SIMD2(-0.000089,0.000137))+1.37)*135
                + sin(dot(wind,SIMD2(-0.000148,-0.000073))+2.61)*70,
            cos(dot(wind,SIMD2(0.000071,-0.000119))+0.83)*215+sin(dot(wind,SIMD2(-0.000131,-0.000083))+2.19)*130
                + cos(dot(wind,SIMD2(0.000059,0.000157))+4.07)*70)
        warp+=SIMD2(2230,-1450)*(lift*lift*cb)
        let p=wind+warp
        let a=weatherAt(p*(1.0/64000)),rot37=rotate(p,0.7986355,0.601815)
        let b=weatherAt(rot37*(0.6180339/64000)+SIMD2(0.31,0.73))
        let cell=sin(dot(p,SIMD2(0.000173,-0.000119))+0.9)*0.55+cos(dot(p,SIMD2(-0.000131,-0.000197))+2.3)*0.45
        let w=SIMD4(unit(a.x*(mix(0.76,1.24,b.x)+cell*0.08)),
                    unit(a.y*mix(0.74,1.28,b.y)),clamp(a.z*mix(0.8,1.2,b.z)+cell*0.07,0.2,1),mix(a.w,b.w,0.24))
        let wave1=sin(dot(x,SIMD2(0.00043,0.00027))+warp.x*0.0022)
        let wave2=cos(dot(x,SIMD2(-0.00033,0.00053))+warp.y*0.0022+1.4)
        let wave3=sin(dot(x,SIMD2(0.00081,-0.00067))+2.7)*0.5
        let baseLift=clamp(clamp((w.w-0.75)*2.8,-1,1)*210+(wave1+wave2+wave3)*0.4*195,-320,320)
        let baseAltitude=style.cloudBase+baseLift
        let raw=(point.y-baseAltitude)/max(450,style.cloudTop-baseAltitude), hNorm=unit(raw)
        let clear=mix(1,smooth(1100,3400,hypot(x.x-hero.x,x.y-hero.y)),heroStrength ?? style.heroClearance)
        let vfr=unit(1-max(style.overcastMix*2.2,style.stormDarkening*2.5))
        let c=weatherAt(rotate(p,0.5299193,-0.8480481)*(2.15/64000)+SIMD2(0.67,0.29))
        let cluster=smooth(0.22,0.78,c.x)
        let breakup=vfr*smooth(0.14,0.42,coverage)*(1-smooth(0.62,0.96,coverage))
        let gain=mix(1,mix(0.32,1.26,cluster),breakup)
        let boost=smooth(0.22,0.76,w.y)*style.stormDarkening*0.58
        let synoptic=unit(w.x*gain*clear+boost+w.y*0.1)
        let fill=style.overcastMix*style.overcastMix*0.5*smooth(0.72,0.98,coverage)
        let covBase=max(mix(synoptic,1,fill),style.imcCoreStrength*0.96)
        let threshold=clamp(1-coverage,0.05,0.9)
        let cov=unit((covBase-threshold)/max(1-threshold,0.1))

        let dome=clamp(mix(w.z,c.z,0.45)*mix(0.64,1.12,cluster)*mix(0.64,1.16,c.y)+0.16,0.38,1)
        let updraft=smooth(0.36,0.87,w.y*0.37+c.y*0.35+(c.w-0.73)*0.9+0.12)
        let stormTop=mix(0.34,0.99,smooth(0.25,1.03,updraft))+(w.z-0.55)*0.39
        let baseTop=mix(mix(w.z,dome,vfr),stormTop,cb)
        let domeShape=mix(0.44,1,sqrt(max(cov,0.0001)))
        let thermal=smooth(0.56,0.89,c.w*0.72+c.y*0.28)
        let localTop=mix(mix(baseTop,baseTop*domeShape*mix(1,mix(0.48,1.13,thermal),breakup),vfr),1,style.imcCoreStrength)
        let localH=raw/max(localTop,0.18),h=unit(localH)

        let sheet=smooth(0.15,0.85,style.overcastMix)
        let shear=hNorm*hNorm*(270+sheet*440+cb*1200)
        let streak=mix(p,SIMD2(dot(p,SIMD2(0.64,-0.43)),dot(p,SIMD2(0.63,0.95))),sheet)
        let scale=mix(1.0/8050,1.0/8700,cb)
        let uvw=SIMD3((streak.x+shear)*scale,point.y*scale*mix(0.84-cb*0.23,1.45,sheet),(streak.y-shear*0.68)*scale)
        let rot=rotate(SIMD2(uvw.x,uvw.z),0.7986355,0.601815)
        let secondary=baseAt(SIMD3(rot.x,uvw.y*0.8,rot.y)*0.6180339+SIMD3(0.37,0.19,0.61))
        let primary=baseAt(uvw+(SIMD3(secondary.y,secondary.z,secondary.w)-SIMD3(repeating:0.44))*SIMD3(0.15,0.115,0.145))
        let q=(primary-SIMD4(0.288,0.442,0.447,0.445))*SIMD4(0.48,0.27,0.2,0.14)
        let convection=q.x+q.y+q.z+q.w+(secondary.x-0.288)*0.29

        let tower=(cov-0.635)*0.87+convection*1.15+0.045-h*h*0.255-smooth(0.72,1.08,localH)*0.66
        let feeder=(cov-0.505)*0.62+convection*0.68+(w.w-0.76)*0.48-smooth(0.099,0.32,hNorm)*0.85-0.095
        let cellHeight=updraft*0.6+cov*0.4
        let anvil=cb*smooth(0.56,0.83,hNorm)*smooth(0.65,1,cellHeight)
        let crest=0.73+w.z*0.21+(c.z-0.52)*0.16
        let stormCrest=cellHeight-0.828-hNorm*0.16+anvil*0.183+convection*0.54
            - smooth(crest-0.102,crest+0.1,hNorm)*0.63-(1-cb)
        let banks=(max(tower,feeder,stormCrest)-(1-clear)*cb*0.77)*1.28
        let inversion=0.405+w.z*0.35+c.z*0.16+(cov-0.68)*0.26+convection*0.526
        let stratus=(inversion-raw)*1.76-(1-smooth(0.25,0.55,cov))*0.32
        let dry=(1-w.y)*0.39+(1-c.y)*0.24
        let scud=raw*2.85-dry+convection*1.43
        let lower=mix(raw*4-0.12+convection*0.43,scud,sheet)
        let upper=(1-raw)*3.5-0.16
        let field=min(upper,lower,mix(banks,stratus,sheet))
        return SIMD4(field+0.5,mix(max(h,hNorm),hNorm,max(sheet,anvil)),hNorm,smooth(-0.089,0.265,field))
    }

    /// Filtered CPU instrumentation from Tailfin, not the visual alpha channel.
    public func flightDensity(at p:SIMD3<Double>,enabled:Bool,style:WeatherStyle,coverage:Double,
                              hero:SIMD2<Double>,heroStrength:Double,moisture:CloudMoisture)->Double {
        guard enabled,p.x.isFinite,p.y.isFinite,p.z.isFinite else {return 0}
        if style.imcCoreStrength>0.85 {return 0.96}
        guard p.y>=style.cloudBase-360,p.y<=style.cloudTop+160 else {return 0}
        let field=sample(p,style:style,coverage:coverage,hero:hero,heroStrength:heroStrength)
        return moisture.instrumentDensity(at:p,field:field,weather:style)
    }

    private func axis(_ t:Double,_ n:Int)->(Int,Int,Double) {
        let f=(t-floor(t))*Double(n)-0.5, i=Int(floor(f))
        return ((i+n)%n,(i+n+1)%n,f-Double(i))
    }
    private func texel(_ bytes:[UInt8],_ i:Int)->SIMD4<Double> {
        SIMD4(Double(bytes[i]),Double(bytes[i+1]),Double(bytes[i+2]),Double(bytes[i+3]))/255
    }
    private func weatherAt(_ p:SIMD2<Double>)->SIMD4<Double> {
        let (x,X,a)=axis(p.x,256),(y,Y,b)=axis(p.y,256)
        func get(_ x:Int,_ y:Int)->SIMD4<Double> { texel(weather,4*(y*256+x)) }
        return mix(mix(get(x,y),get(X,y),a),mix(get(x,Y),get(X,Y),a),b)
    }
    private func baseAt(_ p:SIMD3<Double>)->SIMD4<Double> {
        let n=96,(x,X,a)=axis(p.x,96),(y,Y,b)=axis(p.y,96),(z,Z,c)=axis(p.z,96)
        func get(_ x:Int,_ y:Int,_ z:Int)->SIMD4<Double> { texel(base,4*((z*n+y)*n+x)) }
        func layer(_ z:Int)->SIMD4<Double> { mix(mix(get(x,y,z),get(X,y,z),a),mix(get(x,Y,z),get(X,Y,z),a),b) }
        return mix(layer(z),layer(Z),c)
    }
    private func dot(_ a:SIMD2<Double>,_ b:SIMD2<Double>)->Double { a.x*b.x+a.y*b.y }
    private func rotate(_ v:SIMD2<Double>,_ c:Double,_ s:Double)->SIMD2<Double> { SIMD2(v.x*c-v.y*s,v.x*s+v.y*c) }
    private func mix<T:SIMD>(_ a:T,_ b:T,_ t:Double)->T where T.Scalar==Double { a+(b-a)*t }
    private func mix(_ a:Double,_ b:Double,_ t:Double)->Double { a+(b-a)*t }
    private func clamp(_ x:Double,_ a:Double,_ b:Double)->Double { min(b,max(a,x)) }
    private func unit(_ x:Double)->Double { clamp(x,0,1) }
    private func smooth(_ a:Double,_ b:Double,_ x:Double)->Double { let t=unit((x-a)/(b-a));return t*t*(3-2*t) }
}

/// The browser feeds its smoothed camera probe to visible weather. The
/// aircraft's separate probe still drives dynamics, audio and instruments.
public enum CloudCameraResponse {
    public static func admitsLive(camera:Bool,turrets:Bool,wisps:Bool,hdr:Bool,
                                  originalClouds:Bool,geographic:Bool)->Bool {
        (!wisps || camera) && (!(camera || turrets) || (hdr && originalClouds && geographic))
    }

    public static func sample(camera:Double?,body:Double,original:Bool)->Double? {
        guard original else {return body}
        guard let camera,(0...1).contains(camera) else {return nil}
        return camera
    }
}

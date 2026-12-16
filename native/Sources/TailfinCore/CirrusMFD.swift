// Ported from upstream MIT src/avionics/mfd-renderer.ts.
import Foundation

public enum CirrusMFD {
    public struct Engine:Sendable {
        public let rpmFraction,manifoldIn,manifoldFraction,power,fuelFlow,tit,oilPressure,oilTemp:Double
        public init(rpm:Double,throttle:Double,altFeet:Double) {
            func clamp(_ x:Double,_ lo:Double=0,_ hi:Double=1)->Double {min(hi,max(lo,x))}
            rpmFraction=clamp((rpm-800)/1900)
            manifoldIn=clamp(16.5+throttle*19.2+(altFeet>=20_000 ? 2.1 : 0.6),16,36.5)
            manifoldFraction=clamp((manifoldIn-12)/26)
            power=floor(clamp(throttle*96,28,100)+0.5)
            fuelFlow=10.4+throttle*9.8
            tit=1320+throttle*310+(altFeet>=20_000 ? 55 : 0)
            oilPressure=54+throttle*13
            oilTemp=180+throttle*22
        }
    }

    /// Original heading-up range in the 1024×640 browser instrument, projected to 512×320.
    public struct Map:Sendable {
        public static let scale=102.5/(25*1852.0)
        public static let center=SIMD2<Double>(318,176.04)
        public let position:SIMD2<Double>,heading:Double
        public init(position:SIMD2<Double>,heading:Double) {self.position=position;self.heading=heading}
        public func pixel(world:SIMD2<Double>)->SIMD2<Double> {
            let d=(world-position)*Self.scale,a=heading*(Double.pi/180)
            return Self.center+SIMD2(cos(a)*d.x+sin(a)*d.y,-sin(a)*d.x+cos(a)*d.y)
        }
        public func world(pixel:SIMD2<Double>)->SIMD2<Double> {
            let d=(pixel-Self.center)/Self.scale,a=heading*(Double.pi/180)
            return position+SIMD2(cos(a)*d.x-sin(a)*d.y,sin(a)*d.x+cos(a)*d.y)
        }
    }
}

extension CirrusMFD {
    /// Only paired, committed imagery. Local snapshot alpha can mean classified
    /// water, not opacity. The browser MFD uses opaque satellite RGB under a
    /// 16% navy tint. This samples the admitted grid, not another tile source.
    public struct Satellite: Sendable {
        private let bytes: [UInt8]
        private let side: Int
        private let inverseSpacing: Double
        private let origin: SIMD2<Double>

        public init?(_ snapshot: SurfaceStream.Snapshot) {
            let mesh = snapshot.mesh
            guard snapshot.rgba.count == mesh.count * mesh.count * 4 else { return nil }
            bytes = snapshot.rgba
            side = mesh.count
            inverseSpacing = 1 / mesh.spacing
            origin = mesh.origin
        }

        public func pixel(world: SIMD2<Double>) -> Int? {
            let uv = (world - origin) * inverseSpacing
            let end = Double(side - 1)
            guard uv.x >= 0, uv.y >= 0, uv.x <= end, uv.y <= end else { return nil }
            let x = min(side - 2, Int(uv.x)), y = min(side - 2, Int(uv.y))
            let s = uv.x - Double(x), t = uv.y - Double(y)
            let i = 4 * (y * side + x), j = i + 4 * side
            func channel(_ k: Int, tint: Double) -> Int {
                let a = Double(bytes[i+k]), b = Double(bytes[j+k])
                let top = a + (Double(bytes[i+k+4]) - a) * s
                let bottom = b + (Double(bytes[j+k+4]) - b) * s
                return Int((0.84 * (top + (bottom - top) * t) + 0.16 * tint).rounded())
            }
            return (channel(0, tint: 5) << 16) | (channel(1, tint: 12) << 8) | channel(2, tint: 24)
        }
    }

    /// With an available image, its finite extent is authoritative. Otherwise
    /// use the locally known elevation colors; never stretch an edge or fetch.
    public static func render(_ f:FlightInstruments,map:Map,satellite:Satellite?=nil,radar:CirrusRadar.Image?=nil,navigation:CirrusNavigation.Nav?=nil,route:ScenicRoute?=nil,coordinates:SIMD2<Double>?=nil,elevation:(SIMD2<Double>)->Double?)->[UInt8]? {
        guard [f.rpm,f.throttle,f.altitudeFeet,map.heading,map.position.x,map.position.y]
            .allSatisfy({$0.isFinite && abs($0)<100_000_000}) else {return nil}
        let engine=Engine(rpm:f.rpm,throttle:f.throttle,altFeet:f.altitudeFeet)
        let width=CirrusPFD.width,height=CirrusPFD.height
        var data=[UInt8](repeating:0,count:width*height*4)
        func paint(_ x:Int,_ y:Int,_ rgb:Int) {
            let i=(y*width+x)*4
            data[i]=UInt8(truncatingIfNeeded:rgb>>16);data[i+1]=UInt8(truncatingIfNeeded:rgb>>8)
            data[i+2]=UInt8(truncatingIfNeeded:rgb);data[i+3]=255
        }
        func rect(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ rgb:Int) {
            for px in x..<(x+w) {for py in y..<(y+h){paint(px,py,rgb)}}
        }
        func label(_ t:String,_ x:Int,_ y:Int,_ rgb:Int,scale:Int=1) {
            let ox=max(0,x-(t.count*4*scale-scale)/2)
            for(k,d) in t.enumerated() {for (r,b) in (AirbusReadout.glyphs[d] ?? []).enumerated(){
                for j in 0..<3 where b & (4>>j) != 0 {rect(ox+(k*4+j)*scale,y+r*scale,scale,scale,rgb)}
            }}
        }
        // Cheap numeric typeface, using the original gauge sweep and warning segments.
        func gauge(_ y:Int,_ fraction:Double,_ redline:Double,_ accent:Int,_ text:String) {
            let start=Double.pi*0.82,sweep=Double.pi*1.36
            for py in (y-31)...(y+31) {for px in 31...93 {
                let ax=Double(px-62),ay=Double(py-y),r=hypot(ax,ay)
                var a=atan2(ay,ax)
                if a<start {a+=2*Double.pi}
                let t=(a-start)/sweep
                if r>=25.75,r<=30.25,t>=0,t<=1 {paint(px,py,t>=redline ? 0xef4444 : t>=0.25 ? accent : 0x1e293b)}
            }}
            let theta=start+sweep*fraction
            for r in 5...30 {let x=62+Int((Double(r)*cos(theta)).rounded()),v=y+Int((Double(r)*sin(theta)).rounded());paint(x,v,0xf8fafc)}
            label(text,62,y+6,0xf8fafc,scale:2)
        }
        func bar(_ y:Int,_ frac:Double,_ color:Int,_ title:String,_ value:String) {
            rect(9,y+10,106,5,0x1e293b)
            rect(9,y+10,Int((106*min(1,max(0.04,frac))).rounded()),5,color)
            rect(8+Int((106*min(0.98,max(0.04,frac))).rounded()),y+9,2,7,0xf8fafc)
            label(title,34,y+1,0x94a3b8);label(value,94,y+1,0xf1f5f9)
        }
        func decimal(_ x:Double)->String {String(format:"%.1f",locale:Locale(identifier:"en_US_POSIX"),x)}
        func integer(_ x:Double)->String {String(Int(floor(x+0.5)))}
        rect(0,0,width,height,0x060a11);rect(0,0,width,26,0x070c14)
        rect(0,26,124,278,0x090f1a)
        gauge(64,engine.rpmFraction,0.88,0x28c76f,integer(f.rpm))
        gauge(124,engine.manifoldFraction,0.92,0x38bdf8,decimal(engine.manifoldIn))
        label("RPM",62,38,0x94a3b8);label("MAN IN",62,98,0x94a3b8)
        rect(9,153,106,18,0x0d1626);label("PWR",29,159,0x94a3b8);label(integer(engine.power),96,159,0x38bdf8)
        bar(178,(engine.fuelFlow-6)/16,0x28c76f,"FFLOW",decimal(engine.fuelFlow))
        bar(202,(engine.tit-1100)/650,0xf59e0b,"TIT",integer(engine.tit))
        bar(226,(engine.oilPressure-20)/70,0x28c76f,"OIL PSI",integer(engine.oilPressure))
        bar(250,(engine.oilTemp-120)/120,0x28c76f,"OIL F",integer(engine.oilTemp))
        // The browser's 42/42 is a placeholder, not a native fuel model: don't claim measured fuel.
        var available=false
        for y in 27..<303 {for x in 125..<511 {
            let d=SIMD2(Double(x),Double(y))-Map.center
            if abs(hypot(d.x,d.y)-102.5)<0.55 {paint(x,y,0x8c9bb5);continue}
            let point=map.world(pixel:SIMD2(Double(x),Double(y)))
            if let satellite {
                paint(x,y,satellite.pixel(world:point) ?? 0x071d3a)
            } else if let h=elevation(point),h.isFinite {
                available=true
                let n=Int(min(115,max(0,h*0.022)))
                paint(x,y,h<0 ? 0x0d3057 : ((34+n)<<16)|((75+n)<<8)|(39+n))
            } else {paint(x,y,0x071d3a)}
            if let sample=radar?.at(world:point) {
                let i=(y*width+x)*4,w=Double(sample.w)/255
                for k in 0..<3 {data[i+k]=UInt8((Double(data[i+k])*(1-w)+Double(sample[k])*w).rounded())}
            }
        }}
        if let route=CirrusMapRoute(route:route,map:map) {
            for (i,a) in route.fixes.enumerated() {
                let b=route.fixes[(i+1)%route.fixes.count]
                if let (p,q)=CirrusMapRoute.clip(from:a.point,to:b.point) {
                    let delta=q-p,steps=max(1,Int(hypot(delta.x,delta.y).rounded(.up)))
                    for step in 0...steps {
                        let v=p+delta*(Double(step)/Double(steps))
                        let x=min(510,max(125,Int(v.x.rounded()))),y=min(302,max(27,Int(v.y.rounded())))
                        paint(x,y,0xe879f9)
                    }
                }
                let x=Int(a.point.x.rounded()),y=Int(a.point.y.rounded())
                guard (129...505).contains(x),(31...298).contains(y) else {continue}
                for j in -4...4 {let edge=4-abs(j);rect(x-edge,y+j,edge*2+1,1,a.active ? 0xf0abfc : 0xe879f9)}
                if x<479,y>35,y<295 {label(a.label,x+21,y-2,a.active ? 0xf5d0fe : 0xf8fafc)}
            }
        }
        label(satellite != nil ? "SAT MAP" : available ? "TOPO MAP" : "NO MAP",318,12,0xeef5ff)
        if let nav=navigation {
            let bearing=Int(floor(nav.bearing+0.5))%360
            label((nav.isGPS ? "DTK " : "HDG ")+String(format:"%03d",bearing==0 ? 360 : bearing),36,10,0xe879f9)
            label(nav.distanceNM.map { "DIS "+decimal($0)+" NM" } ?? "DIS - NM",105,10,0x7dd3fc)
            label("GS "+integer(f.tasKnots)+" KT",188,10,0x28c76f)
        }
        label("25 NM",220,174,0xf0f6ff)
        rect(315,174,7,2,0xf8fafc);rect(318,171,1,8,0xf8fafc)
        if let coordinates,abs(coordinates.x)<=90,abs(coordinates.y)<=180 {
            rect(131,284,198,14,0x070c14)
            let lat=String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),abs(coordinates.x))
            let lon=String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),abs(coordinates.y))
            let alt=floor(f.altitudeFeet/100+0.5)*100,vsi=floor(f.verticalFeetPerMinute/50+0.5)*50
            let altTag=alt>=18_000 ? "FL"+integer(alt/100) : integer(alt)+"FT"
            let ns=coordinates.x>=0 ? "N" : "S",ew=coordinates.y>=0 ? "E" : "W"
            let sign=vsi>=0 ? "+" : ""
            label("POS \(lat)\(ns) \(lon)\(ew) \(altTag) VSI \(sign)\(integer(vsi))",230,289,0x7dd3fc)
        }
        CirrusNavigation.softkeys(CirrusNavigation.mfdKeys,rect:rect,label:{label($0,$1,$2,$3)})
        return data
    }
}

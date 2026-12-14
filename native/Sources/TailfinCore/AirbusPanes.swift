// Native raster drawing of the MIT Tailfin widebody-displays layout. No invented route data.
import Foundation

public struct AirbusPanes: Sendable {
    public static let width=2560,height=768
    public static let layout=["ND","PFD","ENGINE","PFD","ND"]
    public struct Frame:Sendable {
        public var flight:FlightInstruments,selectedMeters:Double,autopilot:Bool
        public var location:String?,tag:String?,waypoint:String?,coordinates:SIMD2<Double>?,altMode:String?
        public init(flight:FlightInstruments,selectedMeters:Double,autopilot:Bool,location:String?=nil,
                    tag:String?=nil,waypoint:String?=nil,coordinates:SIMD2<Double>?=nil,altMode:String?=nil) {
            self.flight=flight;self.selectedMeters=selectedMeters;self.autopilot=autopilot
            self.location=location;self.tag=tag;self.waypoint=waypoint;self.coordinates=coordinates;self.altMode=altMode
        }
    }
    private var stamp = -1.0, roll=Double.nan,pitch=Double.nan
    private var bytes:[UInt8]?
    public init() {}
    public static func gain(sun:Double)->Double {
        let t=min(1,max(0,(sun+5)/24))
        return 0.46+0.75*t*t*(3-2*t)
    }

    public mutating func update(elapsed:Double,_ frame:Frame)->[UInt8]? {
        let f=frame.flight
        guard [f.pitchDegrees,f.rollDegrees,f.headingDegrees,f.tasKnots,f.indicatedKnots,f.altitudeFeet,
               f.verticalFeetPerMinute,f.throttle,f.airTemperatureCelsius,f.flaps,frame.selectedMeters,elapsed]
            .allSatisfy({$0.isFinite && abs($0)<1_000_000}) else {return nil}
        let full=stamp<0 || elapsed<=stamp || elapsed-stamp>=0.065
        let attitude=roll != f.rollDegrees || pitch != f.pitchDegrees
        roll=f.rollDegrees;pitch=f.pitchDegrees
        guard full || attitude else {return nil}
        var canvas=Canvas(bytes:bytes ?? [UInt8](repeating:255,count:Self.width*Self.height*4))
        bytes=nil
        if full {
            stamp=elapsed
            canvas.nd(frame,x:0);canvas.engine(frame,x:1024);canvas.nd(frame,x:2048)
            canvas.rect(0,384,2560,384,0x040810)
            canvas.route(frame)
        }
        canvas.pfd(frame,x:512);canvas.pfd(frame,x:1536)
        bytes=canvas.bytes
        return bytes
    }
    private struct Canvas {
        var bytes:[UInt8]
        let white=0xecf2fd,green=0x62ea8b,cyan=0x51ceef
        func n(_ x:Double,_ digits:Int=3)->String {
            let s=String(Int(floor(x+0.5)))
            return String(repeating:"0",count:max(0,digits-s.count))+s
        }
        mutating func rect(_ x:Int,_ y:Int,_ width:Int,_ height:Int,_ ink:Int) {
            let l=max(0,x),r=min(2560,x+width),t=max(0,y),b=min(768,y+height)
            guard l<r,t<b else {return}
            let red=UInt8(truncatingIfNeeded:ink>>16),gr=UInt8(truncatingIfNeeded:ink>>8),bl=UInt8(truncatingIfNeeded:ink)
            for j in t..<b {for i in l..<r {
                let p=(j*2560+i)*4
                bytes[p]=red;bytes[p+1]=gr;bytes[p+2]=bl
            }}
        }
        mutating func line(_ a:SIMD2<Double>,_ b:SIMD2<Double>,_ ink:Int,_ size:Int=1) {
            let delta=b-a
            let count=max(1,min(2048,Int(max(abs(delta.x),abs(delta.y)).rounded())))
            for i in 0...count {
                let p=a+delta*(Double(i)/Double(count))
                rect(Int(p.x.rounded()),Int(p.y.rounded()),size,size,ink)
            }
        }
        mutating func arc(_ x:Double,_ y:Double,_ radius:Double,_ start:Double,_ end:Double,
                          _ color:Int,_ width:Int=1,dashed:Bool=false) {
            let steps=max(2,Int(radius*(end-start)))
            for i in 0...steps where !dashed || i%13<5 {
                let a=start+(end-start)*Double(i)/Double(steps)
                rect(Int((x+cos(a)*radius).rounded()),Int((y+sin(a)*radius).rounded()),width,width,color)
            }
        }
        mutating func label(_ text:String,_ x:Int,_ y:Int,_ ink:Int,_ scale:Int=2,left:Bool=false) {
            let chars=Array(text.uppercased().prefix(60)),x0=left ? x : x-(4*chars.count*scale-scale)/2
            for (i,c) in chars.enumerated() {for (j,row) in (AirbusReadout.glyphs[c] ?? []).enumerated() {
                for k in 0..<3 where row & (4>>k) != 0 {rect(x0+(i*4+k)*scale,y-2*scale+j*scale,scale,scale,ink)}
            }}
        }
        mutating func pfd(_ frame:Frame,x:Int) {
            let f=frame.flight,center=SIMD2(Double(x+237),193)
            let sy=419*384.0/(302*512.0),angle = -f.rollDegrees*Double.pi/180
            let u=cos(angle),v=sin(angle),shift=f.pitchDegrees*4.3
            rect(x,0,512,384,0x040810)
            rect(x+8,6,496,43,0x10171d)
            for k in 1..<5 {rect(x+8+99*k,6,1,41,0x758894)}
            label("SPEED",x+56,18,green);label(frame.altMode ?? "-",x+155,18,green)
            label("HDG",x+253,18,green);label("ALT",x+155,36,cyan);label("NAV",x+253,36,cyan)
            label("1 FD 2",x+355,20,white);label(frame.autopilot ? "AP 1" : "FD",x+450,17,white)
            label(frame.autopilot ? "A/THR" : "MAN",x+450,36,white)
            let attitudeShade=(0...394).map { row -> Int in
                let d=min(1,max(0,(Double(row)-30)/275))
                let stops:[(Double,Int)]=[(0,0x085ea1),(0.545,0x2996e3),(0.546,0x996136),(1,0x593a2e)]
                let i=d<0.545 ? 0 : d<0.546 ? 1 : 2
                let (a,v)=stops[i],(b,w)=stops[i+1],t=(d-a)/(b-a)
                var color=0
                for ch in [16,8,0] {
                    let lo=Double((v>>ch)&255),hi=Double((w>>ch)&255)
                    color |= Int((lo*(1-t)+hi*t).rounded())<<ch
                }
                return color
            }
            for py in 54..<332 {for px in 112..<363 {
                let q=Double(px-237),r=Double(py-193)/sy
                if q*q+r*r>=124*124 {continue}
                let a=q*u+r*v,b=(-q*v+r*u)-shift
                var ink=attitudeShade[Int(min(394,max(0,floor(b+180))))]
                let tick=Int((b/10.75).rounded())
                if tick==0 && abs(b)<1.2 {ink=white}
                if (1...8).contains(abs(tick)),abs(b-Double(tick)*10.75)<1,
                   abs(a)<(tick%4==0 ? 39 : tick%2==0 ? 18 : 9) {ink=white}
                rect(x+px,py,1,1,ink)
            }}
            for k in -6...6 {
                let a=Double(k)*Double.pi/18,d=SIMD2(sin(a),-cos(a))*SIMD2(1,sy)
                line(center+d*124,center+d*Double(k%3==0 ? 139 : 132),white,2)
            }
            for sign in [-1,1] {
                line(center+SIMD2(Double(sign*99),-sy),center+SIMD2(Double(sign*32),-sy),0xffdc45,5)
                line(center+SIMD2(Double(sign*32),-sy),center+SIMD2(Double(sign*32),13*sy),0xffdc45,5)
            }
            if frame.autopilot {line(center-SIMD2(56,0),center+SIMD2(56,0),green,2);line(center-SIMD2(0,60),center+SIMD2(0,56),green,2)}
            for (p,value,step,divisor) in [(63,f.indicatedKnots,10.0,1.0),(409,f.altitudeFeet,100.0,100.0)] {
                let cx=x+p
                rect(cx-41,73,82,239,0x424d57)
                for i in -7...7 {
                    let k=Int(floor(value/step+0.5))+i,y=Int((193-(Double(k)*step-value)/step*19).rounded())
                    if (81...303).contains(y) {
                        rect(cx-40,y,9,1,white)
                        if k%2==0 {label(n(Double(k)*step/divisor,0),cx+3,y,white)}
                    }
                }
                rect(cx-43,175,86,36,0xe2cb54);rect(cx-42,176,84,34,0x03101c)
                label(n(value),cx,194,green,3)
            }
            label(n(f.tasKnots),x+66,61,cyan)
            label("FL"+n(frame.selectedMeters/30.48),x+409,61,cyan)
            label("."+n(f.tasKnots/573*1000),x+69,344,green)
            label("STD",x+412,342,cyan)
            line(SIMD2(Double(x+486),89),SIMD2(Double(x+486),299),0x657280,8)
            line(SIMD2(Double(x+498),193),SIMD2(Double(x+473),193-f.verticalFeetPerMinute*0.035),green,2)
            for k in -3...3 {let hdg=(Int(floor(f.headingDegrees/10+0.5))*10+k*10+360)%360;label(n(Double(hdg)),x+237+k*36,354,white)}
            label(n(f.headingDegrees),x+237,332,cyan)
        }
        mutating func nd(_ frame:Frame,x:Int) {
            let f=frame.flight,c=SIMD2(Double(x+253),286)
            rect(x,0,512,384,0x040810)
            // The upstream display derives its speed label from TAS (no separate invented groundspeed).
            label("GS "+n(f.tasKnots)+" TAS "+n(f.tasKnots),x+15,25,green,left:true)
            label("HDG "+n(f.headingDegrees),x+253,39,cyan)
            if let name=frame.location {label(String(name.prefix(18)),x+412,25,green,1)}
            for k in 1...4 {
                arc(c.x,c.y,Double(54*k),.pi*1.02,.pi*1.98,k==4 ? white : 0x9daab7,2,dashed:k != 4)
                label(n(Double(20*k),0),x+253+46*k,286-29*k,cyan,1)
            }
            for i in (Int(floor(f.headingDegrees/5))-14)..<(Int(ceil(f.headingDegrees/5))+14) {
                let a=(Double(i*5)-f.headingDegrees)*Double.pi/180,d=SIMD2(sin(a),-cos(a))
                line(c+d*216,c+d*Double(i%2==0 ? 230 : 222),white)
                if i%2==0 {let p=c+d*243
                    if p.x>Double(x+12),p.x<Double(x+500) {label(n(Double(((i*5+360)%360)/10),2),Int(p.x),Int(p.y),white,1)}
                }
            }
            line(c-SIMD2(0,31),c+SIMD2(0,23),0xffdf58,3)
            line(c-SIMD2(24,0),c+SIMD2(24,0),0xffdf58,3)
            line(c+SIMD2(-10,18),c+SIMD2(10,18),0xffdf58,2)
            label("80 NM",x+470,365,cyan)
            if let coords=frame.coordinates,abs(coords.x)<=90,abs(coords.y)<=180 {
                let lat=String(format:"%.3f",locale:Locale(identifier:"en_US_POSIX"),abs(coords.x))+(coords.x>=0 ? "N":"S")
                let lon=String(format:"%.3f",locale:Locale(identifier:"en_US_POSIX"),abs(coords.y))+(coords.y>=0 ? "E":"W")
                label(lat+"  "+lon,x+253,357,green)
            }
        }
        mutating func engine(_ frame:Frame,x:Int) {
            let f=frame.flight
            rect(x,0,512,384,0x040810)
            label("ENGINE",x+80,22,white);label("TAT "+n(f.airTemperatureCelsius+16,0)+" C",x+345,22,green)
            label("CLB",x+454,22,cyan)
            for (row,labelName,raw,maxValue) in [(0,"N1",28+64*f.throttle,105.0),(1,"EGT",354+472*f.throttle,985.0)] {
                let y=116+112*row
                label(labelName,x+256,y-38,white);label(row==0 ? "%" : "C",x+256,y-14,cyan)
                for side in 0..<2 {
                    let cx=x+119+side*272,value=raw*(1+Double(side)*0.0014)
                    arc(Double(cx),Double(y),69,.pi,.pi*2,white,3)
                    arc(Double(cx),Double(y),69,.pi*1.94,.pi*2,0xfe4723,5)
                    for k in 0...10 {
                        let a=Double(k)*Double.pi/10,d=SIMD2(-cos(a),-sin(a)),c=SIMD2(Double(cx),Double(y))
                        line(c+d*68,c+d*62,white)
                    }
                    let a=Double.pi*value/maxValue,c=SIMD2(Double(cx),Double(y))
                    line(c,c-SIMD2(cos(a),sin(a))*67,green,3)
                    let val=row==0 ? String(format:"%.1f",locale:Locale(identifier:"en_US_POSIX"),value) : n(value,0)
                    label(val,cx,y+13,green,3)
                }
            }
            label("N2 %",x+256,273,cyan);label("FF KG/H",x+256,302,cyan)
            for i in 0..<2 {
                label(String(format:"%.1f",locale:Locale(identifier:"en_US_POSIX"),64+f.throttle*30+Double(i)*0.2),x+120+i*270,273,green)
                label(n(950+f.throttle*2410+Double(i)*15),x+120+i*270,302,green)
            }
            rect(x+12,324,488,1,0x7a8993)
            label("S / F",x+82,352,white);label(f.flaps>0.66 ? "FULL" : f.flaps>0.2 ? "1 + F" : "CLEAN",x+167,352,green)
            label(frame.altMode=="ALT" ? "CRUISE" : "FLIGHT",x+410,352,green)
        }
        mutating func route(_ frame:Frame) {
            let f=frame.flight
            label("F-PLN FROM "+(frame.tag ?? "-"),22,415,cyan,left:true)
            rect(15,444,476,1,white)
            label("WAYPOINT          TRK     SPD     ALT",19,468,white,left:true)
            if let name=frame.location {label(String(name.prefix(15)),23,504,green,left:true)}
            label(n(f.headingDegrees)+"     "+n(f.tasKnots)+"    FL"+n(f.altitudeFeet/100),261,504,green,left:true)
            if let waypoint=frame.waypoint {label(String(waypoint.prefix(21)),22,554,green,left:true)}
            label(frame.coordinates != nil ? "GPS PRIMARY" : "GPS UNAVAILABLE",251,643,green)
            label("< RETURN",17,725,cyan,left:true);label("DIRECT TO >",448,725,0xf08bf7)
        }
    }
}

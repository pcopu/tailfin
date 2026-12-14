// Portable raster pass for the source Cirrus primary flight display. Built-in small digits
// replace the browser's system typeface; maps/terrain, alerts and nav overlays are separate.
import Foundation

public enum CirrusPFD {
    public static let width=512,height=320
    public struct Input:Sendable {
        public let indicated,trueSpeed,altitude,vertical,roll,pitch,heading,barometer:Double
        public let stall,ocean:Bool
        public init(_ f:FlightInstruments,ocean:Bool) {
            (indicated,trueSpeed,altitude,vertical,roll,pitch,heading,barometer) =
                (f.indicatedKnots,f.tasKnots,f.altitudeFeet,f.verticalFeetPerMinute,
                 f.rollDegrees,f.pitchDegrees,f.headingDegrees,f.barometerInHg)
            stall=f.stallWarning;self.ocean=ocean
        }
    }
    static let digits:[Character:[UInt8]]=[
        "0":[7,5,5,5,7],"1":[2,6,2,2,7],"2":[7,1,7,4,7],"3":[7,1,7,1,7],"4":[5,5,7,1,1],
        "5":[7,4,7,1,7],"6":[7,4,7,5,7],"7":[7,1,1,1,1],"8":[7,5,7,5,7],"9":[7,5,7,1,7],
        "-":[0,0,7,0,0],".":[0,0,0,0,2],"I":[7,2,2,2,7],"A":[2,5,7,5,5],"S":[7,4,7,1,7],
        "T":[7,2,2,2,2],"K":[5,6,4,6,5],"D":[6,5,5,5,6],"F":[7,4,6,4,4],"L":[4,4,4,4,7],"M":[5,7,7,5,5],
        "N":[5,7,7,7,5],"O":[7,5,5,5,7],"P":[7,5,7,4,4],"R":[6,5,6,5,5],"W":[5,5,7,7,5]]
    public static func render(_ f:Input,vision:CirrusTerrainVision.Image?=nil,display:CirrusNavigation.Display?=nil,com:CirrusComPosition.Com?=nil,coordinates:SIMD2<Double>?=nil)->[UInt8]? {
        guard [f.indicated,f.trueSpeed,f.altitude,f.vertical,f.roll,f.pitch,f.heading,f.barometer]
            .allSatisfy({$0.isFinite && abs($0)<1_000_000}) else {return nil}
        typealias RGB=SIMD3<Double>
        func rgb(_ n:Int)->RGB {RGB(Double(n>>16),Double((n>>8)&255),Double(n&255))}
        func gradient(_ y:Double,_ start:Double,_ middle:Double,_ end:Double,_ a:Int,_ b:Int,_ c:Int)->RGB {
            let lower=y<middle
            let t=min(1,max(0,lower ? (y-start)/(middle-start) : (y-middle)/(end-middle)))
            return rgb(lower ? a : b)*(1-t)+rgb(lower ? b : c)*t
        }
        func hex(_ c:RGB)->Int {(Int(c.x.rounded())<<16)|(Int(c.y.rounded())<<8)|Int(c.z.rounded())}
        var rgba=[UInt8](repeating:0,count:width*height*4)
        func pixel(_ x:Int,_ y:Int,_ c:Int) {
            guard x>=0,y>=0,x<width,y<height else {return}
            let i=(y*width+x)*4
            rgba[i]=UInt8(truncatingIfNeeded:c>>16);rgba[i+1]=UInt8(truncatingIfNeeded:c>>8)
            rgba[i+2]=UInt8(truncatingIfNeeded:c);rgba[i+3]=255
        }
        func rect(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:Int) {
            guard max(x,0)<min(x+w,width),max(y,0)<min(y+h,height) else {return}
            for row in max(0,y)..<min(height,y+h) {for column in max(0,x)..<min(width,x+w){pixel(column,row,c)}}
        }
        func label(_ t:String,_ center:Int,_ y:Int,_ size:Int,_ color:Int) {
            let origin=center-(t.count*4*size-size)/2
            for (k,d) in t.enumerated() {for (r,b) in (AirbusReadout.glyphs[d] ?? []).enumerated() {
                for j in 0..<3 where b & (4>>j) != 0 {rect(origin+(k*4+j)*size,y+r*size,size,size,color)}
            }}
        }
        func rounded(_ x:Double)->String {String(Int(floor(x+0.5)))}
        rect(0,0,width,height,0x070c14)
        let h=CirrusAvionics.horizon(roll:f.roll,pitch:f.pitch)
        let c=cos(h.rotation),s=sin(h.rotation)
        for y in 27..<304 {for x in 0..<width {
            let sx=Double(x*2+1)-512,sy=(Double(y*2+1)-266)/h.scaleY
            let u=c*sx+s*sy,v = -s*sx+c*sy-h.pitchOffset
            let shade:RGB
            if v<0 {
                shade=f.altitude>=18000 ? gradient(v,-520,-234,0,0x041d4a,0x0f4a99,0x4c94d8)
                    : gradient(v,-520,-234,0,0x083066,0x1962b8,0x58a3e0)
            } else {
                shade=f.ocean ? gradient(v,0,208,520,0x1e4b73,0x133454,0x091b30)
                    : gradient(v,0,182,520,0x724c28,0x523418,0x2b190b)
            }
            var ink=hex(shade)
            if let terrain=vision?.sample(displayX:u,displayY:v) {
                let w=Double(terrain.w)/255
                ink=hex(shade*(1-w)+RGB(Double(terrain.x),Double(terrain.y),Double(terrain.z))*w)
            }
            let tick=Int((v/46).rounded())
            if tick==0,abs(v)<1.3 {ink=0xedf5ff}
            else if (1...4).contains(abs(tick)),abs(v-Double(tick)*46)<1.2,
                    abs(u)<(tick%2==0 ? 74 : 38) {ink=0xedf5ff}
            pixel(x,y,ink)
        }}
        rect(190,132,19,4,0xffd426);rect(303,132,19,4,0xffd426)
        for i in 0...16 {
            rect(256-i,133+i/3,2,2,0xffd426);rect(256+i,133+i/3,2,2,0xffd426)
        }
        // Speed and pressure-altitude tapes, with the upstream band thresholds and 0.5x projection.
        for (x,w,value,step,per,speed) in [(12,74,f.indicated,10,2.7,true),(398,78,f.altitude,100,0.20,false)] {
            rect(x,41,w,191,0x111b29)
            if speed {
                for (low,high,color,lane) in [(0,62,0xd93838,5),(62,178,0x28c76f,4),(178,204,0xf5c33b,4),(204,260,0xe53935,5),(56,110,0xeef5ff,2)] {
                    let top=max(41,Int((136.5-(Double(high)-value)*per).rounded()))
                    let bottom=min(232,Int((136.5-(Double(low)-value)*per).rounded()))
                    if top<bottom {rect(x+w-5,top,lane,bottom-top,color)}
                }
            }
            let start=Int(floor(value/Double(step)))*step
            for i in -7...7 {
                let n=start+i*step,y=Int((136.5-(Double(n)-value)*per).rounded())
                if y<45 || y>=226 || (speed && n<20) {continue}
                let major=n%(2*step)==0
                rect(speed ? x+w-(major ? 12 : 9) : x,y,major ? 8 : 5,1,0xe8f1ff)
                if major,n>=0 {label(String(n),x+w/2,y-2,1,0xe8f1ff)}
            }
            rect(x+2,124,w-4,25,0xeef5ff);rect(x+3,125,w-6,23,0x050910)
            label(rounded(value),x+w/2,129,3,speed && f.stall ? 0xff4d4f : 0xf2f7ff)
        }
        label("IAS KT",49,31,1,0x94a3b8)
        rect(12,234,74,17,0x070c14);label("TAS "+rounded(f.trueSpeed),49,240,1,0xf0f6ff)
        rect(398,234,78,17,0x070c14)
        label("STD "+String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),f.barometer),437,240,1,0x38bdf8)
        rect(479,55,23,163,0x111b29)
        for i in -2...2 {rect(479,137-i*38,5,1,0xd4e2f5);if i != 0 {label(String(abs(i)),492,135-i*38,1,0xd4e2f5)}}
        let vsi=137-Int((min(1,max(-1,f.vertical/2000))*76.5).rounded())
        rect(480,vsi-1,8,3,0xf472b6)
        if let display {
            let center=SIMD2(256.0,248.0)
            func line(_ a:SIMD2<Double>,_ b:SIMD2<Double>,_ ink:Int) {
                let d=b-a,n=max(1,Int(ceil(hypot(d.x,d.y))))
                for i in 0...n {let p=a+d*(Double(i)/Double(n));pixel(Int(p.x.rounded()),Int(p.y.rounded()),ink)}
            }
            for y in 196...300 {for x in 204...308 {
                let r=hypot(Double(x)-center.x,Double(y)-center.y)
                if r<=52 {pixel(x,y,r>=51 ? 0x8da4c4 : 0x070c16)}
            }}
            for angle in stride(from:0,to:360,by:10) {
                let major=angle%30==0
                let ray=Double(angle)-f.heading
                let a=CirrusNavigation.point(degrees:ray,radius:major ? 45 : 48)
                let b=CirrusNavigation.point(degrees:ray,radius:51)
                line(center+a,center+b,0xdce8f8)
                if major {
                    let p=center+CirrusNavigation.point(degrees:ray,radius:38.5)
                    let t=[0:"N",90:"E",180:"S",270:"W"][angle] ?? String(angle/10)
                    label(t,Int(p.x.rounded()),Int(p.y.rounded())-2,1,0xedf5ff)
                }
            }
            let arrow=display.nav.bearing-f.heading
            let spin=CirrusNavigation.point(degrees:arrow,radius:1)
            let right=SIMD2(-spin.y,spin.x)
            for (a,b) in [(44.0,23.0),(-23,-43),(17,-17)] {line(center+spin*a,center+spin*b,0xe879f9)}
            for j in 0..<9 {let axis=center+spin*Double(46-j),w=Double(j)*0.5
                line(axis-right*w,axis+right*w,0xe879f9)
            }
            rect(255,239,3,18,0xf0f6ff);rect(247,248,19,2,0xf0f6ff);rect(251,256,11,2,0xf0f6ff)
            rect(234,184,44,15,0xedf5ff);rect(235,185,42,13,0x050910)
            let wrapped=(Int(floor(f.heading+0.5))%360+360)%360,h=wrapped==0 ? 360 : wrapped
            label(String(format:"%03d",h),256,187,2,0xf2f7ff)
            rect(0,0,512,27,0x070c14);rect(0,26,512,1,0x43596f)
            label(display.nav.isGPS ? "NAV1 "+display.nav.name : "HDG "+String(format:"%03d",h),
                  58,7,1,0x38bdf8)
            let detail=display.nav.distanceNM.map { " DIS "+String(format:"%.1f",locale:Locale(identifier:"en_US_POSIX"),$0)+" NM" } ?? ""
            label(display.nav.name+detail+" GS "+rounded(f.trueSpeed)+" KT",256,7,1,0xe879f9)
            label(display.autopilot ? "AP "+display.altitudeTag+" "+display.target+" "+(display.nav.isGPS ? "GPS" : "HDG")+" YD" :
                  "MANUAL SEL "+display.target,256,18,1,display.autopilot ? (display.altitudeTag=="MSA" ? 0xfbbf24 : 0x28c76f) : 0xdbe4ed)
            label("OAT "+rounded(display.t.airTemperatureCelsius)+" C",458,7,1,0xcbd5e1)
            rect(12,257,103,41,0x070c14);rect(398,257,104,41,0x070c14)
            for (i,t) in ["OAT "+rounded(display.t.airTemperatureCelsius)+" C",
                          "LOAD "+String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),display.t.load)+" G",
                          "FLAPS "+rounded(display.t.flaps*100)+"%"].enumerated() {label(t,64,265+i*12,1,0x7dd3fc)}
            for (i,t) in [display.knownGround ? "AGL "+rounded(display.t.heightFeet)+" FT" : "AGL -",
                          display.nav.isGPS ? "WPT "+display.nav.name : "AREA "+display.nav.name,
                          "WX "+display.weather].enumerated() {label(t,450,265+i*12,1,0x7dd3fc)}
            if let alert=display.alert {
                let x=alert == .stall ? 201 : alert == .terrain ? 193 : 187
                let y=alert == .imc ? 33 : 34, h=alert == .imc ? 15 : 20
                rect(x,y,512-2*x,h,alert == .stall ? 0xdc2626 : display.flash ? 0xd97706 : 0xb45309)
                label(alert.rawValue,256,y+(h-10)/2,2,alert == .stall ? 0xffffff : 0x090d16)
            }
        }
        if let com {
            let w=min(1,max(0,com.opacity))
            let color=hex(rgb(com.color)*w+rgb(0x070c14)*(1-w))
            label(com.text,57,18,1,color)
            if com.indicator {rect(4,18,2,2,0x28c76f)}
        }
        if let position=CirrusComPosition.position(coordinates) {label(position,464,18,1,0x7dd3fc)}
        CirrusNavigation.softkeys(CirrusNavigation.pfdKeys,rect:rect,label:{label($0,$1,$2,1,$3)})
        return rgba
    }
}

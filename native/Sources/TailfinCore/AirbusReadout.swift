// Flight control readout from MIT Tailfin src/avionics/widebody-displays.ts.
import Foundation

public struct AirbusReadout: Sendable {
    public static let width=512,height=50
    private var stamp = -1.0
    public init() {}
    public mutating func shouldRefresh(_ elapsed:Double)->Bool {
        let full=stamp<0 || elapsed<=stamp || elapsed-stamp>=0.065
        if full {stamp=elapsed}
        return full
    }
    public static func gain(sun:Double)->Double {
        let t=min(1,max(0,(sun+5)/24))
        return 0.6+0.76*t*t*(3-2*t)
    }
    public static func values(heading:Double,ias:Double,selectedMeters:Double,verticalFeet:Double)->[String]? {
        guard [heading,ias,selectedMeters,verticalFeet].allSatisfy({$0.isFinite && abs($0)<1_000_000}) else {return nil}
        func padded(_ x:Double,_ length:Int)->String {
            let raw=String(Int(floor(x+0.5)))
            return String(repeating:"0",count:max(0,length-raw.count))+raw
        }
        return ["STD",padded(heading,3),padded(ias,3),padded(selectedMeters/0.3048,5),
                padded(floor(verticalFeet/100+0.5)*100,0),"STD"]
    }
    static let glyphs=CirrusPFD.digits.merging([
            "B":[6,5,6,5,6],"C":[7,4,4,4,7],"E":[7,4,6,4,7],"G":[7,4,5,5,7],"H":[5,5,7,5,5],
            "U":[5,5,5,5,7],"V":[5,5,5,5,2],"X":[5,5,2,5,5],"Y":[5,5,2,2,2],"J":[3,1,1,5,7],"Q":[7,5,5,7,1],"Z":[7,1,2,4,7],":":[0,2,0,2,0],"%":[5,1,2,4,5],"°":[2,5,2,0,0],"+":[0,2,7,2,0],"/":[1,1,2,4,4]
        ]) { a,_ in a }
    public static func render(values:[String],autopilot:Bool)->[UInt8]? {
        guard values.count==6,values.allSatisfy({$0.count<=10}) else {return nil}
        var pixels=[UInt8](repeating:255,count:width*height*4)
        func rect(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ color:Int) {
            for row in max(0,y)..<min(y+h,height) {for col in max(0,x)..<min(x+w,width) {
                let j=(row*width+col)*4
                pixels[j]=UInt8(truncatingIfNeeded:color>>16);pixels[j+1]=UInt8(truncatingIfNeeded:color>>8)
                pixels[j+2]=UInt8(truncatingIfNeeded:color)
            }}
        }
        func label(_ s:String,_ x:Int,_ y:Int,_ scale:Int,_ c:Int) {
            let left=x-(4*s.count*scale-scale)/2
            for (k,letter) in s.enumerated() {for (row,bits) in (glyphs[letter] ?? []).enumerated() {
                for j in 0..<3 where bits & (4>>j) != 0 {rect(left+(k*4+j)*scale,y+row*scale,scale,scale,c)}
            }}
        }
        rect(0,0,width,height,0x303944)
        for (i,x) in [160,454,748,1238,1596,1883].enumerated() {
            let center=x/4
            rect((x-95)/4,19/4,190/4,63/4,0x0b1015)
            label(values[i],center,8,2,0xf5ebc4)
            label(["BARO","HDG","SPD","ALT","V / S","BARO"][i],center,24,1,0xecf2fd)
        }
        label(autopilot ? "AP 1" : "FD",253,9,2,0x62ea8b)
        for (i,name) in ["CSTR","WPT","VOR.D","NDB","ARPT","LOC","A/THR","EXPED","APPR","CSTR","WPT","VOR.D","NDB","ARPT"].enumerated() {
            label(name,(72+i*146)/4,42,1,0xecf2fd)
        }
        return pixels
    }
}

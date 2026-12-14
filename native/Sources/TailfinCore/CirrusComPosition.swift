// Original COM1 annunciation and coordinates from MIT Tailfin pfd-overlays/global-geocoder.
import Foundation

public enum CirrusComPosition {
    public struct Com:Sendable {
        public let text:String,color:Int,opacity:Double,indicator:Bool
    }
    public static func com(station:CabinRadio.Station,phase:CabinRadio.Phase,elapsed:Double)->Com {
        let meta=station.metadata
        let prefix="COM1 "+meta.frequency+" "
        if station == .off || phase == .off {
            return .init(text:prefix+"STBY",color:0x64748b,opacity:1,indicator:false)
        }
        switch phase {
        case .connecting:
            let pulse=0.6+0.4*sin(elapsed*6)
            return .init(text:prefix+meta.callsign,color:0xf59e0b,opacity:Double(cents(pulse))/100,indicator:false)
        case .error:
            return .init(text:prefix+"ERR",color:0xf87171,opacity:1,indicator:false)
        case .playing:
            return .init(text:prefix+meta.callsign,color:0x28c76f,opacity:1,indicator:true)
        case .off: return .init(text:prefix+"STBY",color:0x64748b,opacity:1,indicator:false)
        }
    }
    // JS toFixed(2) uses the exact value of the binary64 input, not a second rounded double multiply.
    private static func cents(_ value:Double)->UInt64 {
        let b=abs(value).bitPattern
        let exponent=Int((b>>52)&0x7ff)-1023
        guard exponent >= -8, exponent <= 7 else {return 0}
        let m=((b&0x000f_ffff_ffff_ffff)|(1<<52))*100
        let shift=52-exponent
        return (m+(1<<(shift-1)))>>shift
    }
    public static func position(_ coveredGeographicPosition:SIMD2<Double>?)->String? {
        guard let p=coveredGeographicPosition,p.x.isFinite,p.y.isFinite,abs(p.x)<=90,abs(p.y)<=180 else {return nil}
        func component(_ value:Double,whole:Int)->String {
            let c=cents(value),s=String(c/100),tail=String(c%100)
            return String(repeating:"0",count:max(0,whole-s.count))+s+"."+String(repeating:"0",count:max(0,2-tail.count))+tail
        }
        let lat=component(p.x,whole:2),lon=component(p.y,whole:3)
        let ns=p.x>=0 ? "N" : "S",ew=p.y>=0 ? "E" : "W"
        return "\(lat)°\(ns) \(lon)°\(ew)"
    }
}

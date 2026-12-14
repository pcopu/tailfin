import Foundation

/// Portable state for the original G1000 refresh and optical input pipeline.
public struct CirrusAvionics: Sendable {
    public struct Refresh: Codable,Equatable,Sendable {
        public let pfd,mfd:Bool
    }
    public struct Light: Sendable {
        public let display,panelBounce,mapLight,backlight:Double
    }
    public struct Horizon: Sendable {
        public let scaleY,rotation,pitchOffset:Double
    }
    private var forced=true, inside=false
    private var elapsed=0.0, roll=Double.nan, pitch=Double.nan
    private var station:String?, radio:String?
    public init() {}
    public mutating func invalidateMap() { forced=true }
    public mutating func update(dt:Double,cockpit:Bool,roll:Double,pitch:Double,station:String?,radio:String?)->Refresh {
        if (cockpit && !inside) || self.station != station || self.radio != radio {forced=true}
        inside=cockpit; self.station=station; self.radio=radio
        let interval=cockpit ? 1.0/20 : 1.0
        elapsed+=max(0,dt)
        let map=forced || elapsed>=interval
        let attitude=cockpit && (self.roll != roll || self.pitch != pitch)
        // The upstream short-circuit leaves the last cockpit pose intact outside the cockpit.
        if cockpit {self.roll=roll;self.pitch=pitch}
        if map { elapsed=elapsed.truncatingRemainder(dividingBy:interval);forced=false }
        return Refresh(pfd:map || attitude,mfd:map)
    }
    public static func horizon(roll:Double,pitch:Double)->Horizon {
        .init(scaleY:(310*640.0)/(202*1024.0),rotation:-roll*(Double.pi/180),
              pitchOffset:min(32,max(-32,pitch))*9.2)
    }
    public static func light(sun:Double,wetness:Double)->Light {
        func smooth(_ a:Double,_ b:Double)->Double {
            let u=min(1,max(0,(sun-a)/(b-a)))
            return u*u*(3-2*u)
        }
        func mix(_ a:Double,_ b:Double,_ u:Double)->Double {(1-u)*a+u*b}
        let day=smooth(-5,18)*(1-0.25*wetness)
        return Light(display:mix(0.45,1.19,day),panelBounce:mix(0.009,0.042,day),
                     mapLight:0.68*(1-smooth(-6,5)),backlight:mix(0.22,0.54,day))
    }
}

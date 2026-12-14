// Listener and airframe control laws ported from Felix Yang's MIT Tailfin.
import Foundation

public enum FlightAudio {
    public struct Targets:Encodable,Sendable {
        public let cabin:Bool
        public let speed,windGain,rain,rpm,throttle:Double
        public let windHz,flow,chopHz,pistonRate,pistonGain,cabinGain,glassGain:Double
        public let fans:[Fan]
    }
    public struct Fan:Encodable,Sendable {
        public let pan,level,hz:Double
        public let tone,jetHz,jetGain,shearHz,shearGain,inletHz,inletGain,spoolHz,spoolGain:Double
    }
    public static func targets(aircraft:FlightAirframe?,mode:FlightCameraMode,ias:Double,rpm:Double,throttle:Double,
                               bank:Double,inCloud:Double,weather:Weather,rain:Double,front:Double)->Targets {
        func clamp(_ value:Double,_ low:Double,_ high:Double)->Double {max(low,min(value,high))}
        let heavy=aircraft == .heavy, has=aircraft != nil
        let cabin=has && (mode == .cockpit || (heavy && mode == .wing))
        let window=cabin && mode == .wing
        let speed=clamp((ias-45)/(heavy ? 248 : 145),0,1.16)
        let rain=clamp(rain,weather == .imcStorm ? 0.94 : 0,1)
        let throttle=has ? clamp(throttle,0.1,1) : 0
        let rpm=has ? rpm : 0
        let buffet=min(1,abs(bank)/52)*0.08+inCloud*0.12
        let flow=has ? (cabin ? 0.44 : 0.76)*(0.46+speed*0.53+buffet) : 0
        let power=pow(throttle,0.76)
        let fans=[-1.0,1].map { side in
            let channel=window ? (side<0 ? -0.26 : 0.34) : (0.32-0.14*front)*side
            let local=window ? (side<0 ? 0.49 : 0.14) : cabin ? 0.216 : 0.535*(mode == .valley ? 0.71 : 1)
            return Fan(pan:channel,level:heavy ? local*(0.42+power*0.6) : 0,
                hz:(13.2+power*31.7)*(1+side*0.00224),tone:0.104+0.104*front+0.044*power,
                jetHz:57+power*45,jetGain:1.84-0.83*front,shearHz:250+power*520,shearGain:1.92-0.69*front,
                inletHz:980+power*1330,inletGain:0.4+front*1.37,spoolHz:635+power*1070+side*28,spoolGain:0.86+1.39*front)
        }
        let exterior=mode == .valley ? 0.67 : mode == .wing ? 0.93 : 1
        return Targets(cabin:cabin,speed:speed,windGain:heavy ? 0.325 : 0.412,rain:rain,rpm:rpm,throttle:throttle,
            windHz:89+52*speed+27*buffet,flow:flow,chopHz:rpm/20,pistonRate:clamp(rpm/2016,0.57,1.39),
            pistonGain:aircraft == .light ? (0.38+0.53*throttle)*(cabin ? 0.87 : exterior) : 0,
            cabinGain:heavy ? (cabin ? 0.69 : 0.09) : 0,glassGain:has ? rain*(cabin ? 0.348 : 0.065) : 0,fans:fans)
    }

    public struct FlapMotor:Sendable {
        public enum Action:Equatable,Sendable {case silent,stop,play(Double)}
        private var last:Double?
        private var vehicle:FlightAirframe?
        public init() {}
        public mutating func update(aircraft:FlightAirframe?,mode:FlightCameraMode,selectedFlaps:Double)->Action {
            if vehicle != aircraft {
                vehicle=aircraft
                last=aircraft == .heavy ? selectedFlaps : nil
                return .stop
            }
            guard aircraft == .heavy,selectedFlaps.isFinite else {return .silent}
            defer {last=selectedFlaps}
            guard let last,last != selectedFlaps else {return .silent}
            return .play(mode == .wing ? 1.37 : mode == .cockpit ? 0.91 : 0.47)
        }
    }

    public static func overlapLength(frames:Int,sampleRate:Double,seconds:Double)->Int {
        guard frames>0,sampleRate.isFinite,sampleRate>0,seconds.isFinite,seconds>0 else {return 0}
        return Int(min(Double(frames/4),(seconds*sampleRate).rounded(.toNearestOrAwayFromZero)))
    }
    /// Tailfin's equal-power loop fade, leaving the remaining PCM byte-for-byte unchanged.
    public static func overlapLoop(_ pcm:[Float],sampleRate:Double,seconds:Double)->[Float] {
        let overlap=overlapLength(frames:pcm.count,sampleRate:sampleRate,seconds:seconds),length=pcm.count-overlap
        var out=Array(pcm.prefix(length))
        for i in 0..<overlap {
            let phase=Double(i)*Double.pi*0.5/Double(overlap)
            out[i]=Float(cos(phase)*Double(pcm[length+i])+sin(phase)*Double(pcm[i]))
        }
        return out
    }

    /// Deterministic version of the original glazing impact texture, with an
    /// injected seed in place of browser Math.random().
    public static func droplets(sampleRate:Int,seed:UInt32=431)->(left:[Float],right:[Float]) {
        guard (8_000...48_000).contains(sampleRate) else {return ([],[])}
        let rate=Double(sampleRate),length=Int((rate*7.37).rounded())
        var left=[Float](repeating:0,count:length),right=left,state=seed
        func random()->Double {
            state=1664525 &* state &+ 1013904223
            return Double(state)/4_294_967_296
        }
        for _ in 0..<1470 {
            let start=Int(random()*Double(length)),pan=random()*1.7-0.85
            let size=pow(random(),3),hz=2750-1950*size,decay=0.0012+0.0048*size
            let level=(0.013+size*0.24)*(0.45+random()*0.7)
            for i in 0..<Int(ceil(rate*decay*6)) {
                let t=Double(i)/rate,f=hz*(1+7*t)
                let strike=sin(t*f*Double.pi*2)*0.65+(random()*2-1)
                let amp=level*strike*exp(-t/decay),index=(start+i)%length
                left[index]=Float(Double(left[index])+amp*(1-pan))
                right[index]=Float(Double(right[index])+amp*(1+pan))
            }
        }
        return (left,right)
    }

    public static let fanPartials:[(Int,Double)] = [(1,0.66),(2,0.44),(3,0.26),(4,0.15),(5,0.12),(8,0.054),(13,0.048),
        (18,0.064),(19,0.091),(20,0.22),(21,0.065),(25,0.027),(31,0.024)]
}

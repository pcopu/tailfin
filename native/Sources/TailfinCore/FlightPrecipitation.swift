// Rain volume and windshield clocks from Felix Yang's MIT Tailfin.
import Foundation

public struct FlightPrecipitation:Sendable {
    public static let streaks=1400
    public static let rainBox=SIMD3(48.0,24,48)
    public private(set) var rainScroll=SIMD3<Double>.zero,flowTime=0.0,wetness=0.0
    public init(initialRain:Double=0) {
        wetness=initialRain>0.02 ? min(1,initialRain) : 0
    }
    public mutating func resetMotion(){rainScroll = .zero}
    public struct Frame:Encodable,Sendable {
        public let scroll,apparent:SIMD3<Double>
        public let exteriorRain,impact,wetness,flowTime,windshield,velocityScale,minDistance,pixelAngle:Double
        public let particles,vapor:Bool
    }
    public static func intensity(cameraAltitude:Double,style:WeatherStyle,localCloud:Double,imc:Bool)->Double {
        let layer=1-OceanSurface.smooth(style.cloudTop-1400,style.cloudTop,cameraAltitude)
        let height=OceanSurface.smooth(style.cloudBase,style.cloudTop,cameraAltitude)
        let local=imc ? 1 : 1+(OceanSurface.smooth(0,0.48,localCloud)-1)*height
        return style.rainIntensity*layer*local
    }
    public mutating func step(seconds:Double,velocity:SIMD3<Double>,wind:SIMD2<Double>,localCloud:Double,rain:Double,
                              clouds:Bool,imc:Bool,effects:Bool,cockpit:Bool,weatherJump:Bool,fov:Double,height:Double)->Frame {
        let world=SIMD3(-wind.x,-9,-wind.y),span=Self.rainBox*8
        rainScroll+=world*seconds
        for axis in 0..<3 {
            let wrap=span[axis]
            rainScroll[axis]=((rainScroll[axis].truncatingRemainder(dividingBy:wrap)+wrap).truncatingRemainder(dividingBy:wrap))
        }
        let effective=rain*(imc ? 1 : 0.8+(1-0.8)*min(1,max(0,localCloud*1.85)))
        let active=effects ? max(rain,localCloud*0.85) : 0
        let target=active>0.02 ? min(1,active*1.15) : 0
        if !effects {wetness=0}
        else if weatherJump {wetness=target>0.02 ? max(wetness,target*0.82) : 0}
        else if target>wetness {wetness=min(target,wetness+seconds/2)}
        else {wetness=max(target,wetness-seconds/8)}
        let speed=min(1.35,max(0.25,sqrt(velocity.x*velocity.x+velocity.y*velocity.y+velocity.z*velocity.z)/108))
        let impact=active*speed*0.95
        flowTime+=seconds*max(0.16,impact)*1.76
        let particles=effects && effective>0.04
        return Frame(scroll:rainScroll,apparent:world-velocity,exteriorRain:particles ? effective*(cockpit ? 0.45 : 1) : 0,
                    impact:impact,wetness:wetness,flowTime:flowTime,windshield:cockpit && effects && wetness>0.008 ? max(active,wetness) : 0,
                    velocityScale:speed,minDistance:cockpit ? 1.8 : 2.6,pixelAngle:2*tan(fov*Double.pi/360)/max(1,height),
                    particles:particles,vapor:clouds && effects && localCloud>=0.12)
    }

    /// PCG hash used by Three r187's MIT TSL Hash.js. Its seed is explicitly uint.
    public static func hash(_ seed:Float)->Float {
        let state=UInt32(seed)&*747796405&+2891336453
        let word=((state >> ((state >> 28)&+4)) ^ state)&*277803737
        let result=(word >> 22) ^ word
        return Float(result)*(1.0/4294967296.0)
    }
    public static func seeds(_ instance:Int)->SIMD4<Float> {
        let id=Float(instance)
        return SIMD4(hash(id*1.13+3.7),hash(id*2.71+11.3),hash(id*4.19+23.1),
                     (floor(hash(id*6.37+5.1)*4)+7)/8)
    }
}

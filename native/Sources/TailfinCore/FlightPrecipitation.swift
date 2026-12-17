// Rain volume and windshield clocks from Felix Yang's MIT Tailfin.
import Foundation

public struct FlightPrecipitation:Sendable {
    public static let streaks=1400
    public static let rainBox=SIMD3(48.0,24,48)
    public static let shreds=112
    public static let vaporBox=SIMD3(64.0,38,72)
    public private(set) var rainScroll=SIMD3<Double>.zero,vaporScroll=SIMD3<Double>.zero,flowTime=0.0,wetness=0.0
    public private(set) var particleOrigin=SIMD2<Double>.zero
    public init(initialRain:Double=0) {
        wetness=initialRain>0.02 ? min(1,initialRain) : 0
    }
    public mutating func resetMotion(){rainScroll = .zero;vaporScroll = .zero;particleOrigin = .zero}

    /// Preserve both independent periodic particle boxes under the accepted
    /// chart translation. Wrap by a common multiple, not the rain box alone.
    public mutating func shiftOrigin(_ shift:SIMD2<Double>) {
        let next=particleOrigin+shift
        guard next.x.isFinite,next.y.isFinite else {return}
        particleOrigin=SIMD2(next.x.truncatingRemainder(dividingBy:Self.rainBox.x*Self.vaporBox.x),
                             next.y.truncatingRemainder(dividingBy:Self.rainBox.z*Self.vaporBox.z))
    }
    public struct Frame:Encodable,Sendable {
        public let scroll,apparent,vaporScroll,vaporApparent:SIMD3<Double>
        public let vaporOpacity,vaporNear:Double
        public let exteriorRain,impact,wetness,flowTime,windshield,velocityScale,minDistance,pixelAngle:Double
        public let particles,vapor:Bool
    }
    public static func intensity(cameraAltitude:Double,style:WeatherStyle,localCloud:Double,imc:Bool)->Double {
        let layer=1-OceanSurface.smooth(style.cloudTop-1400,style.cloudTop,cameraAltitude)
        let height=OceanSurface.smooth(style.cloudBase,style.cloudTop,cameraAltitude)
        let local=imc ? 1 : 1+(OceanSurface.smooth(0,0.48,localCloud)-1)*height
        return style.rainIntensity*layer*local
    }
    private mutating func advanceMotion(seconds:Double,wind:SIMD2<Double>)->(rain:SIMD3<Double>,vapor:SIMD3<Double>) {
        let world=SIMD3(-wind.x,-9,-wind.y),span=Self.rainBox*8
        rainScroll+=world*seconds
        let vaporWind=SIMD3(-wind.x*0.45,-2.4,-wind.y*0.45)
        vaporScroll+=vaporWind*seconds
        for axis in 0..<3 {vaporScroll[axis]=vaporScroll[axis].truncatingRemainder(dividingBy:Self.vaporBox[axis]*8)}
        for axis in 0..<3 {
            let wrap=span[axis]
            rainScroll[axis]=((rainScroll[axis].truncatingRemainder(dividingBy:wrap)+wrap).truncatingRemainder(dividingBy:wrap))
        }
        return (world,vaporWind)
    }

    public enum CoveredMotion:Sendable {
        case geographicReset,settle(seconds:Double,wind:SIMD2<Double>)
    }
    public enum Issue:Error {case motion}
    // The original settle also advances the hidden particle boxes. This
    // scoped path does not claim cockpit wetness or lightning parity.
    public mutating func replayCoveredMotion(_ cues:[CoveredMotion])throws {
        var staged=self
        for item in cues {
            switch item {
            case .geographicReset:staged.resetMotion()
            case .settle(let seconds,let wind):
                guard seconds==0.1,wind.x.isFinite,wind.y.isFinite else {throw Issue.motion}
                _=staged.advanceMotion(seconds:seconds,wind:wind)
            }
        }
        self=staged
    }

    public mutating func step(seconds:Double,velocity:SIMD3<Double>,wind:SIMD2<Double>,localCloud:Double,rain:Double,
                              clouds:Bool,imc:Bool,effects:Bool,cockpit:Bool,weatherJump:Bool,fov:Double,height:Double)->Frame {
        let (world,vaporWind)=advanceMotion(seconds:seconds,wind:wind)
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
        let vapor=clouds && effects && localCloud>=0.12
        return Frame(scroll:rainScroll,apparent:world-velocity,vaporScroll:vaporScroll,vaporApparent:vaporWind-velocity,
                    vaporOpacity:vapor ? OceanSurface.smooth(0.12,0.65,localCloud) : 0,vaporNear:cockpit ? 4.2 : 15.8,exteriorRain:particles ? effective*(cockpit ? 0.45 : 1) : 0,
                    impact:impact,wetness:wetness,flowTime:flowTime,windshield:cockpit && effects && wetness>0.008 ? max(active,wetness) : 0,
                    velocityScale:speed,minDistance:cockpit ? 1.8 : 2.6,pixelAngle:2*tan(fov*Double.pi/360)/max(1,height),
                    particles:particles,vapor:vapor)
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
    public struct Shred:Sendable,Encodable {
        public let seed:SIMD4<Float>,style:SIMD4<Float>
    }
    public static func shred(_ instance:Int)->Shred {
        let f=Float(instance)
        return Shred(seed:SIMD4(hash(f*1.73+7.1),hash(f*3.19+13.9),hash(f*5.41+29.3),hash(f*13.37+19.9)),
                     style:SIMD4(hash(f*8.17+41.7),(floor(hash(f*11.13+3.3)*4)+7)/8,0,0))
    }
    /// MaterialX three-dimensional Perlin gradient noise, Three r187.
    public static func materialX(_ p:SIMD3<Double>)->Double {
        func rotate(_ x:UInt32,_ bits:UInt32)->UInt32 {(x<<bits)|(x>>(32-bits))}
        func hash3(_ xyz:SIMD3<Int32>)->UInt32 {
            let seed:UInt32=0xdeadbeef+12+13
            var a=seed&+UInt32(bitPattern:xyz.x),b=seed&+UInt32(bitPattern:xyz.y),c=seed&+UInt32(bitPattern:xyz.z)
            c=(c^b)&-rotate(b,14);a=(a^c)&-rotate(c,11);b=(b^a)&-rotate(a,25)
            c=(c^b)&-rotate(b,16);a=(a^c)&-rotate(c,4);b=(b^a)&-rotate(a,14)
            return (c^b)&-rotate(b,24)
        }
        let i=SIMD3(Int32(floor(p.x)),Int32(floor(p.y)),Int32(floor(p.z)))
        let f=p-SIMD3(Double(i.x),Double(i.y),Double(i.z))
        func fade(_ x:Double)->Double {x*x*x*(x*(x*6-15)+10)}
        func g(_ a:Int32,_ b:Int32,_ c:Int32)->Double {
            let h=hash3(i&+SIMD3(a,b,c))&15
            let x=f.x-Double(a),y=f.y-Double(b),z=f.z-Double(c)
            let u=h<8 ? x : y,v=h<4 ? y : (h==12 || h==14 ? x : z)
            return (h&1==0 ? u : -u)+(h&2==0 ? v : -v)
        }
        func mix(_ a:Double,_ b:Double,_ t:Double)->Double {a*(1-t)+b*t}
        let x=fade(f.x),y=fade(f.y),z=fade(f.z)
        let low=mix(mix(g(0,0,0),g(1,0,0),x),mix(g(0,1,0),g(1,1,0),x),y)
        let high=mix(mix(g(0,0,1),g(1,0,1),x),mix(g(0,1,1),g(1,1,1),x),y)
        return mix(low,high,z)*0.982
    }
}

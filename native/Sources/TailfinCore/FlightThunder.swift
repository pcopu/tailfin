// Storm timing, discharge center and peal laws from Felix Yang's MIT Tailfin.
import Foundation

public enum FlightThunder {
    public struct Flash:Encodable,Sendable {
        public let id:Int
        public let age,intensity,channel,soft:Double
    }
    public struct Peal:Encodable,Sendable {
        public let delay,duration,top,low,peak,pan,rate,skip:Double
        public let brown:Bool
    }
    public struct Arrival:Encodable,Sendable {
        public let delay,proximity,pan:Double
        fileprivate init(delay:Double,proximity:Double,pan:Double) {
            self.delay=delay;self.proximity=proximity;self.pan=pan
        }
        public init(distance:Double,pan:Double) {
            let d=max(180,min(5000,distance))
            delay=d/343;proximity=1/(1+pow(d/2400,2));self.pan=pan
        }
    }
    public struct Noise:Sendable {
        public let left,right:[Float]
    }
    public static func flash(_ seconds:Double)->Flash {
        let seconds=seconds.isFinite ? min(1e9,max(-1e9,seconds)) : 0
        let id=Int(floor(seconds/11)),onset=3.2+2.1*sin(Double(id)*7.321)
        let age=seconds-Double(id)*11-onset
        if age < -0.064 || age > 1.6 {return Flash(id:id,age:age,intensity:0,channel:0,soft:0)}
        let t=max(0,age),leader=max(0,1+age/0.064)
        let rise=age<0 ? 0 : min(1,0.59+t*43),returnAge=abs(t-0.148)
        let first=rise*exp(-max(0,t-0.033)*7.9),second=exp(-returnAge*19)*0.425
        let intensity=age<0 ? 0.12*pow(leader,1.84) : min(1,first+second)
        let channel=age<0 ? 0.102*leader : min(1,rise*exp(-max(0,t-0.031)*16)+exp(-returnAge*31)*0.79)
        let soft=0.067*min(1,leader*0.28)*exp(-max(0,t-0.21)*4.9)
        return Flash(id:id,age:age,intensity:intensity,channel:channel,soft:soft)
    }

    public static func center(id:Int,position:SIMD3<Double>,forward:SIMD2<Double>,
                              imc:Bool,base:Double,top:Double)->SIMD3<Double> {
        var state=UInt32(truncatingIfNeeded:id &* 432139 &+ 61 &+ 127193)
        func random()->Double {
            state ^= state << 13;state ^= state >> 17;state ^= state << 5
            return Double(state)/4294967296
        }
        let range=imc ? 385+random()*414 : 2360+random()*1810
        let choices=[-0.056,0.595,0.35,-0.42,0.74,0.195],index=id%6
        let lateral=index>=0 ? choices[index] : 0
        return SIMD3(position.x+range*(forward.x-forward.y*lateral),
                     min(top-160,max(base+200,position.y+range*(0.066+0.08*(random()*2-1)))),
                     position.z+range*(forward.y+forward.x*lateral))
    }

    public struct Clock:Sendable {
        private var enabled=false,imc=false
        private var start=0.0,last: Int?,played: Int?
        public private(set) var point:SIMD3<Double>?
        public private(set) var state=FlightThunder.flash(0)
        public init(){}
        public mutating func shiftOrigin(_ shift:TerrainOriginRebase) {shiftOrigin(by:shift.origin)}
        public mutating func shiftOrigin(by offset:SIMD2<Double>) {
            point=point.map {$0-SIMD3(offset.x,0,offset.y)}
        }
        public mutating func step(elapsed:Double,active:Bool,inside:Bool,position:SIMD3<Double>,
                                  velocity:SIMD3<Double>,forward:SIMD2<Double>,base:Double,top:Double)->SIMD3<Double>? {
            if active != enabled || inside != imc || elapsed<start {
                enabled=active;imc=inside;start=elapsed;point=nil;last=nil;played=nil
            }
            state=FlightThunder.flash(elapsed-start)
            guard enabled else {return nil}
            if state.age >= -0.42,state.id != last {
                point=FlightThunder.center(id:state.id,position:position,forward:forward,imc:imc,base:base,top:top)
                    + velocity*max(0,-state.age)
                last=state.id
            }
            guard state.age>=0,state.id != played else {return nil}
            played=state.id
            return point
        }
    }

    public struct Queue:Sendable {
        private var pending:[Arrival]=[]
        public init(){}
        public mutating func clear(){pending.removeAll()}
        public mutating func add(_ event:Arrival){
            guard pending.count<8 else {return}
            pending.append(event)
        }
        public mutating func step(_ dt:Double)->[Arrival] {
            guard dt.isFinite,dt>0 else {return []}
            var ready:[Arrival]=[]
            for i in pending.indices.reversed() {
                let item=pending[i],remaining=item.delay-dt
                if remaining<=0 {ready.append(item);pending.remove(at:i)}
                else {pending[i]=Arrival(delay:remaining,proximity:item.proximity,pan:item.pan)}
            }
            return ready
        }
    }

    public static func peals(proximity:Double,pan:Double,cabin:Bool,seed:UInt32)->[Peal] {
        var rng=seed,out:[Peal]=[]
        func random()->Double {rng=1664525 &* rng &+ 1013904223;return Double(rng)/4294967296}
        let level=(0.49+0.9*proximity)*(cabin ? 0.78 : 1)
        func add(_ delay:Double,_ duration:Double,_ top:Double,_ low:Double,_ volume:Double,_ position:Double) {
            out.append(Peal(delay:delay,duration:duration,top:top,low:low,peak:level*volume,pan:max(-0.78,min(0.78,position)),
                            rate:0.71+random()*0.28,skip:0.4+random()*3.48,brown:top<320))
        }
        add(0,0.59,(cabin ? 820 : 1670)*proximity+240,175,3.6*proximity,pan)
        add(0.051,1.73,167,58,2.4,pan*0.86)
        add(0.132,0.83,416,85,1.79,pan*0.54)
        for i in 0..<7 {
            let delay=0.165+Double(i)*0.38+random()*0.32
            add(delay,2.4+1.65*random(),84+random()*104,36,1.86*exp(-delay*0.92),sin(Double(i)*2.15+pan)*0.7)
        }
        return out
    }

    /// Original seamless stereo noise algorithm, with explicit validation seed.
    public static func noise(sampleRate:Int,seconds:Double=10,brown:Bool,seed:UInt32)->Noise {
        noise(sampleRate:sampleRate,seconds:seconds,color:brown ? .brown:.pink,seed:seed)
    }

    public enum Color:Sendable {case brown,pink,white}
    public static func noise(sampleRate:Int,seconds:Double=10,color:Color,seed:UInt32)->Noise {
        guard (8000...48000).contains(sampleRate),(0.05...10).contains(seconds) else {return Noise(left:[],right:[])}
        let length=Int(Double(sampleRate)*seconds),fade=min(Int(Double(sampleRate)*0.55),Int(Double(length)*0.15))
        var rng=seed
        func channel()->[Float] {
            var raw=[Float](repeating:0,count:length+fade), b0=0.0,b1=0.0,b2=0.0,b3=0.0,b4=0.0,b5=0.0,b6=0.0,previous=0.0
            for i in raw.indices {
                rng=1664525 &* rng &+ 1013904223
                let white=Double(rng)/4294967296*2-1
                if color == .white {raw[i]=Float(white*0.5)}
                else if color == .brown {previous=(previous+0.02*white)/1.02;raw[i]=Float(previous*2.5)}
                else {
                    b0=0.99886*b0+white*0.0555179;b1=0.99332*b1+white*0.0750759
                    b2=0.969*b2+white*0.153852;b3=0.8665*b3+white*0.3104856
                    b4=0.55*b4+white*0.5329522;b5 = -0.7616*b5-white*0.016898
                    raw[i]=Float((b0+b1+b2+b3+b4+b5+b6+white*0.5362)*0.075)
                    b6=white*0.115926
                }
            }
            var out=Array(raw.prefix(length))
            for i in 0..<fade {
                let phi=Double(i)/Double(fade)*Double.pi*0.5
                out[i]=Float(Double(raw[i])*sin(phi)+Double(raw[length+i])*cos(phi))
            }
            return out
        }
        return Noise(left:channel(),right:channel())
    }
}

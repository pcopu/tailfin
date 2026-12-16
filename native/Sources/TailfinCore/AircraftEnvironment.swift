// Tailfin sky/ground capture and Three r187 WebGPU PMREM filter contract.
import Foundation

public enum AircraftEnvironment {
    public static let faceSize=256, maximumLOD=5, integrationSize=16, sampleCount=256
    public enum Kernel:String,Codable,Sendable {case mirror, importance, integrate}
    public struct Level:Codable,Sendable {
        public let index,side:Int
        public let roughness,bias:Double
        public let kernel:Kernel
    }
    public static let levels:[Level]=(0...maximumLOD).map { lod in
        let r=1-sqrt(1-Double(lod)/Double(maximumLOD))
        return Level(index:lod,side:faceSize>>lod,roughness:r,
                     bias:r>0 ? log2(Double(faceSize))+0.5*log2(6/(Double(sampleCount)*pow(r,4)))+0.5:0,
                     kernel:lod == 0 ? .mirror:lod>maximumLOD-3 ? .integrate:.importance)
    }
    public static func lod(roughness:Double)->Double {
        let r=min(1,max(0,roughness))
        return (1-(1-r)*(1-r))*Double(maximumLOD)
    }
    public struct Stamp:Codable,Equatable,Sendable {
        public let weather:String
        public let elevation,azimuth,elapsed:Double
        public init(weather:String,elevation:Double,azimuth:Double,elapsed:Double) {
            self.weather=weather;self.elevation=elevation;self.azimuth=azimuth;self.elapsed=elapsed
        }
        var finite:Bool {elevation.isFinite && azimuth.isFinite && elapsed.isFinite}
    }
    /// Publish successful work only; stale completions cannot install a prior cube.
    public struct Cadence:Sendable {
        public struct Ticket:Equatable,Sendable {let id:UInt64;public let stamp:Stamp}
        private var id:UInt64=0,pending:Ticket?
        public private(set) var committed:Stamp?
        public init(){}
        public mutating func begin(_ next:Stamp)->Ticket? {
            guard next.finite,pending==nil else {return nil}
            if let old=committed {
                let elevation=abs(next.elevation-old.elevation)
                let changed=elevation>=(next.elevation<8 ? 0.5:2) || abs(next.azimuth-old.azimuth)>4
                guard next.weather != old.weather || elevation>6 || next.elapsed<old.elapsed ||
                      (changed && next.elapsed-old.elapsed>=0.16) else {return nil}
            }
            id &+= 1
            let ticket=Ticket(id:id,stamp:next)
            pending=ticket
            return ticket
        }
        @discardableResult public mutating func finish(_ ticket:Ticket,succeeded:Bool)->Bool {
            guard pending==ticket else {return false}
            pending=nil
            if succeeded {committed=ticket.stamp}
            return true
        }
        public mutating func invalidate(){pending=nil;committed=nil}
    }
    public struct Radiance:Sendable {
        public let sky:SkyRadiance.Input
        public let ground:SIMD3<Double>
        public init(weather:Weather,enabled:Bool,effects:Bool,cockpit:Bool,coverage:Double,camera:SIMD3<Double>,
                    elevation:Double,azimuth:Double,elapsed:Double,wind:SIMD2<Double>,styleOverride:WeatherStyle?=nil) {
            let env=FlightAtmosphere(weather:weather,cloudsVisible:enabled,weatherEffects:effects,cockpit:cockpit,
                                     rawCoverage:coverage,altitude:camera.y,sunElevation:elevation,styleOverride:styleOverride)
            let p=env.palette,s=styleOverride ?? weather.style
            ground=p.ground
            sky=SkyRadiance.Input(camera:camera,sun:Daylight.direction(for:SIMD2(elevation,azimuth)),sunColor:p.sun,
                zenith:p.zenith,mid:p.mid,horizon:p.horizon,warm:p.warm,cloudTop:p.cloudTop,cloudBase:p.cloudBase,
                elapsed:elapsed,dip:env.horizonDip,cover:env.skyCover,storm:s.stormDarkening,visibility:env.sunVisibility,
                cirrus:env.enabled ? s.cirrusStrength:0,aerial:s.aerialExtinction,wind:wind)
        }
        public func sample(_ ray:SIMD3<Double>,weather:(SIMD2<Double>)->SIMD4<Double>,
                           detail:(SIMD3<Double>)->SIMD4<Double>)->SIMD3<Double> {
            let n=AircraftEnvironment.unit(ray)
            let skyValue=SkyRadiance.evaluate(sky,ray:n,disc:false,cirrus:true,weather:weather,detail:detail)
            let t=min(1,max(0,(n.y+0.4)/0.44)),w=t*t*(3-2*t)
            return ground+(skyValue-ground)*w
        }
    }
    public struct LocalCloud:Sendable {
        private var weather:Weather?
        private var amount=0.0
        public init(){}
        // A geographic reset clears the filtered amount but preserves the
        // previous on-frame weather key, just like resetWeatherOrigin.
        public mutating func resetGeographicPhase() {amount=0}
        public mutating func step(weather next:Weather,enabled:Bool,seconds:Double,measured:Double)->Double {
            if weather != next {weather=next;amount=enabled && next == .imcStorm ? 0.96:0}
            guard enabled else {amount=0;return 0}
            let dt=seconds.isFinite ? min(0.1,max(0,seconds)):0
            amount+=(measured-amount)*(1-exp(-dt*5.8))
            return amount
        }
    }
    public static func lightDirection(elevation:Double,sun:SIMD3<Double>)->SIMD3<Double> {
        elevation < -4 ? unit(SIMD3(-0.53,0.29,-0.795)):sun
    }
    public static func intensity(transmission:Double,localInCloud:Double)->Double {
        1-0.29*(1-transmission)-0.34*localInCloud
    }
    public static func transmission(origin:SIMD3<Double>,key:SIMD3<Double>,top:Double,
                                    density:(SIMD3<Double>)->Double)->Double {
        let reach=36000.0, room=top+160-origin.y
        guard room>min(0,key.y*reach) else {return 1}
        let distance=key.y>0 ? min(reach,room/key.y):reach
        var depth=0.0, start=0.0
        for i in 1...12 {
            let end=distance*pow(Double(i)/12,2), t=(start+end)*0.5
            let bend=t*t*(1-key.y*key.y)/(2*6371000)
            depth+=density(origin+key*t+SIMD3(0,bend,0))*(end-start)/780
            if depth>=4 {break}
            start=end
        }
        return 0.08+0.92*exp(-depth)
    }

    /// Normalized filter only, not a BRDF; fetch owns cube seams and mip storage.
    public static func filtered(_ level:Level,ray:SIMD3<Double>,
                                fetch:(SIMD3<Double>,Double)->SIMD3<Double>)->SIMD3<Double> {
        let n=unit(ray),a=level.roughness*level.roughness,a2=a*a
        var sum=SIMD3<Double>.zero,w=0.0
        switch level.kernel {
        case .mirror: return fetch(n,0)
        case .importance:
            let up=abs(n.z)<0.999 ? SIMD3<Double>(0,0,1):SIMD3<Double>(1,0,0)
            let t=unit(cross(up,n)), b=cross(n,t)
            for i in 0..<sampleCount {
                let x=Double(i)/Double(sampleCount),inv=1/(1-x+a2*x),nl=(1-x-a2*x)*inv
                if nl<=0 {continue}
                var bits=UInt32(i)
                bits=(bits<<16)|(bits>>16)
                bits=((bits&0x55555555)<<1)|((bits&0xaaaaaaaa)>>1)
                bits=((bits&0x33333333)<<2)|((bits&0xcccccccc)>>2)
                bits=((bits&0x0f0f0f0f)<<4)|((bits&0xf0f0f0f0)>>4)
                bits=((bits&0x00ff00ff)<<8)|((bits&0xff00ff00)>>8)
                let phi=Double(bits)/4294967296*2*Double.pi
                let s=a*2*sqrt(x*(1-x))*inv
                let d=n*nl+(t*cos(phi)+b*sin(phi))*s
                sum+=fetch(d,max(log2(a2*inv)+level.bias,0))*nl
                w+=nl
            }
        case .integrate:
            let side=integrationSize,lod=log2(Double(faceSize/integrationSize))
            for f in 0..<3 {for j in 0..<side {for i in 0..<side {
                let x=(Double(i)+0.5)*2/Double(side)-1, y=(Double(j)+0.5)*2/Double(side)-1
                let p=f==0 ? SIMD3(1,x,y):f==1 ? SIMD3(x,1,y):SIMD3(x,y,1)
                let reciprocal=1/sqrt(x*x+y*y+1),nl=dot(n,p),nl01=abs(nl)*reciprocal
                let denominator=a2+1+(a2-1)*nl01
                let weight=nl01*reciprocal*reciprocal*reciprocal/(denominator*denominator)
                sum+=fetch(nl<0 ? -p:p,lod)*weight
                w+=weight
            }}}
        }
        return w>0 ? sum/w:fetch(n,0)
    }
    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    private static func unit(_ p:SIMD3<Double>)->SIMD3<Double> {p/max(1e-12,sqrt(dot(p,p)))}
    private static func cross(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->SIMD3<Double> {
        SIMD3(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)
    }
}

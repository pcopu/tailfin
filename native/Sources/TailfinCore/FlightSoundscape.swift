// Listener-dependent engine and weather controls from Felix Yang's MIT Tailfin.
// Device independent. The AV adapter is a rendering of these targets, not Web Audio.
import Foundation

public enum FlightSoundscape {
    public struct Targets:Encodable,Sendable {
        public var cutoffHz,resonanceDB,avionicsGain:Double
        public var shaftHz,fireHz,harmonicHz,propHz,engineHz,engineGain:Double
        public var turboHz,turboGain,windHz,windGain,cloudHz,cloudGain:Double
        public var rainHz,rainQ,rainGain,stallGain:Double

        /// Follow the same time constants as the source AudioParam targets.
        /// Native device parameters are stepped on graph updates, not per sample.
        public mutating func approach(_ next:Targets,dt:Double) {
            func blend(_ start:Double,_ end:Double,_ tau:Double)->Double {
                end+(start-end)*exp(-max(0,dt)/tau)
            }
            cutoffHz=blend(cutoffHz,next.cutoffHz,0.07)
            resonanceDB=blend(resonanceDB,next.resonanceDB,0.08)
            avionicsGain=blend(avionicsGain,next.avionicsGain,0.12)
            shaftHz=blend(shaftHz,next.shaftHz,0.05)
            fireHz=blend(fireHz,next.fireHz,0.05)
            harmonicHz=blend(harmonicHz,next.harmonicHz,0.05)
            propHz=blend(propHz,next.propHz,0.05)
            engineHz=blend(engineHz,next.engineHz,0.06)
            engineGain=blend(engineGain,next.engineGain,0.06)
            turboHz=blend(turboHz,next.turboHz,0.08)
            turboGain=blend(turboGain,next.turboGain,0.08)
            windHz=blend(windHz,next.windHz,0.07)
            windGain=blend(windGain,next.windGain,0.07)
            cloudHz=blend(cloudHz,next.cloudHz,0.09)
            cloudGain=blend(cloudGain,next.cloudGain,0.10)
            rainHz=blend(rainHz,next.rainHz,0.08)
            rainQ=blend(rainQ,next.rainQ,0.08)
            rainGain=blend(rainGain,next.rainGain,0.09)
            stallGain=blend(stallGain,next.stallGain,0.015)
        }
    }

    /// The stall gate follows flight time, including frames skipped by the
    /// 45 ms control cadence. Aircraft changes bypass that cadence.
    public struct Clock:Sendable {
        public private(set) var phase=0.0
        private var last:Double?
        private var aircraft:FlightAirframe?
        public init() {}
        public mutating func resume() {last=nil}
        public mutating func advance(now:Double,dt:Double,aircraft:FlightAirframe?)->Double? {
            guard now.isFinite,dt.isFinite else {return nil}
            phase+=max(0,dt)*4.5
            if let last,self.aircraft==aircraft,now-last<0.045 {return nil}
            let gap=last.map {max(0,now-$0)} ?? 0
            self.aircraft=aircraft;last=now
            return gap
        }
    }

    public static func targets(_ mix:FlightAudio.Targets,aircraft:FlightAirframe?,mode:FlightCameraMode,
                               weather:Weather,altitudeFeet:Double,inCloud:Double,stall:Bool,phase:Double)->Targets {
        let imc=weather == .imcStorm,light=aircraft == .light,cabin=mix.cabin
        let speed=mix.speed,throttle=mix.throttle,shaft=max(14,min(46,mix.rpm/60))
        let altitude=max(0,min(1,(altitudeFeet-14000)/11000))
        let cloud=max(imc ? 0.92 : 0,min(1,inCloud))
        let boost=imc ? 1.55 : weather == .thunderstorm ? 1.18 : 1.0
        let quiet=aircraft == nil ? 0.0 : 0.0001
        return Targets(
            cutoffHz:cabin ? (light ? 1290:920):5500,
            resonanceDB:cabin ? (light ? 2.7:1.4):0,
            avionicsGain:cabin ? (imc ? 0.011:0.006):quiet,
            shaftHz:shaft,fireHz:shaft*3,harmonicHz:shaft*3*2.008,propHz:shaft,
            engineHz:480+throttle*980,
            engineGain:light ? (0.14+throttle*0.16)*(cabin ? 0.39:mode == .valley ? 0.51:0.697) : 0,
            turboHz:1850+throttle*720+altitude*580,
            turboGain:light ? (0.005+throttle*throttle*0.018+altitude*0.016)*(cabin ? 0.82:1) : 0,
            windHz:(360+speed*680)*(imc ? 1.18:1),
            windGain:(0.089+speed*speed*mix.windGain)*boost*(cabin ? 0.88:1),
            cloudHz:380+cloud*360+(imc ? 140:0),cloudGain:0.0001+cloud*(imc ? 0.28:0.19),
            rainHz:cabin ? (imc ? 2260:1980):(imc ? 1360:1180),rainQ:cabin ? 1.55:0.85,
            rainGain:0.0001+mix.rain*(cabin ? (imc ? 0.30:0.22):(imc ? 0.20:0.14)),
            stallGain:aircraft != nil && stall && sin(phase*Double.pi*2)>0 ? 0.14:quiet)
    }

    /// One seam-aligned 48 kHz loop. The piston contains 125 shaft rotations,
    /// so 3x firing, the 2.008x firing harmonic and the prop pulse all wrap.
    public enum Tone:CaseIterable,Sendable {case piston,stall,avionics}
    public static func tone(_ kind:Tone)->[Float] {
        let tau=2*Double.pi
        switch kind {
        case .avionics:
            return (0..<24000).map {Float(sin(tau*242*Double($0)/48000))}
        case .stall:
            // Band-limit the square below Nyquist rather than alias its edges.
            return (0..<2400).map {i in
                let x=tau*2140*Double(i)/48000
                var y=0.0
                for n in stride(from:1,through:11,by:2) {y+=sin(x*Double(n))/Double(n)}
                return Float(4/Double.pi*y+sin(2*x))
            }
        case .piston:
            let partials=[1.0,0.29,0.34,0.26,0.18,0.083,0.13,0.046,0.027,0.04,0.02]
            var wave=[Double](repeating:0,count:400)
            for i in wave.indices {
                let x=tau*Double(i)/400
                for (k,g) in partials.enumerated() {wave[i]+=sin(x*Double(k+1))*g}
            }
            let peak=wave.map(abs).max() ?? 1
            func triangle(_ t:Double)->Double {
                let s=t-floor(t+0.5)
                return max(-1,min(1,4*(s>0.25 ? 0.5-s:s < -0.25 ? -0.5-s:s)))
            }
            var result=[Float](repeating:0,count:150000)
            for i in result.indices {
                let t=Double(i)/1200
                let level=0.42*triangle(t)+0.38*wave[i%400]/peak+0.16*triangle(t*3*2.008)
                result[i]=Float(tanh(2.2*0.7*level*(0.84+sin(t*tau)*0.16)))
            }
            return result
        }
    }
}

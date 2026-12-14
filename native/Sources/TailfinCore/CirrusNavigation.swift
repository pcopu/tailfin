// MIT Tailfin source: avionics/{canvas-primitives,pfd-overlays}.ts.
import Foundation

public enum CirrusNavigation {
    public struct Nav:Sendable {
        public let name:String,bearing:Double,distanceNM:Double?
        public var isGPS:Bool {distanceNM != nil}
        public init(position:SIMD2<Double>,heading:Double,route:ScenicRoute?,location:String?) {
            if let route {
                let d=route.current.point-position
                let i=String(route.index+1)
                name="WPT"+(i.count<2 ? "0" : "")+i
                bearing=(atan2(d.x,-d.y)*180/Double.pi+360).truncatingRemainder(dividingBy:360)
                distanceNM=hypot(d.x,d.y)/1852
            } else {
                name=String((location ?? "GLOBAL").trimmingCharacters(in:.whitespacesAndNewlines).prefix(18)).uppercased()
                bearing=heading;distanceNM=nil
            }
        }
    }
    public enum Alert:String,Sendable {case stall="STALL",terrain="TERRAIN",imc="IMC STORM"}
    public struct Display:Sendable {
        public let nav:Nav,alert:Alert?,flash:Bool,altitudeTag:String,target:String,weather:String
        public let t:FlightInstruments,knownGround:Bool,autopilot:Bool
        public init(nav:Nav,flight:FlightInstruments,elapsed:Double,weather:Weather,knownGround:Bool,onGround:Bool,
                    reducedFlashes:Bool,autopilot:Bool,selection:Double,target:Double,altMode:AltitudeMode) {
            t=flight;self.nav=nav;self.autopilot=autopilot;self.knownGround=knownGround
            flash=reducedFlashes || floor(elapsed*4.5).truncatingRemainder(dividingBy:2)==0
            if flight.stallWarning && flash {alert = .stall}
            else if knownGround && flight.heightFeet<450 && !onGround && flash {alert = .terrain}
            else if weather == .imcStorm {alert = .imc}
            else {alert=nil}
            altitudeTag=target>selection ? "MSA" : altMode.rawValue
            let feet=Int(floor((target/0.3048)/100+0.5))*100
            self.target=feet>=18000 ? "FL"+String(feet/100) : String(feet)+"FT"
            switch weather {
            case .skyClear:self.weather="SKC"
            case .goldenCumulus:self.weather="SCT CLD"
            case .clearAlpine:self.weather="CAVOK"
            case .overcastRain:self.weather="OVC RA"
            case .imcStorm:self.weather="IMC STORM"
            case .thunderstorm:self.weather="TSRA"
            }
        }
    }
    public static let pfdKeys=["INSET","SYN VIS","PFD","OBS","CDI","DME","XPDR","IDENT","TMR/REF","NRST","MSG","ALERTS"]
    public static let mfdKeys=["ENGINE","MAP","SAT MAP","WX SIM","TOPO","TRFC","CHKLIST","WPT","PROC","FPL","MENU","BACK"]
    public static func point(degrees:Double,radius:Double)->SIMD2<Double> {
        let a=(degrees-90)*(Double.pi/180)
        return SIMD2(radius*cos(a),radius*sin(a))
    }
    static func softkeys(_ keys:[String],rect:(Int,Int,Int,Int,Int)->Void,label:(String,Int,Int,Int)->Void) {
        rect(0,304,512,16,0x060a12);rect(0,304,512,1,0x35485f)
        for (i,k) in keys.enumerated() {
            let fraction=512.0/Double(keys.count)
            if i>0 {rect(Int(Double(i)*fraction),305,1,15,0x35485f)}
            label(k,Int((Double(i)+0.5)*fraction),310,0xcbd5e1)
        }
    }
}

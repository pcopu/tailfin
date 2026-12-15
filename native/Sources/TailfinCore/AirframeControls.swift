// Felix Yang's MIT Tailfin Cirrus and Airbus articulated rig control laws.
import Foundation

public struct AirframeControls:Sendable {
    public struct Input:Sendable {
        public let dt,elapsed,rpm,throttle,flaps,aileron,elevator,rudder:Double
        public let weather:Weather
        public let camera:FlightCameraMode
        public init(dt:Double,elapsed:Double,rpm:Double,throttle:Double,flaps:Double,
                    aileron:Double,elevator:Double,rudder:Double,weather:Weather,camera:FlightCameraMode) {
            (self.dt,self.elapsed,self.rpm,self.throttle,self.flaps,self.aileron,self.elevator,self.rudder) =
                (dt,elapsed,rpm,throttle,flaps,aileron,elevator,rudder)
            self.weather=weather;self.camera=camera
        }
    }
    public struct Effects:Sendable {
        public let bladeOpacity,blurOpacity,tail,nav,landing:Double
    }
    public private(set) var shaft=0.0,blur=0.0
    public init() {}
    public mutating func step(_ i:Input,allowFlashes:Bool=true)->Effects {
        let omega=(i.rpm/60)*Double.pi*2
        if omega.isFinite,i.dt.isFinite {
            shaft=(shaft+omega*i.dt).truncatingRemainder(dividingBy:Double.pi*2)
            blur=(blur+omega*0.21*i.dt).truncatingRemainder(dividingBy:Double.pi*2)
        }
        let fade=max(0,min(1,(i.rpm-900)/650)),norm=max(0,min(1,(i.rpm-800)/1750))
        let cockpit=i.camera == .cockpit
        let cycle=i.elapsed.truncatingRemainder(dividingBy:1.35)
        let strobe=allowFlashes && ((0..<0.055).contains(cycle) || (0.12..<0.175).contains(cycle))
        let imc=i.weather == .imcStorm
        return Effects(bladeOpacity:1-fade*(1-(cockpit ? 0.006 : 0.025)),
            blurOpacity:fade*(0.22+norm*((cockpit ? 0.31 : 0.78)-0.22)),
            tail:strobe ? (imc ? 6.2 : 4.8) : (imc ? 0.55 : 0.45),
            nav:strobe ? (imc ? 3.2 : 2.6) : (imc ? 1.35 : 1.15),
            landing:imc ? 2.8 : (i.weather == .thunderstorm || i.weather == .overcastRain || i.flaps>0.1) ? 2.2 : 0.85)
    }
    public static let cirrusNodes:Set<String> = ["Prop_Hub","Prop_BlurDisk","Aileron_L","Aileron_R","Elevator","Rudder",
                                                 "Flap_L","Flap_R","Yoke_L","Yoke_R","Throttle_Lever"]
    public func cirrus(_ name:String,rest:SIMD3<Double>,input i:Input)->SIMD3<Double>? {
        let delta:SIMD3<Double>
        switch name {
        case "Prop_Hub": delta=SIMD3(0,0,shaft)
        case "Prop_BlurDisk": delta=SIMD3(0,0,-blur)
        case "Aileron_L": delta=SIMD3(-i.aileron*0.34,0,0)
        case "Aileron_R": delta=SIMD3(i.aileron*0.34,0,0)
        case "Elevator": delta=SIMD3(i.elevator*0.18,0,0)
        case "Rudder": delta=SIMD3(0,-i.rudder*0.32,0)
        case "Flap_L","Flap_R": delta=SIMD3(-i.flaps*0.56,0,0)
        case "Yoke_L","Yoke_R": delta=SIMD3(i.elevator*0.1,0,-i.aileron*0.42)
        case "Throttle_Lever": delta=SIMD3(-(i.throttle-0.5)*0.72,0,0)
        default: return nil
        }
        return rest+delta
    }
    public func airbus(_ name:String,axis:SIMD3<Double>,input i:Input)->SIMD4<Double>? {
        let norm=sqrt(axis.x*axis.x+axis.y*axis.y+axis.z*axis.z)
        guard norm.isFinite,norm>1e-9 else {return nil}
        let axis=axis/norm,s=axis.x==0 ? 0.0 : axis.x<0 ? -1.0 : 1.0
        let theta:Double
        if name.hasPrefix("JetFlap") {theta=i.flaps*0.48*s}
        else if name.hasPrefix("JetRoll") {theta = -i.aileron*0.26}
        else if name.hasPrefix("JetPitch") {theta = -s*i.elevator*0.27}
        else {theta = -i.rudder*0.29}
        let v=axis*sin(theta/2)
        return SIMD4(v.x,v.y,v.z,cos(theta/2))
    }
    static func quaternion(_ e:SIMD3<Double>)->SIMD4<Double> {
        let c=SIMD3(cos(e.x/2),cos(e.y/2),cos(e.z/2)),s=SIMD3(sin(e.x/2),sin(e.y/2),sin(e.z/2))
        return SIMD4(s.x*c.y*c.z+c.x*s.y*s.z,c.x*s.y*c.z-s.x*c.y*s.z,
                     c.x*c.y*s.z+s.x*s.y*c.z,c.x*c.y*c.z-s.x*s.y*s.z)
    }
    static func euler(_ q:SIMD4<Double>)->SIMD3<Double> {
        let x=q.x,y=q.y,z=q.z,w=q.w
        let m13=2*(x*z+y*w),p=asin(max(-1,min(1,m13)))
        if abs(m13)<0.9999999 {
            return SIMD3(atan2(-2*(y*z-x*w),1-2*(x*x+y*y)),p,atan2(-2*(x*y-z*w),1-2*(y*y+z*z)))
        }
        return SIMD3(atan2(2*(y*z+x*w),1-2*(x*x+z*z)),p,0)
    }
}

extension AirframeMesh {
    public struct RigCoverage:Encodable,Sendable {
        public let bound:[String]
        public let absent:[String]
        public let wheelsAreStatic:Bool
    }

    public func rigCoverage(_ profile:FlightAirframe)->RigCoverage {
        let indices=rigIndices(profile)
        let actual=Set(indices.compactMap {nodeNames[$0]})
        let expected=profile == .light ? AirframeControls.cirrusNodes : Set([
            "Rotor_L","Rotor_R","JetFlapL1","JetFlapL2","JetFlapR1","JetFlapR2",
            "JetRollL3","JetRollL4","JetRollR3","JetRollR4","JetPitchL","JetPitchR","JetYaw"])
        return RigCoverage(bound:actual.sorted(),absent:expected.subtracting(actual).sorted(),wheelsAreStatic:true)
    }

    /// Match the original registry's required node sets and fail closed on
    /// incomplete, ambiguous or wrong-aircraft assets in a live switch.
    public func admitsSwitch(to profile:FlightAirframe,optics:Bool)->Bool {
        var names=[String:Int]()
        for node in nodeOrder {if let name=nodeNames[node] {names[name,default:0]+=1}}
        let required:Set<String>
        switch profile {
        case .light:
            required=AirframeControls.cirrusNodes.union(["Fuselage_Body","Canopy_Glass","MFD_PFD_Screen","MFD_Nav_Screen",
                "NavLight_Port","NavLight_Stbd","NavLight_Tail","LandingLight_L","LandingLight_R","Pilot_Eye_Anchor"])
        case .heavy:
            required=["Airframe","FlightDeck","Pilot_Eye_Anchor","Rotor_L","Rotor_R","JetFlapL1","JetFlapL2","JetFlapR1",
                "JetFlapR2","JetRollL3","JetRollL4","JetRollR3","JetRollR4","JetPitchL","JetPitchR","JetYaw"]
        }
        guard pilotEye != nil,required.allSatisfy({names[$0]==1}),rigCoverage(profile).absent.isEmpty else {return false}
        // The deck and exterior must contain real triangles, not just the
        // marker nodes used by navigation or the camera reference.
        func inGroup(_ surface:Surface,_ name:String)->Bool {
            var node:Int?=surface.node
            while let id=node {
                if nodeNames[id]==name {return true}
                node=parents[id]
            }
            return false
        }
        if profile == .heavy {
            guard surfaces.contains(where:{inGroup($0,"Airframe")}),surfaces.contains(where:{inGroup($0,"FlightDeck")})
            else {return false}
            if optics {
                return ["Panes","Readout","Lamps","Glass","Beacon","Skin","Wing"].allSatisfy { key in
                    surfaces.contains { surface in
                        surface.materialName==key && surface.airbusGroup != 0 &&
                        (key != "Panes" || surface.optics.airbusPanes) && (key != "Readout" || surface.optics.airbusReadout)
                    }
                }
            }
            return true
        }
        return surfaces.contains {inGroup($0,"Fuselage_Body")}
    }

    private func rigIndices(_ profile:FlightAirframe)->[Int] {
        var seen=Set<String>()
        return nodeOrder.filter { index in
            guard let name=nodeNames[index],restNodes[index].basis==nil,seen.insert(name).inserted else {return false}
            return profile == .light ? AirframeControls.cirrusNodes.contains(name)
                : name.hasPrefix("Rotor_") || hinges[index] != nil
        }
    }

    public func controlledPose(profile:FlightAirframe,input:AirframeControls.Input,state:AirframeControls)->[AirframeAffine]? {
        let ids=rigIndices(profile)
        guard !ids.isEmpty else {return nil}
        var nodes=restNodes
        for id in ids {
            guard let name=nodeNames[id] else {continue}
            var q=nodes[id].rotation
            let rest=AirframeControls.euler(q)
            if profile == .light,let e=state.cirrus(name,rest:rest,input:input) {q=AirframeControls.quaternion(e)}
            if profile == .heavy {
                if name.hasPrefix("Rotor_") {q=AirframeControls.quaternion(SIMD3(rest.x,rest.y,state.shaft))}
                if let h=hinges[id],let rotated=state.airbus(name,axis:h,input:input) {q=rotated}
            }
            nodes[id].rotation=q
        }
        return deformedSurfaces(nodes)
    }
}

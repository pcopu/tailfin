import Foundation
import TailfinCore

enum HangarSwitchAudit {
    struct Frame:Encodable {
        let position,velocity:[Double]
        let yaw,pitch,bank,track,elevator,aileron,rudder,load,selected,msa,effective,flaps,targetFlaps,speed,rpm,throttle:Double
        let autopilot:Bool
        init(_ f:FixedWing) {
            position=[f.position.x,f.position.y,f.position.z];velocity=[f.velocity.x,f.velocity.y,f.velocity.z]
            yaw=f.yaw;pitch=f.pitch;bank=f.bank;track=f.lateral.trackYaw;elevator=f.elevator
            aileron=f.lateral.aileron;rudder=f.lateral.rudder;load=f.load
            selected=f.selectedAltitude;msa=f.msaFloor;effective=f.effectiveAltitude
            flaps=f.flapsActual;targetFlaps=f.flapsTarget;speed=f.engine.speedMps;rpm=f.engine.rpm;throttle=f.engine.throttle;autopilot=f.autopilot
        }
    }
    struct Pair:Encodable {let before,after:Frame;let oldCamera,newCamera:Int;let newLook:CameraInput.Saved;let ground:Double}
    struct Report:Encodable {let profile:FlightAirframe;let vertices,surfaces:Int;let pilotEye:[Double];let timeline:[Pair]}
    static func run(_ hangar:LocalHangar,from:FlightAirframe,to:FlightAirframe,id:String,optics:Bool)throws->Report {
        guard from != to else {throw LocalHangar.Issue.switchIncompatible}
        let picked=try hangar.switching(to:to,id:id,optics:optics),model=picked.aircraft
        guard let eye=model.pilotEye else {throw LocalHangar.Issue.switchIncompatible}
        var results=[Pair]()
        for sample in 0..<21 {
            var initial=FixedWing(tuning:from.tuning,position:SIMD3(Double(sample*19),5000+Double(sample*20),Double(-sample*11)),
                                  yaw:Double(sample)*0.31-2.8,altitude:Double(5400+sample*95),autopilot:sample%2==0)
            initial.setFlaps(Double(sample%5)/4)
            for tick in 0..<120 {
                let manual=sample%2==1
                initial.step(.init(dt:1.0/60.0,elapsed:Double(tick)/60,weather:.goldenCumulus,
                                   roll:manual ? 0.72:0,rudder:manual ? -0.45:0,throttle:sample%3==0 ? 0.55:0),
                             ground:{_,_ in 620},surroundingPeak:{_,_,_ in 2780})
            }
            let ground=Double(900+sample),switched=initial.reattached(to.tuning,ground:ground)
            var camera=CameraInput()
            let mode=FlightCameraMode.allCases[sample%7]
            camera.select(mode,cockpitPitchDegrees:from.cockpitPitchDegrees);camera.drag(horizontal:25,vertical:-34)
            camera.select(camera.mode,cockpitPitchDegrees:to.cockpitPitchDegrees)
            results.append(.init(before:.init(initial),after:.init(switched),oldCamera:mode.rawValue,
                                 newCamera:camera.mode.rawValue,newLook:camera.saved,ground:ground))
        }
        return Report(profile:to,vertices:model.vertices.count,surfaces:model.surfaces.count,pilotEye:[eye.x,eye.y,eye.z],timeline:results)
    }
}

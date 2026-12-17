import Foundation
import TailfinCore

@main enum StrictCockpitWispsFixture {
    final class Object {}
    static func main() {
        let objects=(0..<9).map {_ in Object()}
        let ids=objects.map(ObjectIdentifier.init)
        typealias Graph=StrictRenderExposureProof.Graph
        typealias Camera=StrictRenderCameraExposure.Camera
        let textures=StrictRenderExposureProof.Textures(base:ids[2],weather:ids[3],detail:ids[4],rank:ids[5])
        let wind=SIMD2<Double>(205440,-78444),v=SIMD3<Double>(3,6,4)
        func eye(_ x:Double=11,near:Double=0.08)->Camera {
            Camera(NativeCloudCamera(eye:SIMD3(x,3800,20),right:SIMD3(1,0,0),up:SIMD3(0,1,0),
                forward:SIMD3(0,0,-1),lens:SIMD2(1.1,1.9),near:near))!
        }
        func frame(_ cam:Camera?=nil,enabled:Bool=true,cockpit:Bool=true,
                   coverage:Double=0.51,serial:UInt64=3)->Graph {
            .init(encoder:ids[6],command:ids[0],drawable:ids[1],serial:serial,textures:textures,camera:cam ?? eye(),
                settings:.init(weather:.goldenCumulus,visible:enabled,cockpit:cockpit,coverage:coverage,sun:32),
                solarAzimuth:114,effects:false,wind:wind,hero:.zero,elapsed:16)
        }
        func forward(_ g:Graph,command:ObjectIdentifier?=nil,drawable:ObjectIdentifier?=nil,
                     depth:ObjectIdentifier?=nil,detail:ObjectIdentifier?=nil,camera:Camera?=nil,missingCamera:Bool=false,
                     amount:Double=0.85,raw:Double?=nil,velocity:SIMD3<Double>?=nil,w:SIMD2<Double>?=nil,
                     elapsed:Double=16)->SIMD3<Float>? {
            StrictCockpitCloudWisps.forward(graph:g,command:command ?? ids[0],drawable:drawable ?? ids[1],
                depthOwner:depth ?? ids[0],detail:detail ?? ids[4],camera:missingCamera ? nil:(camera ?? eye()),
                cameraAmount:amount,rawAmount:raw ?? amount,velocity:velocity ?? v,wind:w ?? wind,elapsed:elapsed)
        }
        let ref=frame(),visible=SIMD3<Float>(0.6,0,0.8),still=SIMD3<Float>(-0.25,0,-0.968)
        precondition(forward(ref)==visible)
        precondition(forward(ref,amount:Double(Float(0.16).nextUp))==visible)
        precondition(forward(ref,amount:1)==visible)
        precondition(forward(ref,velocity:.zero)==still)
        precondition(forward(ref,velocity:SIMD3(-1,83,0))==still)
        precondition(forward(ref,velocity:SIMD3(-Double(1).nextUp,83,0))==SIMD3(-1,0,0))
        let bad=[
            forward(ref,amount:0.16),forward(ref,amount:Double(Float(0.16).nextDown)),forward(ref,amount:0),
            forward(ref,amount:-1),forward(ref,amount:1.001),forward(ref,amount:.nan),forward(ref,amount:.infinity),
            forward(ref,raw:0.86),forward(ref,raw:Double(0.85).nextUp),forward(ref,raw:.nan),
            forward(ref,command:ids[7]),forward(ref,drawable:ids[7]),forward(ref,depth:ids[7]),
            forward(ref,detail:ids[7]),forward(ref,camera:eye(12)),forward(ref,missingCamera:true),
            forward(ref,w:wind+SIMD2(1,0)),forward(ref,elapsed:Double(16).nextUp),
            forward(frame(enabled:false)),forward(frame(cockpit:false)),forward(frame(coverage:0.005)),
            forward(frame(coverage:0.996)),forward(frame(serial:0)),
            forward(frame(eye(near:55)),camera:eye(near:55)),
            forward(ref,velocity:SIMD3(.nan,0,3)),forward(ref,velocity:SIMD3(3,.infinity,3)),
            forward(ref,velocity:SIMD3(3,0,.infinity)),
            forward(ref,velocity:SIMD3(.greatestFiniteMagnitude,0,.greatestFiniteMagnitude))
        ]
        precondition(bad.allSatisfy {$0==nil})
        withExtendedLifetime(objects) {}
        print("{\"admissions\":6,\"refusals\":\(bad.count),\"rendered\":false}")
    }
}

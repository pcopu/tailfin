import Foundation
import TailfinCore

/// Admission for the already-ported source cockpit cloud composite only.
enum StrictCockpitCloudWisps {
    static func forward(graph:StrictRenderExposureProof.Graph,command:ObjectIdentifier,drawable:ObjectIdentifier,
                        depthOwner:ObjectIdentifier,detail:ObjectIdentifier,camera:StrictRenderCameraExposure.Camera?,
                        cameraAmount:Double,rawAmount:Double,velocity:SIMD3<Double>,wind:SIMD2<Double>,
                        elapsed:Double)->SIMD3<Float>? {
        guard graph.admitted,graph.command==command,graph.drawable==drawable,depthOwner==command,
              graph.textures.detail==detail,graph.camera==camera,graph.settings.enabled,graph.settings.cockpit,
              graph.camera.value.near==0.08,graph.wind==wind,graph.elapsed==elapsed,
              (0...1).contains(cameraAmount),rawAmount==cameraAmount,
              Float(cameraAmount)>Float(0.16),velocity.x.isFinite,velocity.y.isFinite,velocity.z.isFinite else {return nil}
        let speed=hypot(velocity.x,velocity.z)
        guard speed.isFinite else {return nil}
        return speed>1 ? SIMD3(Float(velocity.x/speed),0,Float(velocity.z/speed)):SIMD3(-0.25,0,-0.968)
    }
}

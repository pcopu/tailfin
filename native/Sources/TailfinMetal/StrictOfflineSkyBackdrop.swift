import Foundation
import TailfinCore

/// A background choice, never a visible-sky or cloud classification.
/// Uncertified rays keep the existing strict HDR background.
enum StrictOfflineSkyBackdrop {
    static func eligible(strict:Bool,hdr:Bool,paired:Bool,completeInputs:Bool,transitioning:Bool,
                         camera:NativeCloudCamera,scene:NativeCloudCamera,sky:SkyRadiance.Input,
                         planetCeiling:Double,pairCeiling:Double)->Bool {
        guard strict,hdr,paired,completeInputs,!transitioning,
              camera.eye==scene.eye,camera.right==scene.right,camera.up==scene.up,
              camera.forward==scene.forward,camera.lens==scene.lens,camera.near==scene.near,
              sky.camera==camera.eye,planetCeiling.isFinite,pairCeiling.isFinite,
              camera.eye.y>max(planetCeiling,pairCeiling),camera.lens.x>0,camera.lens.y>0,
              upward(camera) else {return false}
        return true
    }

    // The vector's unnormalized Y is affine over the rectangle. Test its
    // lowest possible corner with the same Float32 inputs as the Metal draw.
    // Refuse roundoff-sized margins, rather than promising a tangent ray.
    static func upward(_ c:NativeCloudCamera)->Bool {
        let values=[c.eye,c.right,c.up,c.forward]
        guard values.allSatisfy({$0.x.isFinite && $0.y.isFinite && $0.z.isFinite}),
              c.near.isFinite,c.near>0,c.lens.x.isFinite,c.lens.y.isFinite,
              c.lens.x>0,c.lens.y>0 else {return false}
        let forward=Float(c.forward.y)
        let halfX=abs(Float(c.right.y))/Float(c.lens.x),halfY=abs(Float(c.up.y))/Float(c.lens.y)
        let error=(abs(forward)+halfX+halfY)*(8*Float.ulpOfOne)
        let minimum=forward-halfX-halfY
        return minimum.isFinite && minimum>error
    }

    // Same actual frame palette and solar/weather coordinates, not a
    // replacement HDR graph, exposure control, or cloud representation.
    static func matches(_ sky:SkyRadiance.Input,palette:SkyLighting,sun:SIMD3<Double>,
                        wind:SIMD2<Double>,elapsed:Double)->Bool {
        sky.sun==sun && sky.wind==wind && sky.elapsed==elapsed &&
        sky.sunColor==palette.sun && sky.zenith==palette.zenith && sky.mid==palette.mid &&
        sky.horizon==palette.horizon && sky.warm==palette.warm &&
        sky.cloudTop==palette.cloudTop && sky.cloudBase==palette.cloudBase
    }
}

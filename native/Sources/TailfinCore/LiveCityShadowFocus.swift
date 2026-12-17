import Foundation

/// Pinned live terrain-world city target. Survey/formation pass their
/// original optical target rather than substituting the aircraft position.
public enum LiveCityShadowFocus {
    public static func point(aircraft:SIMD3<Double>,direction:SIMD3<Double>,opticalAim:SIMD2<Double>?=nil)->SIMD2<Double>? {
        guard [aircraft.x,aircraft.y,aircraft.z,direction.x,direction.y,direction.z].allSatisfy(\.isFinite)
        else {return nil}
        if let opticalAim {return opticalAim.x.isFinite && opticalAim.y.isFinite ? opticalAim:nil}
        let axis=hypot(direction.x,direction.z)
        let reach=min(1.47*aircraft.y,11_000,(aircraft.y*axis)/max(0.1,-direction.y))
        let point=SIMD2(aircraft.x,aircraft.z)+SIMD2(direction.x,direction.z)/max(0.68,axis)*reach
        return point.x.isFinite && point.y.isFinite ? point:nil
    }
    public static func admit(_ point:SIMD2<Double>,mesh:GroundMesh)->SIMD3<Double>? {
        guard point.x.isFinite,point.y.isFinite,let height=mesh.height(at:point),height.isFinite else {return nil}
        return SIMD3(point.x,max(0,height),point.y)
    }
}

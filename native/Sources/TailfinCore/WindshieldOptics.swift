// Portable projection and presentation-only refraction controls for MIT Tailfin.
import Foundation

public enum WindshieldOptics {
    public struct Projection:Encodable,Sendable {
        public let angles,uv:SIMD2<Double>
        public let mask:Double
    }
    public static func projection(ray:SIMD3<Double>,distance:Double,uv origin:SIMD2<Double>,normal:SIMD3<Double>,
                                  beadHeight:Double,coverage:Double,film:Double,river:Double)->Projection {
        let yaw=atan2(ray.x,-ray.z),pitch=atan2(ray.y,max(hypot(ray.x,ray.z),0.0001))
        let s=OceanSurface.smooth
        let mask=s(1.6,2.4,distance)*(1-s(1,1.13,abs(yaw)))*s(-0.3,-0.24,pitch)*(1-s(0.62,0.72,pitch))
        let flow=SIMD2(yaw*0.64,1)/hypot(yaw*0.64,1)
        let offset=coverage>0.02 ? SIMD2(-normal.x,normal.y)*0.018*beadHeight
            : SIMD2(flow.y,flow.x)*0.008*film*(river*2-1)
        let v=origin+offset
        return Projection(angles:SIMD2(yaw,pitch),uv:SIMD2(min(0.998,max(0.002,v.x)),min(0.998,max(0.002,v.y))),mask:mask)
    }
    public static func refract(scene:SIMD3<Double>,cloud:SIMD4<Double>,clouds:Bool)->SIMD3<Double> {
        guard clouds else {return scene}
        return scene*min(1,max(0,cloud.w))+SIMD3(max(0,cloud.x),max(0,cloud.y),max(0,cloud.z))
    }
    public static func blend(base:SIMD3<Double>,refracted:SIMD3<Double>,cloudAmbient:SIMD3<Double>,
                             film:Double,river:Double,ring:Double,mask:Double)->SIMD3<Double> {
        func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ w:Double)->SIMD3<Double>{a+(b-a)*w}
        let light=mix(cloudAmbient*0.3,base,0.67)
        let trail=mix(base,refracted,0.74)*(1-film*0.43)+light*(river*0.81)*film
        let filmResult=mix(base,trail,min(1,max(0,film*mask)))
        return mix(filmResult,refracted*1.04+light*0.22,min(0.6,max(0,ring*mask*0.36)))
    }
}

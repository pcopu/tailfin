// Tailfin's MIT three-band cloud reflection and projective harbor sample.
import Foundation

public enum WaterReflection {
    public struct Band:Encodable,Sendable {
        public let position:SIMD3<Double>,distance,height,blend,fade:Double
    }
    private static func dot(_ a:SIMD3<Double>,_ b:SIMD3<Double>)->Double {a.x*b.x+a.y*b.y+a.z*b.z}
    public static func direction(view:SIMD3<Double>,normal:SIMD3<Double>)->SIMD3<Double> {
        let reflected = -view + normal*(2*dot(view,normal))
        let flat=SIMD3(-view.x,view.y,-view.z)
        let r=flat+(reflected-flat)*0.49
        return r/max(1e-20,sqrt(dot(r,r)))
    }
    public static func bands(origin:SIMD3<Double>,direction rd:SIMD3<Double>,camera:SIMD3<Double>,wind:SIMD2<Double>,
                             base:Double,top:Double,far:CloudCascade,enabled:Bool)->[Band] {
        guard enabled,rd.y>0.01 else {return []}
        let k=CloudRayGeometry.curvature
        let x=origin.x-camera.x,z=origin.z-camera.z
        let start=origin+SIMD3(wind.x,(x*x+z*z)*k,wind.y)
        let b=rd.y+(x*rd.x+z*rd.z)*(2*k),a4=(rd.x*rd.x+rd.z*rd.z)*(4*k)
        return (0..<3).map {i in
            let target=base+(top-base)*(Double(i)*0.227+0.105),dh=max(0,target-start.y)
            let distance=dh*2/max(0.02,b+sqrt(b*b+a4*dh))
            let p=SIMD3(start.x+rd.x*distance,target,start.z+rd.z*distance)
            let uv=far.coordinate(p)
            let edge=max(abs(uv.x-0.5),abs(uv.y-0.5))
            let x=p.x-camera.x-wind.x,z=p.z-camera.z-wind.y
            let fade=(1-OceanSurface.smooth(0.33,0.49,edge))*(1-OceanSurface.smooth(9000,88000,distance))
            return Band(position:p,distance:distance,height:dh,blend:CloudCascade.farWeight(distanceSquared:x*x+z*z),fade:fade)
        }
    }
    public static func combine(clear:SIMD3<Double>,tint:SIMD3<Double>,lightColor:SIMD3<Double>,
        direction:SIMD3<Double>,lightDirection:SIMD3<Double>,bands:[Band],density:Double,sigma:Double,
        fields:[Double],lights:[SIMD4<Double>])->SIMD3<Double> {
        precondition(bands.count==fields.count && bands.count==lights.count)
        let sun=lightColor*(pow(max(0,dot(direction,lightDirection)),6)*1.7+0.37)
        var trans=1.0,cloud=SIMD3<Double>.zero
        for i in bands.indices {
            let band=bands[i],light=lights[i]
            let alpha=1-exp(-(fields[i]*density*sigma*band.fade*OceanSurface.smooth(0,80,band.height))*97)
            let scattered=tint*(light.z*0.64+0.36)+sun*(light.x*0.5+light.y*0.34+light.w*0.16)
            cloud+=scattered*trans*alpha
            trans*=1-alpha
        }
        return clear*trans+cloud
    }
    public static func harborCoordinates(position:SIMD3<Double>,normal:SIMD3<Double>,shore:Double)->SIMD4<Double> {
        let radius=max(30,min(250,shore*1.4))
        return SIMD4(position.x+normal.x*radius,0,position.z+normal.z*radius,1)
    }
    public static func harborProjection(screen:SIMD4<Double>,height:Double,active:Bool)->(uv:SIMD2<Double>,weight:Double) {
        let ndc=SIMD2(screen.x,screen.y)/max(0.01,screen.w)
        let uv=ndc*SIMD2(0.5,-0.5)+0.5
        let weight=active && height<24 ?
            (1-OceanSurface.smooth(0.87,0.995,max(abs(ndc.x),abs(ndc.y))))*(1-OceanSurface.smooth(5,24,height)) : 0
        return (uv,weight)
    }
    public static func harborBlend(sky:SIMD3<Double>,premultiplied:SIMD4<Double>,weight:Double)->SIMD3<Double> {
        sky+((sky*(1-premultiplied.w)+SIMD3(premultiplied.x,premultiplied.y,premultiplied.z))-sky)*weight
    }
}

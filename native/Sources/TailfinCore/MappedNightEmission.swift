// Source-equivalent land emission mix from Felix Yang's MIT Tailfin
// night-lights.ts. Imagery, mapped lanes and light kernels are caller inputs.
public enum MappedNightEmission {
    public struct Inputs:Encodable {
        public let radiance,network,road,bridge,weight,luma,chroma,gradient,slope,sun,district,white,streetKernel,windowKernel:Double
        public init(_ a:[Double]) {
            precondition(a.count==14)
            (radiance,network,road,bridge,weight,luma,chroma)=(a[0],a[1],a[2],a[3],a[4],a[5],a[6])
            (gradient,slope,sun,district,white,streetKernel,windowKernel)=(a[7],a[8],a[9],a[10],a[11],a[12],a[13])
        }
    }
    public static func evaluate(_ i:Inputs)->SIMD3<Double> {
        let warm=SIMD3(1.0,0.76,0.52)
        let settlement=max(i.radiance,smooth(0.007,0.033,i.network)*0.51)
        let strength=settlement*(1-smooth(-0.125,0.025,i.sun))*smooth(0.69,0.95,i.slope)
        let masonry=smooth(0.046,0.25,i.luma)*(1-smooth(0.24,0.58,i.chroma))
        let developed=masonry*0.61+smooth(0.018,0.12,i.gradient)*0.38+0.012
        let street=mix(SIMD3(1,0.405,0.092),warm,smooth(0.18,0.82,i.district))
        let windows=mix(warm,SIMD3(0.51,0.75,1),smooth(0.54,0.82,i.white))
        let streetLight=street*(i.streetKernel*2.45+0.036)
        let windowLight=windows*((i.windowKernel*2.2+0.024)*masonry)
        let streetTint=mix(street,SIMD3(1,0.59,0.27),i.bridge*0.78)
        let lanes=streetTint*(i.road*(i.road+0.38)*(0.55+(1.12-0.55)*i.district))
        let local=(windowLight*0.78+streetLight*0.14)*developed+lanes
        return mix((streetLight+windowLight)*developed,local,i.weight)*strength
    }
    private static func mix(_ a:SIMD3<Double>,_ b:SIMD3<Double>,_ t:Double)->SIMD3<Double> {a+(b-a)*t}
    private static func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
        let z=min(1,max(0,(x-a)/(b-a)));return z*z*(3-2*z)
    }
}

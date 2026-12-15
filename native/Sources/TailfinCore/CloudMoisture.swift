// Scalar reference for Felix Yang's MIT Tailfin cloud-scattering.ts moisture graph.
import Foundation

public struct CloudMoisture: Sendable {
    private let detail:[UInt8]
    public init(detail:[UInt8]) {
        precondition(detail.count==64*64*64*4)
        self.detail=detail
    }
    public init() { self.init(detail:CloudTextures.detailRGBA()) }

    public func density(at p:SIMD3<Double>,footprint:Double,field:SIMD4<Double>,weather:WeatherStyle)->Double {
        let layer=smooth(0.18,0.85,weather.overcastMix)
        let anvil=weather.stormDarkening*0.12*smooth(0.73,0.94,field.z)
        let flow=p*SIMD3(1-layer*0.12,1+layer*0.52+anvil,1)
        let broad=sample(flow*(1.0/2970))
        let medium=sample(rotate(flow)*(1.0/946)+(SIMD3(broad.y,broad.z,broad.w)-SIMD3(repeating:0.5))*0.13)
        var humidity=field.x-0.5+(broad.x-0.5)*0.455+(medium.x-0.5)*0.237
        if footprint<76 && humidity > -0.16 && humidity<0.42 {
            let fine=sample(SIMD3(flow.z,flow.x,flow.y)*(1.0/269)+(SIMD3(medium.y,medium.z,medium.w)-SIMD3(repeating:0.5))*0.168)
            humidity+=(fine.x-0.5)*0.138*(1-smooth(16,76,footprint))
            if footprint<23 {
                let spray=sample(rotate(SIMD3(flow.y,flow.z,flow.x))*(1.0/78)+(SIMD3(fine.y,fine.z,fine.w)-SIMD3(repeating:0.5))*0.202)
                humidity+=(spray.x-0.5)*0.076*(1-smooth(5,23,footprint))
            }
        }
        let fade=smooth(0,0.045,field.z)*(1-smooth(0.93,1,field.z))
        return smooth(-0.004,0.164,humidity)*fade*weather.densityMultiplier
    }

    func instrumentDensity(at p:SIMD3<Double>,field:SIMD4<Double>,weather:WeatherStyle)->Double {
        let raw=field.x-0.5,h=field.z
        guard raw>=(-0.264),h>0,h<1 else {return 0}
        let sheet=smooth(0.15,0.85,weather.overcastMix)
        let yScale=1+sheet*0.52+weather.stormDarkening*0.12*smooth(0.73,0.94,h)
        let flow=p*SIMD3(1-sheet*0.12,yScale,1)
        let broad=sample(flow*(1.0/2970))
        let offset=(SIMD3(broad.y,broad.z,broad.w)-SIMD3(repeating:0.5))*0.13
        let medium=sample(rotate(flow)*(1.0/946)+offset).x
        let humid=raw+(broad.x-0.5)*0.455+(medium-0.5)*0.237
        return smooth(-0.028,0.214,humid)*smooth(0,0.045,h)*(1-smooth(0.93,1,h))
    }

    private func sample(_ p:SIMD3<Double>)->SIMD4<Double> {
        func axis(_ t:Double)->(Int,Int,Double) {
            let f=(t-floor(t))*64-0.5,i=Int(floor(f))
            return ((i+64)%64,(i+65)%64,f-Double(i))
        }
        let (x,X,a)=axis(p.x),(y,Y,b)=axis(p.y),(z,Z,c)=axis(p.z)
        func texel(_ x:Int,_ y:Int,_ z:Int)->SIMD4<Double> {
            let i=((z*64+y)*64+x)*4
            return SIMD4(Double(detail[i]),Double(detail[i+1]),Double(detail[i+2]),Double(detail[i+3]))/255
        }
        func mix(_ a:SIMD4<Double>,_ b:SIMD4<Double>,_ w:Double)->SIMD4<Double> {a+(b-a)*w}
        func layer(_ z:Int)->SIMD4<Double> {mix(mix(texel(x,y,z),texel(X,y,z),a),mix(texel(x,Y,z),texel(X,Y,z),a),b)}
        return mix(layer(z),layer(Z),c)
    }

    private func rotate(_ p:SIMD3<Double>)->SIMD3<Double> {
        SIMD3(p.x*0.8-p.z*0.6,p.x*0.36+p.y*0.8+p.z*0.48,p.x*0.48-p.y*0.6+p.z*0.64)
    }
    private func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {let t=min(1,max(0,(x-a)/(b-a)));return t*t*(3-2*t)}
}

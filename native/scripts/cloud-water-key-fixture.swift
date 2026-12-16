import Foundation
import TailfinCore

@main struct SourceCloudReflectionFixture {
    struct Report:Encodable {
        let sourceKey:String
        let ray,key,color,clear,tint,result:[Double]
        let extinction:[Double],light:[[Double]]
    }
    static func v(_ x:SIMD3<Double>)->[Double] {[x.x,x.y,x.z]}
    static func main() throws {
        let focus=SIMD2(1000.0,-2000),view=SIMD3(1000.0,1100,-2000)
        let far=CloudCascade(layout:.far,focus:focus,cloudBase:2400,cloudTop:6800)
        let clear=SIMD3(0.005,0.007,0.012),tint=SIMD3(0.018,0.025,0.044)
        let solarColor=SIMD3(0.055,0.032,0.015)
        var output=[Report]()
        for el in [-22.0,-11,-9,-7,-5,-4.0001,-4,4,14] {
            let sun=Daylight.direction(for:SIMD2(el,238))
            let key=CloudVolumeKey.originalNight(elevation:el)
            let direction=key?.direction ?? sun,color=key?.color ?? solarColor
            for i in 0..<72 {
                let angle=Double(i)*Double.pi/36
                for uphill in [0.007,0.021,0.29,0.65] {
                    let horizontal=sqrt(1-uphill*uphill)
                    let ray=SIMD3(cos(angle)*horizontal,uphill,sin(angle)*horizontal)
                    let bands=WaterReflection.bands(origin:SIMD3(1800,0,-1500),direction:ray,
                        camera:view,wind:SIMD2(125,-300),base:2400,top:6800,far:far,enabled:true)
                    let density=0.018,sigma=1.29
                    let fields=[0.55,0.27,0.81].prefix(bands.count)
                    let light=[SIMD4(0.31,0.67,0.82,0.54),SIMD4(0.51,0.92,0.74,0.38),SIMD4(0.75,0.42,0.62,0.81)]
                        .prefix(bands.count)
                    let ext=zip(fields,bands).map {$0*density*sigma*$1.fade*OceanSurface.smooth(0,80,$1.height)}
                    let rgb=WaterReflection.combine(clear:clear,tint:tint,lightColor:color,direction:ray,lightDirection:direction,
                             bands:bands,density:density,sigma:sigma,fields:Array(fields),lights:Array(light))
                    output.append(.init(sourceKey:key==nil ? "sun":"moon",ray:v(ray),key:v(direction),color:v(color),
                        clear:v(clear),tint:v(tint),result:v(rgb),extinction:ext,light:light.map {[$0.x,$0.y,$0.z,$0.w]}))
                }
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(output))
    }
}

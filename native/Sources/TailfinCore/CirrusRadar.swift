// MIT Tailfin: src/avionics/synthetic-vision.ts, simulated cloud density radar.
import Foundation

public struct CirrusRadar: Sendable {
    public static let size=64,radius=35*1852.0
    public struct Image:Sendable {
        public let center:SIMD2<Double>,pixels:[UInt8]
        public func at(world:SIMD2<Double>)->SIMD4<UInt8>? {
            let p=(world-center)/CirrusRadar.radius
            guard abs(p.x)<1,abs(p.y)<1 else {return nil}
            let x=Int((p.x+1)*32),y=Int((p.y+1)*32),i=(y*64+x)*4
            guard pixels[i+3]>0 else {return nil}
            return SIMD4(pixels[i],pixels[i+1],pixels[i+2],pixels[i+3])
        }
    }
    private var row=0
    private var nextScan=0.0,lastElapsed=0.0
    private var center=SIMD2<Double>.zero, weather:Weather?,location:String?
    private var pixels=[UInt8](repeating:0,count:64*64*4)
    public init() {}
    public mutating func step(position:SIMD2<Double>,elapsed:Double,weather:Weather,location:String?,
                              density:((SIMD3<Double>)->Double)?)->Image? {
        guard let density else {self=Self();return nil}
        if elapsed<lastElapsed || weather != self.weather || location != self.location || hypot(position.x-center.x,position.y-center.y)>1500 {
            row=0;nextScan=0;center=position;self.weather=weather;self.location=location
            pixels=[UInt8](repeating:0,count:64*64*4)
        }
        lastElapsed=elapsed
        let style=weather.style
        guard style.rainIntensity>0 else {return nil}
        if elapsed>=nextScan {
            let height=style.cloudBase+(style.cloudTop-style.cloudBase)*0.34
            func clamp(_ x:Double)->Double { max(0,min(1,x)) }
            for j in row..<(row+4) {for i in 0..<64 {
                let x=(Double(i)+0.5-32)/32,z=(Double(j)+0.5-32)/32
                let sq=x*x+z*z
                if sq>1 {continue}
                let strength=density(SIMD3(center.x+x*Self.radius,height,center.y+z*Self.radius))*style.rainIntensity
                guard strength.isFinite else {self=Self();return nil}
                let offset=(j*64+i)*4
                pixels[offset]=strength<0.42 ? 29 : 247
                pixels[offset+1]=strength<0.78 ? 211 : 57
                pixels[offset+2]=strength>0.94 ? 210 : 55
                pixels[offset+3]=UInt8((116*clamp((strength-0.08)*2)*clamp((1-sq)*5)).rounded(.toNearestOrEven))
            }}
            row=(row+4)%64
            if row==0 {nextScan=elapsed+0.65}
        }
        return Image(center:center,pixels:pixels)
    }
}

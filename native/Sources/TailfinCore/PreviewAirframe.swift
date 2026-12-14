// First-party development silhouettes. Not based on the upstream model files.
import Foundation

public enum PreviewAirframe {
    public static func make(_ profile: FlightAirframe) -> [AirframeMesh.Vertex] {
        let heavy = profile == .heavy
        let s: Float = heavy ? 5.6 : 1
        let bodyColor=SIMD4<Float>(0.76,0.81,0.86,1)
        let wingColor=SIMD4<Float>(0.48,0.57,0.7,1)
        let glass=SIMD4<Float>(0.10,0.19,0.31,1)
        let accent=SIMD4<Float>(0.87,0.29,0.14,1)
        var result=[AirframeMesh.Vertex]()
        func triangle(_ a:SIMD3<Float>,_ b:SIMD3<Float>,_ c:SIMD3<Float>,_ color:SIMD4<Float>) {
            let u=b-a,v=c-a
            let n=SIMD3(u.y*v.z-u.z*v.y,u.z*v.x-u.x*v.z,u.x*v.y-u.y*v.x)
            let size=sqrt(n.x*n.x+n.y*n.y+n.z*n.z)
            guard size > 0 else { return }
            for p in [a,b,c] { result.append(.init(position:p*s,normal:n/size,color:color)) }
        }
        // Circular stations retain a recognizable silhouette at distant chase ranges.
        let stations: [(z:Float,width:Float,height:Float)] = [
            (-4.4,0.095,0.11),(-3.6,0.57,0.64),(-2.2,0.76,0.8),(2.7,0.66,0.67),(4.8,0.09,0.13)
        ]
        func station(_ index:Int,_ segment:Int)->SIMD3<Float> {
            let t=Float(segment%12)*Float.pi/6, f=stations[index]
            return SIMD3(cos(t)*f.width,sin(t)*f.height,f.z)
        }
        for j in 0 ..< (stations.count-1) {
            for i in 0..<12 {
                let a=station(j,i),b=station(j,i+1),c=station(j+1,i+1),d=station(j+1,i)
                let pigment = j==1 && (1...4).contains(i) ? glass : bodyColor
                triangle(a,b,c,pigment)
                triangle(a,c,d,pigment)
            }
        }
        for i in 0..<12 {
            triangle(SIMD3(0,0,stations[0].z),station(0,i+1),station(0,i),bodyColor)
            let tail=stations.count-1
            triangle(SIMD3(0,0,stations[tail].z),station(tail,i),station(tail,i+1),bodyColor)
        }
        func twoSided(_ a:SIMD3<Float>,_ b:SIMD3<Float>,_ c:SIMD3<Float>,_ d:SIMD3<Float>,_ tint:SIMD4<Float>) {
            triangle(a,b,c,tint); triangle(a,c,d,tint)
            triangle(c,b,a,tint); triangle(d,c,a,tint)
        }
        for side:Float in [-1,1] {
            let tip:Float=heavy ? 6.5 : 5.85
            twoSided(SIMD3(side*0.4,-0.10,-1.75),SIMD3(side*tip,0.24,0.25),
                SIMD3(side*tip,0.20,0.91),SIMD3(side*0.4,-0.12,1.30),wingColor)
            twoSided(SIMD3(0,0.25,3.16), SIMD3(side*2.22,0.36,3.81),
                SIMD3(side*2.22,0.36,4.28),SIMD3(0,0.23,4.53),wingColor)
        }
        twoSided(SIMD3(0,0.56,2.62),SIMD3(0,2.08,3.79),
                 SIMD3(0,2.02,4.48),SIMD3(0,0.19,4.62),accent)
        return result
    }
}

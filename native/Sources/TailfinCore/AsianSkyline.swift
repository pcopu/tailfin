import Foundation

enum AsianSkyline {
    typealias Point=SIMD3<Double>
    private static let aluminium=0xb6c3c9
    private static func bevel(_ y:Double,_ w:Double,_ d:Double,_ c:Double)->[Point] {
        [Point(-w+c,y,-d),Point(w-c,y,-d),Point(w,y,-d+c),Point(w,y,d-c),
         Point(w-c,y,d),Point(-w+c,y,d),Point(-w,y,d-c),Point(-w,y,-d+c)]
    }
    static func make(_ id:CityLandmark)->[VectorBuildingMesh.Vertex] {
        let taipei=id == .taipei
        var a=BridgeArchitecture(angle:taipei ? 0.037:0.387,datum:0,base:taipei ? SIMD2(40,-20):SIMD2(-22,49))
        func uprights(_ lo:[Point],_ hi:[Point],_ w:Double,_ paint:Int) {
            for i in lo.indices {a.beam(lo[i],hi[i],w,paint)}
        }
        if taipei {
            let glass=0x28645f,edge=0x649695,trim=0x89b3af
            func floors(_ low:Double,_ high:Double,_ r0:Double,_ r1:Double,_ n:Int) {
                func section(_ i:Int)->[Point] {
                    let r=r0+(r1-r0)*Double(i)/Double(n)
                    return bevel(low+(high-low)*Double(i)/Double(n),r,r,r*0.14)
                }
                for i in 0..<n {a.between(section(i),section(i+1),i%2 != 0 ? 0x336b69:glass,level:0,caps:i==n-1)}
                uprights(section(0),section(n),1.45,edge)
            }
            floors(-12,92,33,24,20)
            for i in 0..<8 {
                let h=92+Double(i)*37.25,w=27.3-Double(i)*0.19
                floors(h,h+34,21.2,w,8)
                a.between(bevel(h+34,w,w,4),bevel(h+35.4,w+0.85,w+0.85,3.6),trim)
                a.between(bevel(h+35.4,w,w,3.6),bevel(h+37.25,21.2,21.2,3.4),0x223e40)
                for x in [-1.0,1.0] {for z in [-1.0,1.0] {
                    a.beam(Point(x*(w-3),h+30,z*(w-3)),Point(x*w,h+39,z*w),2.3,edge)
                    if i==0 {a.box(x*23.3,z*23.3,77,102,4.1,4.1,0xa78956)}
                }}
            }
            floors(390,436,10,12,9)
            a.box(0,0,436,439,25,25,0xf4d296,level:-2)
            a.box(0,0,439,449,15,15,edge)
            let heights:[(Double,Double,Int,Double?)]=[(449,6,0,nil),(461,5,trim,nil),(490,1.8,edge,nil),
                                                     (506,1.1,aluminium,nil),(508,0.95,0xff4535,-2)]
            for i in 1..<heights.count {
                let (h0,r0,_,_)=heights[i-1],(h,r,paint,level)=heights[i]
                let lo=a.ring(0,0,h0,r0,12),hi=a.ring(0,0,h,r,12)
                a.between(lo,hi,paint,level:level,caps:i==heights.count-1)
            }
        } else {
            func section(_ y:Double,_ w:Double)->[Point] {bevel(y,w,w*1.08,0.44*w)}
            let levels:[(Double,Double)]=[(-10,30),(237,30),(310,29.3),(370,27),(389,24),(400,19.5),(406,14.6)]
            for i in 1..<levels.count {
                let (y0,w0)=levels[i-1],(y1,w1)=levels[i],lo=section(y0,w0),hi=section(y1,w1)
                a.between(lo,hi,0x416276)
                uprights(lo,hi,1.15,0x9fb8c7)
                for k in hi.indices {a.beam(hi[k],hi[(k+1)%8],1.14,aluminium)}
            }
            for i in 0..<8 {
                let theta=Double.pi*Double(i)*0.25
                func point(_ h:Double,_ w:Double)->Point {Point(w*cos(theta),h,w*sin(theta))}
                a.beam(point(361,29.5),point(415.8,18.5),2.5,0xe0f0ff,2.3,level:-2)
            }
        }
        return a.vertices
    }
}

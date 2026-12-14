import Foundation

enum PetronasMesh {
    typealias Point=SIMD3<Double>
    static func make()->[VectorBuildingMesh.Vertex] {
        var a=BridgeArchitecture(angle:-0.709,datum:0,base:SIMD2(-15,-56))
        let steel=0xb9c6c9,glass=0x446174,aluminium=0xb6c3c9
        let terraces:[(Double,Double)]=[(-10,32),(225,32),(228,29),(269,29),(272,25),(311,25),(315,21),
            (341,21),(344,18),(370,18),(373,15),(386,15),(390,13),(397,13),(402,11),(411,9)]
        func spire(_ x:Double,_ z:Double,_ sections:[(Double,Double,Int,Double?)]) {
            for i in 1..<sections.count {
                let (h0,r0,_,_)=sections[i-1],(h1,r1,color,level)=sections[i]
                let lo=a.ring(x,z,h0,r0,16),hi=a.ring(x,z,h1,r1,16)
                a.between(lo,hi,color,level:level,caps:i==sections.count-1)
            }
        }
        for sign in [-1.0,1.0] {
            let x=sign*53.4
            func profile(_ y:Double,_ r:Double)->[Point] {
                (0..<48).map { i in
                    let angle=Double.pi*Double(i)/24
                    let radius=r*[1,0.915,0.891,0.936,0.891,0.915][i%6]
                    return Point(x+cos(angle)*radius,y,sin(angle)*radius)
                }
            }
            for i in 1..<terraces.count {
                let (y0,r0)=terraces[i-1],(y1,r1)=terraces[i]
                let n=max(1,Int(((y1-y0)/8.5).rounded()))
                func level(_ j:Int)->[Point] {
                    profile(y0+(y1-y0)*Double(j)/Double(n),r0+(r1-r0)*Double(j)/Double(n))
                }
                for j in 0..<n {
                    let lo=level(j),hi=level(j+1)
                    if n==1 {a.between(lo,hi,steel,level:i>9 ? -2:0,caps:false)}
                    else {
                        let top=profile(hi[0].y-1.28,r0)
                        a.between(lo,top,glass,level:0,caps:false)
                        a.between(top,hi,0x9eafb8,level:0,caps:false)
                    }
                }
                let lo=a.ring(x,0,y0,r0,8),hi=a.ring(x,0,y1,r1,8)
                for j in lo.indices {a.beam(lo[j],hi[j],1.19,steel)}
            }
            spire(sign*83,6,[(-12,14,0,nil),(190,14,glass,nil),(194,13,steel,nil),(228,12,glass,nil),
                             (233,11,steel,nil),(254,10,glass,nil),(255,10,steel,nil)])
            spire(x,0,[(410,9,0,nil),(416,7,steel,nil),(421,5,aluminium,-2),(429,3.4,glass,nil),
                       (432,4.1,steel,nil),(439,1.7,aluminium,-2),(450,1.1,steel,nil),(451.9,0.9,0xff4535,-2)])
            for z in [-3.0,3.0] {a.beam(Point(x*0.56,125,z),Point(sign*1.2,169,z),1.75,steel)}
        }
        a.box(0,0,168,178,59,9.6,0x334e5e)
        for h in [168.0,173,178] {a.box(0,0,h,h+1.23,60,10.5,aluminium)}
        return a.vertices
    }
}

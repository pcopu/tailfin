import Foundation

enum SpaceNeedleMesh {
    typealias Point=SIMD3<Double>
    static func make()->[VectorBuildingMesh.Vertex] {
        var a=BridgeArchitecture(angle:-0.17,datum:0,base:SIMD2(17,25))
        let white=0xe8e5dd,truss=0xc9ced1,glass=0x264657,beacon=0xff3826,gilded=0xfedea4
        let tau=Double.pi*2
        func spire(_ profile:[(Double,Double,Int,Double?)],_ sides:Int=12) {
            for i in 1..<profile.count {
                let (lo,r,_,_)=profile[i-1],(hi,w,paint,level)=profile[i]
                let bottom=a.ring(0,0,lo,r,sides),top=a.ring(0,0,hi,w,sides)
                a.between(bottom,top,paint,level:level,caps:i==profile.count-1)
            }
        }
        spire([(-5,8,0,nil),(8,7.5,white,nil),(10,8.5,glass,nil),(12,5.4,white,nil),
               (137,4.4,glass,nil),(144,8,white,nil)])
        for k in 0..<3 {
            let theta=Double(k)*tau/3,c=cos(theta),s=sin(theta)
            func point(_ y:Double,_ r:Double,_ w:Double)->Point {Point(r*c-w*s,y,r*s+w*c)}
            for side in [-1.0,1.0] {
                func leg(_ j:Int)->Point {
                    point(Double(j*9-3),6.5+0.0013*pow(Double(j*9-84),2),side*(1.4+0.024*Double(abs(84-j*9))))
                }
                for j in 0..<16 {
                    a.beam(leg(j),leg(j+1),1.35,white,1.65)
                    if j>0 && j%2==0 {a.beam(leg(j),point(Double(j*9-3),4,0),0.92,white)}
                }
            }
            a.beam(point(-4,4.6,0),point(143,4.6,0),1.6,white)
        }
        for h in [32.0,98.0] {
            let lo=a.ring(0,0,h,9.5,12),hi=a.ring(0,0,h+1.4,9.5,12)
            a.between(lo,hi,white)
        }
        spire([(135,7,0,nil),(143,20,white,nil),(144,22,truss,nil),(146.8,22.9,glass,nil),
               (148.3,23,white,nil),(152,18,truss,nil),(154,20,glass,nil),(155,21,gilded,-2),
               (158,13,white,nil),(162,8,white,nil),(167,7.5,glass,nil),(169,4,white,nil),
               (182.5,0.6,truss,nil),(184.4,0.65,beacon,-2)],36)
        for i in 0..<24 {
            let theta=Double(i)*tau/24
            a.beam(Point(7*cos(theta),135,7*sin(theta)),Point(22*cos(theta),144,22*sin(theta)),0.6,truss)
        }
        return a.vertices
    }
}

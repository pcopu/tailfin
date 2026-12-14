import Foundation

enum ObservationTowers {
    typealias Point=SIMD3<Double>
    typealias Ring=(Double,Double,Int,Double?)
    private static let truss=0xc9ced1,glass=0x264657,beacon=0xff3826,gilded=0xfedea4,tau=Double.pi*2
    static func make(_ id:CityLandmark)->[VectorBuildingMesh.Vertex] {
        var a=BridgeArchitecture(angle:id == .cnTower ? 0.17:-0.12,datum:0,base:id == .cnTower ? SIMD2(20,20):SIMD2(-40,15))
        func spire(_ profile:[Ring],_ sides:Int) {
            for i in 1..<profile.count {
                let (lo,r,_,_)=profile[i-1],(hi,w,paint,level)=profile[i]
                let bottom=a.ring(0,0,lo,r,sides),top=a.ring(0,0,hi,w,sides)
                a.between(bottom,top,paint,level:level,caps:i==profile.count-1)
            }
        }
        if id == .cnTower {
            let stone=0xbbb7ad
            spire([(-8,16,0,nil),(313,8.7,stone,nil),(379,8.7,stone,nil),(444,6.21,stone,nil)],16)
            for i in 0..<3 {
                let theta=tau*Double(i)/3,c=theta+Double.pi/3
                func point(_ y:Double,_ r:Double)->Point {Point(r*cos(theta),y,r*sin(theta))}
                a.beam(point(-8,15),point(315,8.6),10.2,stone)
                a.beam(Point(16*cos(c),0,16*sin(c)),Point(8.2*cos(c),313,8.2*sin(c)),3.4,glass)
            }
            spire([(313,12,0,nil),(329,23,0xadb6ba,nil),(340,26,truss,nil),(343,28,glass,nil),
                   (345,28,0xf95d46,-2),(352,28.2,glass,nil),(354,28.5,truss,nil),(356,24,truss,nil),
                   (363,23,0x677780,nil),(369,25,truss,nil),(371,12,truss,nil)],36)
            spire([(438,6.8,0,nil),(445,11.6,truss,nil),(448,12.2,glass,nil),(451,12.6,0xe57559,-2),
                   (455,6.1,stone,nil),(479,5.8,truss,nil),(501,4.4,0xce4e3f,nil),(521,3.7,truss,nil),
                   (536,2.8,0xce4e3f,nil),(551,1.4,truss,nil),(553.33,1.3,beacon,-2)],20)
        } else {
            func section(_ j:Int,_ k:Int)->Point {
                let t=Double(j)/22, angle=Double(k)*tau/12,theta=Double(k/4)*tau/3
                let s=Double(k%4)/4,p=min(1,t*1.6),r=15+24*pow(1-t,2.28)
                return Point(r*(p*cos(angle)+(1-p)*((1-s)*cos(theta)+s*cos(theta+tau/3))),
                             450*t-3*(1-t),
                             r*(p*sin(angle)+(1-p)*((1-s)*sin(theta)+s*sin(theta+tau/3))))
            }
            for j in 0..<22 {for k in 0..<12 {
                let p=section(j,k)
                a.beam(p,section(j+1,k),k%4==0 ? 2.3:1.15,truss)
                a.beam(p,section(j,k+1),0.87,truss)
                a.beam(section(j,k+j%2),section(j+1,k+1-j%2),0.92,truss)
                if j%5==0 && k%4==0 {a.beam(p,section(j+1,k),0.97,0x82d6ee,2.62,level:-2)}
            }}
            spire([(-12,9.2,0,nil),(330,8.5,0x778695,nil),(350,8.5,truss,nil),(458,7.5,0x718798,nil)],18)
            spire([(317,16,0,nil),(336,30,truss,nil),(340,31,glass,nil),(342,31.5,truss,nil),(345,32,glass,nil),
                   (346,32.5,gilded,-2),(350,33.7,glass,nil),(352,34,truss,nil),(356,17,truss,nil)],32)
            spire([(428,14,0,nil),(439,21.8,truss,nil),(447,23,glass,nil),(451,23.8,0x93cee5,-2),(454,20,truss,nil),
                   (456,15,truss,nil),(470,13,0x7a898e,nil),(481,9.6,truss,nil),(495,9,glass,nil),(515,8.7,truss,nil),
                   (527,7.4,0x8e9ca0,nil),(558,5.6,truss,nil),(602,3.7,truss,nil),(625,2.8,truss,nil),(631,2.1,0x8598a6,nil),(634,1.9,beacon,-2)],24)
            for y in [504.0,526,543,563,581,600] {
                let r=10.1-(y-500)*0.055
                for p in a.ring(0,0,y,r,12) {a.beam(p,Point(p.x,y+3,p.z),1.6,truss)}
            }
        }
        return a.vertices
    }
}

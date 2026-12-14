import Foundation

/// Tailfin's pinned Golden Gate deck sections and procedural engineering detail.
enum GoldenGateBridgeMesh {
    typealias Point=SIMD3<Double>
    static let span=2737.0
    private static let halfSuspension=983.0,halfMain=640.0

    static func section(_ station:Double,_ offset:Double=0,_ dy:Double=0)->Point {
        let south=station>0,sign=south ? 1.0:-1.0,d=abs(station)
        let straight=south ? 1160.0:1180.0,radius=south ? 332.0:306.0
        let bend=max(0,d-straight)/radius,c=cos(bend),s=sin(bend)
        let t=min(1,d/halfSuspension),approach=max(0,d-halfSuspension)/(span*0.5-halfSuspension)
        let y=77-(south ? 10.2:5.9)*t*t+(south ? -13.2:2.55)*approach
        return Point(sign*radius*(1-c)+offset*c,y+dy,sign*(min(d,straight)+radius*s)-offset*s)
    }

    /// Source's 149 end points on the road-mask stroke.
    static let approach=(-75...73).map {station -> SIMD2<Double> in
        let p=section(Double(station)*span/144)
        return SIMD2(p.x,p.z)
    }
    static func coversDeck(_ p:SIMD2<Double>,width:Double)->Bool {
        let start=approach[0],finish=approach[approach.count-1],r=width*0.5
        guard p.y>=start.y-r,p.y<=finish.y+r,abs(p.x)<160 else {return false}
        var lo=0,hi=approach.count-1
        while lo+1<hi {let mid=(lo+hi)/2;if approach[mid].y<=p.y {lo=mid} else {hi=mid}}
        for i in max(0,lo-3)...min(approach.count-2,lo+3) {
            let a=approach[i],s=approach[i+1]-a,d=p-a
            let length=s.x*s.x+s.y*s.y
            let u=(d.x*s.x+d.y*s.y)/length
            if (i==0 && u<0) || (i==approach.count-2 && u>1) {continue}
            let diff=d-s*min(1,max(0,u))
            if diff.x*diff.x+diff.y*diff.y<=r*r {return true}
        }
        return false
    }

    static func build(_ shape:inout BridgeArchitecture) {
        let vermilion=0xc7472f,cablePaint=0xdd6142,concrete=0xa99a83
        let half=span/2
        for i in -75..<73 {
            let a=Double(i)*half/72,b=Double(i+1)*half/72
            func ribbon(_ x0:Double,_ y0:Double,_ x1:Double,_ y1:Double,_ color:Int) {
                shape.face(section(a,x0,y0),section(b,x0,y0),section(b,x1,y1),section(a,x1,y1),color)
            }
            ribbon(-9.6,0,9.6,0,0x595755)
            ribbon(-0.19,0.1,0.19,0.1,0xe1b259)
            for x in [-6.4,-3.2,3.2,6.4] {
                let tip=a+(b-a)*0.38
                shape.face(section(a,x-0.09,0.05),section(tip,x-0.09,0.05),
                           section(tip,x+0.09,0.05),section(a,x+0.09,0.05),0xd9d8d1)
            }
            ribbon(13.5,-1.4,-13.5,-1.4,0x713321)
            for side in [-1.0,1.0] {
                let x=13.5*side
                ribbon(9.6*side,0,x,0.24,0xb69c87)
                ribbon(x,-1.4,x,1.65,vermilion)
                shape.beam(section(a,x,-8.8),section(b,x,-8.8),1.1,vermilion)
                let diagonal=i%2 != 0 ? -8.8:-1.1
                shape.beam(section(a,x,diagonal),section(b,x,-9.9-diagonal),0.94,vermilion)
                shape.beam(section(a,x,-8.8),section(a,x,0.15),0.82,vermilion)
                if i%3==0 {
                    let p=section(a,x,0)
                    shape.box(p.x,p.z,p.y,p.y+4.2,0.35,0.35,vermilion)
                    shape.box(p.x,p.z,p.y+4.2,p.y+5.1,1.3,1.4,0xffcf91,level:-3)
                }
            }
        }
        for side in [-1.0,1.0] {
            let z=side*halfMain
            shape.box(0,z,-15,15,61,37,0x938d83)
            for x in [-15.0,15.0] {
                shape.box(x,z,10,75,8,15,vermilion)
                shape.box(x,z,75,226.6,6,10,vermilion)
                shape.box(x,z,226,229,3,4,0xfe3a1b,level:-3)
            }
            for y in [24.0,49,66,102,131,163,193,222] {shape.box(0,z,y-2.6,y+2.6,30,6,vermilion)}
            let end=side*halfSuspension,h=section(end).y
            shape.box(0,end,-7,h-2,35,19,concrete)
            for x in [-15.6,15.6] {
                shape.box(x,end,h-6,h+11,4,17,concrete)
                shape.box(x,end,h+11,h+13,4.6,18,0xcbb89d)
            }
            for x in [-13.6,13.6] {
                func cable(_ d:Double)->Point {
                    Point(x,d<=halfMain ? 87+139*pow(d/halfMain,2):h+9+(217-h)*pow((halfSuspension-d)/343,1.73),side*d)
                }
                for j in 0..<52 {
                    let a=j<34 ? Double(j*640)/34:640+Double((j-34)*343)/18
                    let b=j<34 ? Double((j+1)*640)/34:640+Double((j-33)*343)/18
                    shape.beam(cable(a),cable(b),1.03,cablePaint)
                    if j != 34 && (j>0 || side>0) {shape.beam(section(a*side,x,0),cable(a),0.36,vermilion)}
                }
            }
            let spans:[Double]=side<0 ? [1030,1080,1132,1185,1238,1291,1344,1377]:[1187,1240,1293,1335]
            for d in spans {
                func at(_ x:Double,_ y:Double)->Point {section(side*d,x,y)}
                let base=side<0 ? -61.0:-67.0
                for x in [-11.0,11.0] {
                    shape.beam(at(x,base),at(x,-7),2.4,vermilion,4)
                    shape.beam(at(x,base),at(-x,-7),1.2,vermilion)
                }
                shape.beam(at(-14,-8),at(14,-8),3,vermilion,7)
            }
        }
        shape.box(0,1133,-2,50,30,97,concrete)
        shape.box(0,1133,49,52,34,101,0xb5aa97)
        shape.box(0,1081,-3,61,35,13,concrete)
        for x in [-15.0,15.0] {
            for i in 0..<7 {
                shape.box(x,Double(1093+i*14),-2,49,2.4,2.6,0xb4a894)
                shape.box(x,Double(1093+i*14),47,52.5,3.6,4,0xbeb29e)
            }
        }
        for x in [-11.6,11.6] {
            func arch(_ i:Int)->Point {Point(x,55-31*pow(Double(i-8)/8,2),983+Double(98*i)/16)}
            for i in 0..<16 {
                let p=arch(i)
                shape.beam(p,arch(i+1),2.4,vermilion)
                if i%2==0 {shape.beam(p,section(p.z,x,-7),1.2,vermilion)}
            }
        }
    }
}

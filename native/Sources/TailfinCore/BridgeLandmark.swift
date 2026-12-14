import Foundation

public enum BridgeLandmark:String,CaseIterable,Sendable {
    case brooklyn,towerBridge,harbour,gate

    public struct Placement:Sendable {
        public let coordinates:SIMD2<Double>
        public let angle,span,width,padding:Double
    }
    public var placement:Placement {
        switch self {
        case .brooklyn: return .init(coordinates:BrooklynBridgeMesh.location,angle:BrooklynBridgeMesh.angle,
                                     span:BrooklynBridgeMesh.span,width:BrooklynBridgeMesh.width,padding:600)
        case .towerBridge: return .init(coordinates:SIMD2(51.505515,-0.075367),angle:0.394,span:278,width:29,padding:200)
        case .gate: return .init(coordinates:SIMD2(37.820107,-122.47861),angle:-0.0922,span:GoldenGateBridgeMesh.span,width:55,padding:1480)
        case .harbour: return .init(coordinates:SIMD2(-33.85228,151.21067),angle:0.482,span:835,width:106,padding:520)
        }
    }
    public func coversDeck(_ point:SIMD2<Double>)->Bool {
        let p=placement,c=cos(p.angle),s=sin(p.angle)
        let local=SIMD2(point.x*c+point.y*s,point.y*c-point.x*s)
        if self == .gate {return GoldenGateBridgeMesh.coversDeck(local,width:p.width)}
        return abs(local.x)<=p.width*0.5 && abs(local.y)<=p.span*0.5
    }
    public func mesh(origin:SIMD2<Double> = .zero)->[VectorBuildingMesh.Vertex] {
        if self == .brooklyn {return BrooklynBridgeMesh.make(origin:origin)}
        var a=BridgeArchitecture(angle:placement.angle)
        switch self {
        case .brooklyn:break
        case .towerBridge:Self.tower(&a)
        case .harbour:Self.sydney(&a)
        case .gate:GoldenGateBridgeMesh.build(&a)
        }
        return a.translated(origin)
    }

    private typealias Point=SIMD3<Double>

    private static func tower(_ a:inout BridgeArchitecture) {
        let stone=0xb5aa98,slate=0x3a4e56,blue=0x3b8ab6,tracery=0xdddfd5,light=0xffdd9d
        func pyramid(_ x:Double,_ z:Double,_ y:Double,_ h:Double,_ w:Double,_ r:Double) {
            a.between(a.ring(x,z,y,w,4,Double.pi/4),a.ring(x,z,y+h,r,4,Double.pi/4),slate)
        }
        for side in [-1.0,1.0] {
            let z=side*41
            a.box(0,z,-6,8,32,20,0x7e7467)
            a.box(0,z,7.5,10,31,19,stone)
            a.box(0,z,34,48,20.4,10.2,stone)
            a.box(0,z,46.5,47.5,22.3,11,tracery)
            pyramid(0,z,48,15,11.1,0.99)
            a.box(0,z,62.5,65,1,1,light,level:-3)
            a.box(0,side*137,-6,20,25,13,stone)
            a.box(0,side*137,20,22,27,15,tracery)
            for x in [-1.0,1.0] {
                a.box(x*10.6,z,8,48,5.8,12.5,stone)
                a.box(x*10.6,z,24,25.3,6.6,13.7,tracery)
                a.box(x*10.6,z,41,42.3,6.6,13.7,tracery)
                for dz in [-1.0,1.0] {
                    let tx=x*10.2,tz=z+dz*5.2
                    a.box(tx,tz,10,47.4,4.7,4.7,stone)
                    a.box(tx,tz,46.5,49,5.62,5.62,tracery)
                    pyramid(tx,tz,49,8.5,4.15,0.38)
                    a.box(tx,tz,57,59.4,0.64,0.64,light,level:-3)
                    a.beam(Point(x*8.75,26,tz),Point(0,35.1,tz),2.36,stone,1.6)
                    for h in [20.0,32,43] {a.box(tx,tz+dz*2.38,h,h+2.8,1.38,0.33,slate)}
                }
                func chain(_ d:Double)->Point {Point(x*9.4,18+23*pow((145-d)/104,2),d*side)}
                for i in 0..<24 {
                    let d=Double(41+i*4),p=chain(d),q=chain(d+4)
                    a.beam(p,q,1.47,blue,1.08)
                    a.beam(Point(p.x,10,p.z),p,0.32,tracery)
                    a.beam(Point(p.x,10,p.z),Point(q.x,10,q.z),0.93,blue)
                }
            }
            let x=6.65*side
            a.box(x,0,41.5,45,4.55,82,blue)
            a.box(x,0,45,45.9,5.1,82,tracery)
            for j in -9..<9 {
                a.beam(Point(x,j%2 != 0 ? 42:45,Double(j*4)),Point(x,j%2 != 0 ? 45:42,Double(j*4+4)),0.68,tracery,4.75)
            }
            a.box(0,side*81,7.4,9.1,18.4,162,0x565b5b)
            a.box(side*9.23,0,7.4,10.1,1.28,321,blue)
            for i in -7...7 {a.box(9.1*side,Double(19*i),10,11.56,1.07,1.02,light,level:-3)}
        }
    }

    private static func sydney(_ a:inout BridgeArchitecture) {
        let steel=0x455058,stone=0x9b8e76
        a.box(0,0,49,55,48.8,943,0x535458)
        for s in [-1.0,1.0] {
            a.box(0,s*279,-4,48,63,34,stone)
            for j in [-1.0,1.0] {
                a.box(j*25,s*279,38,83,14,25,stone)
                a.box(j*25,s*279,81,89,12,21,0xab9982)
                a.box(j*25,s*279,71,73,16,26,0xc5aa84)
            }
            for z in [325.0,406,465] {a.box(0,s*z,-6,50,32,6,steel)}
        }
        func arch(_ i:Int,_ s:Double,_ top:Bool)->Point {
            let t=Double(i)/14
            return Point(24*s,118-104*t*t+(top ? 16+34*t*t:0),251.5*t)
        }
        for i in -14..<14 {
            let j=i+1
            for s in [-1.0,1.0] {
                let lo=arch(i,s,false),hi=arch(i,s,true)
                a.beam(lo,arch(j,s,false),3.8,steel)
                a.beam(hi,arch(j,s,true),3.4,steel)
                a.beam(lo,hi,1.75,steel)
                a.beam(lo,arch(j,s,true),1.4,steel)
                a.beam(hi,arch(j,s,false),1.4,steel)
                if abs(i)<11 {a.beam(lo,Point(lo.x,52,lo.z),0.96,steel)}
                if i%2==0 {a.box(21*s,lo.z,54,56,1.5,1.5,0xffd09b,level:-3)}
            }
            a.beam(arch(i,1,true),arch(j,-1,true),1.3,steel)
            a.beam(arch(i,-1,true),arch(j,1,true),1.3,steel)
        }
        for s in [-1.0,1.0] {a.beam(arch(14,s,false),arch(14,s,true),2,steel)}
    }
}

import Foundation

/// Native geometry of the pinned Tailfin landmark, from river-crossings.ts
/// and architecture.ts. No external bridge model or service.
public enum BrooklynBridgeMesh {
    public static let location=SIMD2(40.705685,-73.996345)
    public static let angle = -0.766
    public static let span = 1021.0
    public static let width = 49.0
    private typealias Point=SIMD3<Double>
    public typealias Vertex=VectorBuildingMesh.Vertex

    public static func coversDeck(_ offset:SIMD2<Double>)->Bool {
        let c=cos(angle),s=sin(angle)
        return abs(offset.x*c+offset.y*s)<=width*0.5 && abs(offset.y*c-offset.x*s)<=span*0.5
    }
    public static func make(origin:SIMD2<Double> = .zero)->[Vertex] {
        var builder=BridgeArchitecture(angle:angle)
        let stone=0x998570,cornice=0xd5b999,cable=0x655d56
        func deck(_ z:Double)->Double {42.75-10*pow(z/515,2)}
        for j in -26..<26 {
            let a=Double(j*20),b=a+20
            builder.beam(Point(0,deck(a)-1.75,a),Point(0,deck(b)-1.75,b),3.5,0x7a7467,25.6)
            builder.beam(Point(0,deck(a)+1.26,a),Point(0,deck(b)+1.26,b),1.22,0x917759,4.38)
            for x in [-12.7,12.7] {
                builder.beam(Point(x,deck(a),a),Point(x,deck(b),b),1.6,cable,0.7)
                if j%2==0 {builder.box(x,a,deck(a),deck(a)+1.9,1.26,1.31,0xffd48d,level:-3)}
            }
        }
        for side in [-1.0,1.0] {
            let z=side*243.15
            builder.box(0,z,-5,4,44,23,cornice)
            builder.box(0,z,4,41,40,18,stone)
            builder.box(0,z,38,40,42,19,cornice)
            for x in [-16.4,0,16.4] {builder.box(x,z,40,79,5.6,15,stone)}
            for dz in [-6.3,6.3] {for sign in [-1.0,1.0] {
                let midX=sign*8.19
                for d in [-1.0,1.0] {
                    func point(_ i:Int)->Point {
                        Point(midX+d*6.36*(1-pow(Double(i)/6,1.66)),57+Double(i)*2.19,z+dz)
                    }
                    for i in 0..<6 {builder.beam(point(i),point(i+1),1.9,cornice,2.7)}
                }
            }}
            builder.box(0,z,69.5,81.1,38,15.2,stone)
            builder.box(0,z,80.4,82.4,39.5,16.1,cornice)
            for x in [-12.0,-2.6,2.6,12.0] {
                func line(_ d:Double)->Point {
                    Point(x,d<243 ? 45+37*pow(d/243,2):39+43*pow((513-d)/270,2),d*side)
                }
                for j in 0..<57 {
                    let p=line(Double(j*9))
                    builder.beam(p,line(Double(j*9+9)),0.57,cable)
                    if j != 27 {builder.beam(Point(x,deck(Double(j*9)),p.z),p,0.184,0x837a70)}
                }
                for dir in [-1.0,1.0] {for i in 1..<9 {
                    let d=243+dir*Double(i*15)
                    builder.beam(line(243),Point(x,deck(d),side*d),0.23,cable)
                }}
            }
        }
        return builder.translated(origin)
    }
}

struct BridgeArchitecture {
    typealias Point=SIMD3<Double>
    typealias Vertex=VectorBuildingMesh.Vertex
    var vertices=[Vertex]()
    let cosine,sine,datum:Double
    let base:SIMD2<Double>
    init(angle:Double,datum:Double = -1,base:SIMD2<Double> = .zero) {
        cosine=cos(angle);sine=sin(angle);self.datum=datum;self.base=base
    }

    func translated(_ origin:SIMD2<Double>)->[Vertex] {
        vertices.map {
            Vertex(position:$0.position+SIMD4(Float(origin.x),0,Float(origin.y),0),normal:$0.normal,material:$0.material)
        }
    }

    func ring(_ x:Double,_ z:Double,_ y:Double,_ radius:Double,_ count:Int,_ start:Double=0)->[Point] {
        (0..<count).map {
            let a=start+(Double.pi*2*Double($0))/Double(count)
            return Point(x+radius*cos(a),y,z+radius*sin(a))
        }
    }
    func transform(_ p:Point)->Point {Point(p.x*cosine-p.z*sine,p.y,p.z*cosine+p.x*sine)}
    func cross(_ a:Point,_ b:Point)->Point {Point(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)}
    func normal(_ p:Point)->Point {
        let m=hypot(hypot(p.x,p.y),p.z)
        return m==0 ? p:p/m
    }
    mutating func face(_ a:Point,_ b:Point,_ c:Point,_ d:Point?,_ paint:Int,_ level:Double? = nil) {
        let n=SIMD4(SIMD3<Float>(transform(normal(cross(b-a,c-a)))),0)
        func vertex(_ p:Point)->Vertex {
            Vertex(position:SIMD4(SIMD3<Float>(transform(p)),1),normal:n,material:SIMD4(Float(paint),Float(level ?? datum),1,0),site:SIMD4(Float(base.x),Float(base.y),0,0))
        }
        let av=vertex(a),cv=vertex(c)
        vertices += [av,vertex(b),cv]
        if let d {vertices += [av,cv,vertex(d)]}
    }
    mutating func between(_ bottom:[Point],_ top:[Point],_ paint:Int,level:Double? = nil,caps:Bool=true) {
        for i in bottom.indices {
            let j=(i+1)%bottom.count
            face(bottom[i],top[i],top[j],bottom[j],paint,level)
            if caps && i>0 && j != 0 {
                face(top[0],top[j],top[i],nil,paint,level)
                face(bottom[0],bottom[i],bottom[j],nil,paint,level)
            }
        }
    }
    mutating func beam(_ a:Point,_ b:Point,_ w:Double,_ paint:Int,_ depth:Double?=nil,level:Double?=nil) {
        let dir=normal(b-a),u=normal(cross(dir,abs(dir.z)>0.95 ? Point(1,0,0):Point(0,0,1))),v=cross(u,dir)
        func ring(_ p:Point)->[Point] {
            [SIMD2(-1.0,-1.0),SIMD2(1,-1),SIMD2(1,1),SIMD2(-1,1)].map {p+w*0.5*$0.x*u+(depth ?? w)*0.5*$0.y*v}
        }
        between(ring(a),ring(b),paint,level:level)
    }
    mutating func box(_ x:Double,_ z:Double,_ y0:Double,_ y1:Double,_ w:Double,_ d:Double,_ paint:Int,level:Double? = nil) {
        func ring(_ y:Double)->[Point] {
            [Point(x-w/2,y,z-d/2),Point(x+w/2,y,z-d/2),Point(x+w/2,y,z+d/2),Point(x-w/2,y,z+d/2)]
        }
        between(ring(y0),ring(y1),paint,level:level)
    }
}

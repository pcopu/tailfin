import Foundation

public enum CityLandmark:String,CaseIterable,Sendable {
    case eiffel

    public var coordinates:SIMD2<Double> {SIMD2(48.85826,2.2945)}
    public var exclusionRadius:Double {83}
    private var boundsPadding:Double {128}
    private typealias Point=SIMD3<Double>

    public func localMesh()->[VectorBuildingMesh.Vertex] {
        var a=BridgeArchitecture(angle:0.68,datum:0,base:SIMD2(56,-48))
        Self.tower(&a)
        return a.vertices
    }

    /// Keep model-relative heights private until the actual DEM can supply the
    /// architecture's specific ground sample, not just the landmark coordinate.
    public func stage(anchor:GeoAnchor,mesh:GroundMesh)->(SIMD2<Double>,[VectorBuildingMesh.Vertex])? {
        guard let point=anchor.world(latitude:coordinates.x,longitude:coordinates.y),
              mesh.height(at:point-SIMD2(repeating:boundsPadding)) != nil,
              mesh.height(at:point+SIMD2(repeating:boundsPadding)) != nil else {return nil}
        var vertices=localMesh()
        for i in vertices.indices {
            let v=vertices[i],site=point+SIMD2(Double(v.site.x),Double(v.site.y))
            guard let elevation=mesh.height(at:site) else {return nil}
            let ground=v.material.y == -1 || v.material.y == -3 ? 0:max(0,elevation)
            vertices[i].position += SIMD4(Float(point.x),Float(ground),Float(point.y),0)
        }
        return (point,vertices)
    }

    private static func tower(_ a:inout BridgeArchitecture) {
        let metal=0x634d39,lit=0xe29a42
        let sections:[(Double,Double,Double)]=[
            (0,50,24),(25,43,22),(57,32,18),(84,25,15),(115,18,11),(154,12,8),(200,8.6,6),(245,6.5,5),(276,5.1,4)
        ]
        for x in [-1.0,1.0] {for z in [-1.0,1.0] {
            for i in 1..<sections.count {
                let (y0,w0,r0)=sections[i-1],(y1,w1,r1)=sections[i]
                for h in [-0.5,0.5] {for b in [-0.5,0.5] {
                    let foot=Point(x*(w0+r0*h),y0-1,z*(w0+r0*b))
                    let crown=Point(x*(w1+r1*h),y1,z*(w1+r1*b))
                    a.beam(foot,crown,y0<116 ? 2.6:1.55,metal)
                    if b>0 {a.beam(foot,Point(x*(w1-r1*h),y1,z*(w1+r1*b)),1.32,metal)}
                    if h>0 {a.beam(foot,Point(x*(w1+r1*h),y1,z*(w1-r1*b)),1.32,lit,1.32,level:-2)}
                }}
            }
        }}
        for (y,w) in [(57.0,73.0),(115,41),(276,19)] {
            let edge=w*0.365
            for side in [-1.0,1.0] {
                a.box(edge*side,0,y-2.8,y+2.8,w*0.27,w,metal)
                a.box(0,edge*side,y-2.8,y+2.8,w*0.46,w*0.27,metal)
                a.box(w*0.5*side,0,y+2,y+3,1.2,w,lit,level:-2)
                a.box(0,w*0.5*side,y+2,y+3,w,1.2,lit,level:-2)
            }
        }
        for s in [-1.0,1.0] {
            for i in -7..<7 {
                func arch(_ i:Int)->Double {52-pow(Double(i)/7,2)*27}
                a.beam(Point(Double(5*i),arch(i),40*s),Point(Double(5*i+5),arch(i+1),40*s),2.8,metal)
                a.beam(Point(40*s,arch(i),Double(5*i)),Point(40*s,arch(i+1),Double(5*i+5)),2.8,metal)
            }
            for j in 0..<8 {
                let h=Double(122+19*j),r=17-1.45*Double(j)
                a.beam(Point(s*r,h,-r),Point(s*(r-1),h+19,r-1),1.35,metal)
                a.beam(Point(-r,h,s*r),Point(r-1,h+19,s*(r-1)),1.35,metal)
                a.beam(Point(s*r,h,r),Point(s*(r-1),h+19,1-r),1.3,metal)
                a.beam(Point(r,h,s*r),Point(1-r,h+19,s*(r-1)),1.3,metal)
            }
        }
        let profile:[(Double,Double,Int,Double?)]=[(278,9,0,nil),(289,8,metal,nil),(298,5,lit,-2),
            (301,4,metal,nil),(325,1,0xe8e0cb,nil),(330,0.65,0xff5238,-2)]
        for i in 1..<profile.count {
            let (h0,r0,_,_)=profile[i-1],(h,r,p,l)=profile[i]
            let bottom=a.ring(0,0,h0,r0,12),top=a.ring(0,0,h,r,12)
            a.between(bottom,top,p,level:l,caps:i==profile.count-1)
        }
    }
}

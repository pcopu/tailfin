// Cirrus wing projection from Tailfin paint.ts and Three r187 DecalGeometry
// (MIT, see native/THREE-NOTICE.txt). This has no GLB writer or runtime JS.
import Foundation

public struct CirrusInspectionPaint: Sendable {
    public struct Decal: Sendable {
        public let service:SponsorPaint.Service
        public let vertices:[AirframeMesh.Vertex]
    }
    public let paintSurfaces:Set<Int>
    public let decals:[Decal]
    public let rewrittenOccurrences:Int

    struct Point {
        let p,n:SIMD3<Double>
    }

    static func append(_ triangle:[Point],side:Double,to output:inout [AirframeMesh.Vertex])throws {
        let offset=side*3.26,half=SIMD3(2.39,0.37,0.92)*0.5
        // Most of the hull misses both projectors; skip before clipping.
        guard triangle.contains(where:{$0.p.x>=offset-half.x}),
              triangle.contains(where:{$0.p.x<=offset+half.x}) else {return}
        let c=cos(-Double.pi/2),s=sin(-Double.pi/2)
        var faces=[triangle.map { v in
            let y=v.p.y-0.16,z=v.p.z
            return Point(p:SIMD3(v.p.x-offset,c*y+s*z,-s*y+c*z),n:v.n)
        }]
        for axis in 0..<3 {
            for sign in [1.0,-1.0] {
                var next=[[Point]]()
                for face in faces {
                    let d=face.map {$0.p[axis]*sign-half[axis]}
                    let outside=d.indices.filter {d[$0]>0}
                    func clip(_ a:Int,_ b:Int)->Point {
                        let t=d[a]/(d[a]-d[b]),f=face[a],g=face[b]
                        return Point(p:f.p+(g.p-f.p)*t,n:f.n+(g.n-f.n)*t)
                    }
                    switch outside.count {
                    case 0: next.append(face)
                    case 1:
                        switch outside[0] {
                        case 0:
                            let a=clip(0,1),b=clip(0,2)
                            next += [[face[1],face[2],a],[b,a,face[2]]]
                        case 1:
                            let a=clip(1,0),b=clip(1,2)
                            next += [[a,face[2],face[0]],[face[2],a,b]]
                        default:
                            let a=clip(2,0),b=clip(2,1)
                            next += [[face[0],face[1],a],[b,a,face[1]]]
                        }
                    case 2:
                        let i=d.indices.first {d[$0]<=0}!
                        next.append([face[i],clip(i,(i+1)%3),clip(i,(i+2)%3)])
                    default:break
                    }
                }
                faces=next
                if faces.isEmpty {return}
            }
        }
        for face in faces where Double(Float(face[0].n.y))>0.64 {
            for v in face {
                let p=SIMD3<Float>(Float(v.p.x+offset),Float(c*v.p.y-s*v.p.z+0.16),Float(s*v.p.y+c*v.p.z))
                let uv=SIMD2<Float>(Float(0.5+v.p.x/2.39),Float(0.5+v.p.y/0.37))
                let normal=SIMD3<Float>(v.n)
                let length=sqrt(normal.x*normal.x+normal.y*normal.y+normal.z*normal.z)
                guard length.isFinite,length>0,output.count<125_000 else {throw AirframeMesh.Issue.limits}
                output.append(.init(position:p,normal:normal,color:SIMD4(1,1,1,0.94),uv:uv))
            }
        }
    }

    public static func prepare(_ stock:Data,finish:AircraftFinish,
                               artwork:Set<SponsorPaint.Service>)throws->AirframeMesh {
        guard finish.paintAirframe == .light,CirrusPaint.draw(finish) != nil,
              !finish.github.visible || artwork.contains(.github),
              !finish.x.visible || artwork.contains(.x) else {throw AirframeLiveFinish.Issue.material}
        let model=try AirframeMesh(data:stock,optics:true,inspectCirrus:true)
        guard model.admitsSwitch(to:.light,optics:true),model.cirrusInspection != nil
        else {throw AirframeLiveFinish.Issue.geometry}
        return model
    }
}

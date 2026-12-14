import Foundation

public enum VectorBuildingMesh {
    public struct Vertex:Sendable {
        public let position,normal:SIMD4<Float>
    }

    /// Conservative subset: an in-tile strictly convex simple exterior only.
    /// Keeps the original height/radius filtering, shared ground datum and wall normals.
    public static func extrude(rings:[[SIMD2<Double>]],bottom:Double,height:Double,ground:Double)->[Vertex]? {
        guard rings.count==1,let ring=rings.first,(3...512).contains(ring.count),
              (18...1000).contains(height),bottom>=0,bottom<height,ground.isFinite,
              ring.allSatisfy({$0.x.isFinite && $0.y.isFinite}) else {return nil}
        let points=ring.count
        let xs=ring.map(\.x),ys=ring.map(\.y)
        let radius=sqrt((xs.max()!-xs.min()!)*(ys.max()!-ys.min()!))
        guard radius>=6 || height>=110 else {return nil}
        // Every directed edge must contain the remaining vertices strictly on its
        // inner side. This excludes stars, duplicate vertices and ambiguous faces.
        for i in ring.indices {
            let a=ring[i],b=ring[(i+1)%points],s=b-a
            guard hypot(s.x,s.y)>=0.01 else {return nil}
            for j in ring.indices where j != i && j != (i+1)%points {
                let v=ring[j]-a
                guard s.x*v.y-s.y*v.x>1e-8 else {return nil}
            }
        }
        let foot=ground+(bottom>0 ? bottom : -13)
        let top=ground+height
        func vertex(_ p:SIMD2<Double>,_ h:Double,_ n:SIMD3<Float>)->Vertex {
            Vertex(position:SIMD4(Float(p.x),Float(h),Float(p.y),1),normal:SIMD4(n,0))
        }
        var out=[Vertex]();out.reserveCapacity(9*points-6)
        let up=SIMD3<Float>(0,1,0)
        for i in 1..<(points-1) {out += [vertex(ring[0],top,up),vertex(ring[i+1],top,up),vertex(ring[i],top,up)]}
        for i in ring.indices {
            let a=ring[i],b=ring[(i+1)%points],d=b-a,len=hypot(d.x,d.y)
            let n=SIMD3(Float(d.y/len),0,Float(-d.x/len))
            let av=vertex(a,foot,n),bv=vertex(a,top,n),cv=vertex(b,top,n),dv=vertex(b,foot,n)
            out += [av,bv,cv,av,cv,dv]
        }
        return out
    }
}

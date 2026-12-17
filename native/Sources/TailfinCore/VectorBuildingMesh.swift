import Foundation

public enum VectorBuildingMesh {
    public struct Vertex:Sendable {
        public var position:SIMD4<Float>
        public let normal:SIMD4<Float>
        public var material:SIMD4<Float> = .zero
        public var site:SIMD4<Float> = .zero
    }
    public typealias Point=SIMD2<Double>

    /// Pinned city-shadows.ts shrink for the single locked covered survey
    /// origin. Original aSite.w exempts authored landmark surface classes;
    /// ordinary indexed building facade types are all <= 1.
    public static func originalHeightScale(height:Float,center:SIMD2<Float>,focus:SIMD2<Float>,
                                           radius:Float,style:Float)->Float? {
        guard height.isFinite,center.x.isFinite,center.y.isFinite,focus.x.isFinite,focus.y.isFinite,
              radius.isFinite,radius>0,style.isFinite else {return nil}
        func smooth(_ a:Float,_ b:Float,_ x:Float)->Float {
            let t=min(1,max(0,(x-a)/(b-a)))
            return t*t*(3-2*t)
        }
        let elevation=smooth(16,135,height)
        let extent=radius*(0.74+(1.14-0.74)*elevation)
        let offset=center-focus
        let t=(offset.x*offset.x+offset.y*offset.y)/(extent*extent)
        let base=1-smooth(0.44,1.1,t),special=smooth(1,1.1,style)
        return base+(1-base)*special
    }
    private struct Edge {let a,b:Point}

    private static func cross(_ a:Point,_ b:Point)->Double {a.x*b.y-a.y*b.x}
    private static func area2(_ ring:[Point])->Double {
        let first=ring[0]
        return ring.indices.reduce(0) {$0+cross(ring[$1]-first,ring[($1+1)%ring.count]-first)}
    }
    private static func intersects(_ lhs:Edge,_ rhs:Edge)->Bool {
        let a=lhs.a,b=lhs.b,c=rhs.a,d=rhs.b
        let slack=1e-8
        guard max(min(a.x,b.x),min(c.x,d.x))<=min(max(a.x,b.x),max(c.x,d.x))+slack,
              max(min(a.y,b.y),min(c.y,d.y))<=min(max(a.y,b.y),max(c.y,d.y))+slack
        else {return false}
        let e=b-a,f=d-c,lo=cross(e,c-a),hi=cross(e,d-a),left=cross(f,a-c),right=cross(f,b-c)
        return min(lo,hi)<=slack && max(lo,hi) >= -slack && min(left,right)<=slack && max(left,right) >= -slack
    }
    private static func contains(_ point:Point,_ ring:[Point])->Bool {
        var inside=false
        for i in ring.indices {
            let a=ring[i],b=ring[(i+1)%ring.count]
            if (a.y>point.y) != (b.y>point.y),
               point.x<a.x+(b.x-a.x)*(point.y-a.y)/(b.y-a.y) {inside.toggle()}
        }
        return inside
    }
    /// OpenMapTiles uses screen-space winding: positive exteriors and negative holes.
    /// This also validates the feature before calculating a single shared ground sample per polygon.
    public static func polygons(_ rings:[[Point]])->[[[Point]]]? {
        let count=rings.reduce(0) {$0+$1.count}
        guard (3...512).contains(count),rings.allSatisfy({(3...512).contains($0.count) &&
            $0.allSatisfy({$0.x.isFinite && $0.y.isFinite && abs($0.x)<100_000_000 && abs($0.y)<100_000_000})})
        else {return nil}
        var all=[(ring:Int,i:Int,e:Edge)]()
        for (j,ring) in rings.enumerated() {
            for i in ring.indices {
                let a=ring[i],b=ring[(i+1)%ring.count],d=b-a
                guard hypot(d.x,d.y)>=0.01 else {return nil}
                let c=ring[(i+2)%ring.count],s=c-b
                if abs(cross(d,s))<=1e-8,d.x*s.x+d.y*s.y<0 {return nil}
                all.append((j,i,Edge(a:a,b:b)))
            }
        }
        for i in all.indices {for j in (i+1)..<all.count {
            let a=all[i],b=all[j]
            if a.ring==b.ring && (b.i-a.i==1 || b.i-a.i==rings[a.ring].count-1) {continue}
            if intersects(a.e,b.e) {return nil}
        }}
        var result=[[[Point]]]()
        for ring in rings {
            let a=area2(ring)
            if a>1e-8 {
                // Separate exteriors may not overlap or nest within one another.
                guard !result.contains(where:{contains(ring[0],$0[0]) || contains($0[0][0],ring)}) else {return nil}
                result.append([ring])
            } else if a < -1e-8 {
                guard let polygon=result.last,contains(ring[0],polygon[0]),
                      !polygon.dropFirst().contains(where:{contains(ring[0],$0) || contains($0[0],ring)})
                else {return nil}
                result[result.count-1].append(ring)
            } else {return nil}
        }
        return result.isEmpty ? nil:result
    }

    private static func roof(_ rings:[[Point]],vertexCap:Int)->[[Point]]? {
        let outer=rings[0]
        if rings.count==1,outer.indices.allSatisfy({
            cross(outer[($0+1)%outer.count]-outer[$0],outer[($0+2)%outer.count]-outer[($0+1)%outer.count])>1e-8
        }) {
            guard (outer.count-2)*3<=vertexCap else {return nil}
            return (1..<(outer.count-1)).map {[outer[0],outer[$0+1],outer[$0]]}
        }
        let ord=Array(Set(rings.flatMap {$0.map(\.y)})).sorted()
        let edges=rings.flatMap {ring in
            ring.indices.compactMap { i -> Edge? in
                let a=ring[i],b=ring[(i+1)%ring.count]
                return a.y<b.y ? Edge(a:a,b:b):b.y<a.y ? Edge(a:b,b:a):nil
            }
        }
        func x(_ e:Edge,_ y:Double)->Double {e.a.x+(e.b.x-e.a.x)*(y-e.a.y)/(e.b.y-e.a.y)}
        var out=[[Point]](),madeArea=0.0
        for band in 1..<ord.count {
            let low=ord[band-1],high=ord[band],middle=low+(high-low)*0.5
            let active=edges.filter {$0.a.y<=low && $0.b.y>=high}.sorted {x($0,middle)<x($1,middle)}
            guard active.count%2==0 else {return nil}
            for i in stride(from:0,to:active.count,by:2) {
                let l=active[i],r=active[i+1]
                let a=Point(x(l,low),low),b=Point(x(r,low),low),c=Point(x(r,high),high),d=Point(x(l,high),high)
                guard a.x<=b.x+1e-8,d.x<=c.x+1e-8 else {return nil}
                for t in [[a,c,b],[a,d,c]] {
                    let area = -cross(t[1]-t[0],t[2]-t[0])
                    if area<1e-8 {continue}
                    guard (out.count+1)*3<=vertexCap else {return nil}
                    out.append(t);madeArea+=area
                }
            }
        }
        let expected=rings.map(area2).reduce(0,+)
        guard !out.isEmpty,abs(madeArea-expected)<=max(1e-6,1e-8*expected) else {return nil}
        return out
    }

    /// Deterministic planar roofs with independent, outward-facing wall normals.
    /// Triangles may differ from Earcut; surface, area and winding are preserved.
    public static func extrude(rings:[[Point]],bottom:Double,height:Double,ground:Double,maxVertices:Int=60_000)->[Vertex]? {
        guard let polygons=polygons(rings),polygons.count==1,
              (18...1000).contains(height),bottom>=0,bottom<height,ground.isFinite else {return nil}
        let exterior=rings[0],count=rings.reduce(0) {$0+$1.count}
        let xs=exterior.map(\.x),ys=exterior.map(\.y)
        let radius=sqrt((xs.max()!-xs.min()!)*(ys.max()!-ys.min()!))
        guard radius>=6 || height>=110,let roof=roof(rings,vertexCap:maxVertices-count*6) else {return nil}
        let foot=ground+(bottom>0 ? bottom : -13),top=ground+height
        guard abs(foot)<100_000_000,abs(top)<100_000_000 else {return nil}
        func vertex(_ p:Point,_ h:Double,_ n:SIMD3<Float>)->Vertex {
            Vertex(position:SIMD4(Float(p.x),Float(h),Float(p.y),1),normal:SIMD4(n,0))
        }
        let up=SIMD3<Float>(0,1,0)
        var out=roof.flatMap {$0.map {vertex($0,top,up)}}
        for ring in rings {for i in ring.indices {
            let a=ring[i],b=ring[(i+1)%ring.count],d=b-a,len=hypot(d.x,d.y)
            let n=SIMD3(Float(d.y/len),0,Float(-d.x/len))
            let av=vertex(a,foot,n),bv=vertex(a,top,n),cv=vertex(b,top,n),dv=vertex(b,foot,n)
            out += [av,bv,cv,av,cv,dv]
        }}
        return out
    }
}

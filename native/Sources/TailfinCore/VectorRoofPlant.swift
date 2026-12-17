import Foundation

/// Source-derived HVAC roof shapes. A fit circle confines all units to the
/// single mapped roof; neither holes nor fallback dimensions are filled.
public enum VectorRoofPlant {
    public typealias Point=SIMD2<Double>
    /// Stock saves at most 42 *candidates* per tile, before testing size/fit.
    /// A failed fit is still one consumed candidate, never a free slot.
    public struct CoveredQueue {
        public private(set) var reserved=0
        public init() {}
        public mutating func reserve(base:Double,height:Double,points:Int,holes:Int,variation:Double)->Bool {
            guard base==0,height.isFinite,height>=46,(3...22).contains(points),holes==0,
                  variation.isFinite,variation>0.17,reserved<42 else {return false}
            reserved+=1
            return true
        }
    }
    /// Recover the original normalized tile vertex before computing fit and
    /// choosing the longest edge. Do not use far-world offsets in that math.
    public static func originalTileRing(_ ring:[Point],shape:VectorSurfaceTile.Shape,
                                         origin:Point,metres:Double)->[Point]? {
        guard (3...22).contains(ring.count),let extent=shape.sourceBuildingExtent,
              extent>0,metres.isFinite,metres>0 else {return nil}
        var points=[Point]();points.reserveCapacity(ring.count)
        for p in ring {
            let uv=(p-origin)/metres*extent
            let raw=Point(uv.x.rounded(),uv.y.rounded())
            guard abs(uv.x-raw.x)<1e-6,abs(uv.y-raw.y)<1e-6 else {return nil}
            points.append(raw*(metres/extent))
        }
        return points
    }
    public static func seed(featureID:UInt32?,height:Double)->Double {
        guard (18...1000).contains(height) else {return 0}
        return Double((featureID ?? UInt32(height)) &* 0x9e3779b1)/4_294_967_296
    }
    public static func build(ring:[Point],center:Point,roof:Double,variation:Double,maxVertices:Int)
       -> [VectorBuildingMesh.Vertex] {
        guard (3...22).contains(ring.count),roof.isFinite,(0.17...1).contains(variation),variation>0.17,
              ring.allSatisfy({$0.x.isFinite && $0.y.isFinite}),center.x.isFinite,center.y.isFinite else {return []}
        let required=variation>0.32 ? 120:30
        guard maxVertices>=required else {return []}
        var inside=false,radius2=Double.infinity,longest=0.0,angle=0.0
        for i in ring.indices {
            let a=ring[i]-center,b=ring[(i+1)%ring.count]-center,delta=b-a
            let squared=delta.x*delta.x+delta.y*delta.y
            if squared<1e-4 {continue}
            if (a.y>0) != (b.y>0) && a.x > (a.y*delta.x)/delta.y {inside.toggle()}
            let t=min(1,max(0,-(a.x*delta.x+a.y*delta.y)/squared)),near=a+t*delta
            radius2=min(radius2,near.x*near.x+near.y*near.y)
            if squared>longest {longest=squared;angle=atan2(delta.y,delta.x)}
        }
        let radius=inside ? sqrt(radius2):0
        guard radius.isFinite,radius>=8.5 else {return []}
        let scale=min(radius-1,21),c=cos(angle),s=sin(angle)
        var out=[VectorBuildingMesh.Vertex]();out.reserveCapacity(required)
        func vertex(_ u:Double,_ v:Double,_ y:Double,_ normal:SIMD4<Float>,_ paint:Float)->VectorBuildingMesh.Vertex {
            let p=center+SIMD2(u*c-v*s,u*s+v*c)*scale
            return .init(position:SIMD4(Float(p.x),Float(y),Float(p.y),1),normal:normal,material:SIMD4(paint,0,0,0))
        }
        func unit(_ u:Double,_ v:Double,_ w:Double,_ d:Double,_ rise:Double,_ paint:Float) {
            let corners=[Point(u-w,v-d),Point(u+w,v-d),Point(u+w,v+d),Point(u-w,v+d)]
            func quad(_ a:VectorBuildingMesh.Vertex,_ b:VectorBuildingMesh.Vertex,
                      _ c:VectorBuildingMesh.Vertex,_ d:VectorBuildingMesh.Vertex) {
                out += [a,b,c,a,c,d]
            }
            let t=corners.map {vertex($0.x,$0.y,roof+rise,SIMD4(0,1,0,0),paint)}
            quad(t[3],t[2],t[1],t[0])
            for i in 0..<4 {
                let a=corners[i],b=corners[(i+1)%4],turn=angle+Double(i-1)*Double.pi/2
                let n=SIMD4(Float(cos(turn)),0,Float(sin(turn)),0)
                quad(vertex(a.x,a.y,roof-0.24,n,paint),vertex(a.x,a.y,roof+rise,n,paint),
                     vertex(b.x,b.y,roof+rise,n,paint),vertex(b.x,b.y,roof-0.24,n,paint))
            }
        }
        unit(-0.07,0,0.28+variation*0.25,0.26,2.4+variation*2.4,-Float(0x8e9394))
        if variation>0.32 {
            let sign=variation>0.7 ? 1.0 : -1.0
            for u in [-0.39,0.04,0.47] {unit(u,0.52*sign,0.168,0.118,1.55,-Float(0xceccc4))}
        }
        return out
    }
}

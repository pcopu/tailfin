// Pinned Tailfin outer DEM bed and Earth curvature, with a bounded local mesh adapter.
import Foundation

public enum OceanHorizon {
    public static let bed = -46.0
    public static let earthRadius=6_371_000.0
    public static let minimumRadius=325_000.0
    public static let rings=8

    /// Keep the invented offshore extension out of local land. Only a completely
    /// submerged supplied border vents into the synthetic ocean apron.
    public static func admits(_ mesh:GroundMesh)->Bool {
        let n=mesh.count
        return n>=2 && mesh.heights.count==n*n && mesh.spacing*Double(n-1)/2<minimumRadius
            && (0..<n).allSatisfy {i in
                [mesh.heights[i],mesh.heights[(n-1)*n+i],mesh.heights[i*n],mesh.heights[i*n+n-1]].allSatisfy {$0 <= -1}
            }
    }
    public static func halfExtent(inner:Double,ring:Int)->Double {
        inner*pow(minimumRadius/inner,Double(ring)/Double(rings))
    }
    public static func projectedHeight(_ raw:Double,offset:SIMD2<Double>)->Double {
        max(raw,0)-(offset.x*offset.x+offset.y*offset.y)/(2*earthRadius)
    }
    /// Vertex addressing matches the local grid perimeter, including each shared endpoint.
    public static func coordinates(vertex:Int,cells:Int,inner:Double)->SIMD2<Double> {
        let triangles=[SIMD2<Int>(0,0),SIMD2(1,0),SIMD2(1,1),SIMD2(0,0),SIMD2(1,1),SIMD2(0,1)]
        let cell=vertex/6,corner=triangles[vertex%6],side=(cell/cells)%4,ring=cell/(4*cells)
        let t=(Double((cell%cells)+corner.x)/Double(cells))*2-1
        let edge=[SIMD2(t,-1),SIMD2(1,t),SIMD2(-t,1),SIMD2(-1,-t)][side]
        return edge*halfExtent(inner:inner,ring:ring+corner.y)
    }
}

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
    /// The coastal apron remains procedural, never paired terrain. A
    /// positively classified, nearly sea-level inward strip is the only
    /// way an individual boundary segment can open into that apron.
    public static func classifiedSegments(_ mesh:GroundMesh,rgba:[UInt8])->[UInt16] {
        let n=mesh.count,cells=n-1
        guard (5...257).contains(n),mesh.spacing.isFinite,mesh.spacing>0,
              mesh.spacing*Double(cells)*0.5<minimumRadius,
              mesh.heights.count==n*n,rgba.count==n*n*4 else {return []}
        let strip=Int(max(2,min(4,ceil(220/mesh.spacing))))
        let minimum=Int(max(2,min(Double(cells+1),ceil(600/mesh.spacing))))
        func wet(_ side:Int,_ offset:Int)->Bool {
            for d in 0...strip {
                let p=sample(side:side,offset:offset,inward:d,cells:cells)
                let i=p.y*n+p.x
                // The Sentinel SCL mask documents positive water (inverted
                // alpha). The small tolerance permits Terrarium noise at 0 m.
                if rgba[i*4+3]>4 || !(mesh.heights[i]<=0.75) {return false}
            }
            return true
        }
        var result=[UInt16]()
        for side in 0..<4 {
            var begin=0,running=wet(side,0)
            for i in 1...cells {
                let next=wet(side,i)
                if running && !next && i-1-begin>=minimum {
                    result.append(contentsOf:(begin..<(i-1)).map{UInt16(side*cells+$0)})
                }
                if next && !running {begin=i}
                running=next
            }
            if running && cells-begin>=minimum {
                result.append(contentsOf:(begin..<cells).map{UInt16(side*cells+$0)})
            }
        }
        return result
    }

    public static func sample(side:Int,offset:Int,inward:Int=0,cells:Int)->SIMD2<Int> {
        [SIMD2(offset,inward),SIMD2(cells-inward,offset),
         SIMD2(cells-offset,cells-inward),SIMD2(inward,cells-offset)][side]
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

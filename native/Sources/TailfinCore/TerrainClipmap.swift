// Indexed terrain geometry port from MIT Tailfin terrain-geometry and terrain-dem-sampler.
import Foundation

public struct TerrainClipmap:Sendable {
    public static let half=108,hole=54,rings=8,cell=11.5,forwardBias=720.0
    public let grid:[SIMD2<Float>],meta:[SIMD4<Float>],indices:[UInt32]
    public init() {
        let h=Self.half,hole=Self.hole,stride=2*h+1
        var grid=[SIMD2<Float>](),meta=[SIMD4<Float>](),indices=[UInt32]()
        var table=[Int](repeating:-1,count:stride*stride)
        let estimate=4*(h*h*Self.rings-hole*hole*(Self.rings-1))
        indices.reserveCapacity(estimate*6);grid.reserveCapacity(estimate);meta.reserveCapacity(estimate)
        func vertex(_ x:Int,_ z:Int,_ info:SIMD4<Float>)->UInt32 {
            let key=(z+h)*stride+x+h
            if table[key]>=0 {return UInt32(table[key])}
            let index=grid.count;table[key]=index
            grid.append(SIMD2(Float(x),Float(z)));meta.append(info)
            return UInt32(index)
        }
        func quad(_ x:Int,_ z:Int,_ info:SIMD4<Float>) {
            let a=vertex(x,z,info),b=vertex(x+1,z,info),c=vertex(x,z+1,info),d=vertex(x+1,z+1,info)
            indices.append(contentsOf:[a,c,d,a,d,b])
        }
        for ring in 0..<Self.rings {
            table=[Int](repeating:-1,count:stride*stride)
            let c=Float(Self.cell*Double(1<<ring))
            let info=SIMD4(c,ring<Self.rings-1 ? 1 : 0,0,Float(ring))
            for z in -h..<h {for x in -h..<h {
                if ring>0 && (-hole...hole).contains(x) && (-hole...hole).contains(z) {continue}
                quad(x,z,info)
            }}
            if ring>0 {
                table=[Int](repeating:-1,count:stride*stride)
                for x in -hole...hole {quad(x,0,SIMD4(c,0,1,Float(ring)))}
                table=[Int](repeating:-1,count:stride*stride)
                for z in -hole..<hole {quad(0,z,SIMD4(c,0,2,Float(ring)))}
            }
        }
        self.grid=grid;self.meta=meta;self.indices=indices
    }
    public static func position(grid v:SIMD2<Double>,cell:Double,morph:Double,trim:Int,level:Int,
                                focus:SIMD2<Double>,outerRadius:Double=325_000)->SIMD2<Double> {
        let ring=SIMD2(floor(focus.x/(2*cell)),floor(focus.y/(2*cell)))*(2*cell)
        let inner=SIMD2(floor(focus.x/cell),floor(focus.y/cell))*cell
        let delta=(inner-ring)/cell
        let shift=SIMD2(min(1,max(0,floor(delta.x+0.5))),min(1,max(0,floor(delta.y+0.5))))
        var g=v
        if trim==1 {g.y+=Double(hole)*(1-2*shift.y)}
        if trim==2 {g.x+=Double(hole)*(1-2*shift.x);g.y+=shift.y}
        func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
            let s=min(1,max(0,(x-a)/(b-a)))
            return s*s*(3-2*s)
        }
        let edge=max(abs(g.x),abs(g.y)),w=smooth(Double(half)*0.72,Double(half),edge)*morph
        let odd=g-SIMD2(floor(g.x*0.5),floor(g.y*0.5))*2
        let ext=level>=rings-1 ? smooth(0.76,1,edge/Double(half))*(1-morph) : 0
        let scale=cell*(1+(outerRadius/(Double(half)*Self.cell*Double(1<<(rings-1)))-1)*ext)
        return ring+(g-absVector(odd)*w)*scale
    }
    private static func absVector(_ v:SIMD2<Double>)->SIMD2<Double> {SIMD2(abs(v.x),abs(v.y))}
}

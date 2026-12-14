import Foundation

enum ShanghaiPair {
    typealias Point=SIMD3<Double>
    static func make(_ id:CityLandmark)->[VectorBuildingMesh.Vertex] {
        let wfc=id == .finance,aluminium=0xb6c3c9
        var a=BridgeArchitecture(angle:wfc ? -0.884:-0.1,datum:0,base:wfc ? SIMD2(0,52):SIMD2(49,-26))
        func bevel(_ y:Double,_ w:Double,_ d:Double,_ c:Double,_ x:Double=0)->[Point] {
            [Point(x-w+c,y,-d),Point(x+w-c,y,-d),Point(x+w,y,-d+c),Point(x+w,y,d-c),
             Point(x+w-c,y,d),Point(x-w+c,y,d),Point(x-w,y,d-c),Point(x-w,y,-d+c)]
        }
        if wfc {
            let blue=0x315574
            func profile(_ y:Double,_ depth:Double)->[Point] {bevel(y,42.5,depth,min(depth-0.35,38))}
            let levels:[(Double,Double)]=[(-10,42.5),(60,42.5),(125,40),(205,34),(294,25),(358,18),(413,12),(438,10)]
            for i in 1..<levels.count {
                let (h0,w0)=levels[i-1],(h1,w1)=levels[i],start=profile(h0,w0),end=profile(h1,w1)
                a.between(start,end,i%2 != 0 ? blue:0x3a607c,level:0,caps:i==levels.count-1)
                for j in 0..<8 {
                    a.beam(start[j],end[j],0.96,0x95acbb)
                    a.beam(end[j],end[(j+1)%8],1.24,0x657885)
                }
            }
            for s in [-1.0,1.0] {
                a.between(bevel(438,9.6,9.96,3,s*32.9),bevel(478,5.1,6.35,2.8,s*37.4),blue)
                a.beam(Point(s*23.3,438,0),Point(s*32.3,478,0),1.5,aluminium,12.3)
            }
            a.between(bevel(478,42.5,6.35,2),bevel(492,42.5,5.4,2),0x527189)
            a.box(0,0,490.4,492,82,11.4,0xa8d5f6,level:-2)
        } else {
            let tiers:[Double]=[-10,68,127,178,221,255,284,308,327,342,355,367,378,389]
            for i in 1..<tiers.count {
                let y0=tiers[i-1],y1=tiers[i],w=28.5-Double(i)*1.32
                let bottom=bevel(y0,w,w,w*0.35),rim=bevel(y1-2,w,w,w*0.35)
                a.between(bottom,rim,0x506575)
                a.between(rim,bevel(y1,w+0.82,w+0.82,w*0.38),aluminium,level:i>9 ? -2:0)
                for k in bottom.indices {a.beam(bottom[k],rim[k],1.7,aluminium)}
                for d in [-1.0,1.0] {
                    a.box(w*d,0,y0,y1,2.1,w*0.54,0x9eacb2)
                    a.box(0,w*d,y0,y1,w*0.54,2.1,0x9eacb2)
                    for side in [-1.0,1.0] {
                        a.beam(Point(side*w*0.61,y1-5.5,w*d),Point(side*w*0.74,y1+0.8,w*d),1.7,aluminium)
                    }
                }
            }
            let spire:[(Double,Double,Int,Double?)]=[(389,12,0,nil),(403,6,0xb9a687,-2),
                                                  (407,5,aluminium,nil),(419,1.3,aluminium,nil),(420.5,1.3,0xff4535,-2)]
            for i in 1..<spire.count {
                let (y0,r0,_,_)=spire[i-1],(y,r,paint,level)=spire[i]
                let lo=a.ring(0,0,y0,r0,12),hi=a.ring(0,0,y,r,12)
                a.between(lo,hi,paint,level:level,caps:i==spire.count-1)
            }
        }
        return a.vertices
    }
}

// Portable local port of the MIT Tailfin surface.worker.ts drawing program.
// Deterministic 4×4 coverage; Canvas antialiasing is implementation-dependent.
import Foundation

public enum SurfaceMaskRaster {
    public static let side=1024,bytes=1024*1024*4
    public struct Result {public let rgba:Data;public let transportation:Int}
    /// Stock surface-map.ts considers only the red channel of every
    /// 107th pixel of each admitted tile when enabling harbor reflection.
    public static func originalHarborWetTile(_ rgba:Data)->Bool? {
        guard rgba.count==bytes else {return nil}
        return rgba.withUnsafeBytes { (b:UnsafeRawBufferPointer) in
            stride(from:0,to:b.count,by:4*107).contains {b[$0]>127}
        }
    }
    public struct Stroke:Encodable {
        public let width,dotWidth,gap:Double
        public let road,dots,deck:Int
    }
    public static func road(width:Double,power:Double,bridge:Bool,oneWay:Bool,meters:Double)->Stroke {
        let px=1024/meters
        return Stroke(width:max(1.1,width*(oneWay && !bridge ? 0.6:1)*px),
                      dotWidth:max(1.06,(bridge ? 16:12)*px),gap:px*(bridge ? 51:36+23*(1-power)),
                      road:Int(floor(power*47+0.5)),dots:Int(floor(power*202+0.5)),deck:bridge ? 255:0)
    }

    public static func bridges(key:String,meters:Double)throws->[(path:[SIMD2<Double>],width:Double)] {
        let s=key.split(separator:"/").compactMap {Int($0)}
        guard s.count==3,(0...22).contains(s[0]),(0..<(1<<s[0])).contains(s[1]),(0..<(1<<s[0])).contains(s[2])
        else {throw VectorSurfaceTile.Issue.invalid}
        let n=Double(1<<s[0]),lat=atan(sinh(Double.pi*(1-2*Double(s[2])/n)))*180 / .pi
        let lon=Double(s[1])/n*360-180
        guard let origin=GeoAnchor(latitude:lat,longitude:lon) else {throw VectorSurfaceTile.Issue.invalid}
        let px=1024/meters
        return [BridgeLandmark.towerBridge,.brooklyn,.gate,.harbour].compactMap {bridge in
            let q=bridge.placement
            // Original site selection deliberately does not wrap the longitude
            // of unrelated bridge landmarks across the dateline.
            guard abs(q.coordinates.x-lat)<=0.5,abs(q.coordinates.y-lon)<180,
                  let p=origin.world(latitude:q.coordinates.x,longitude:q.coordinates.y),
                  hypot(p.x,p.y)<meters*1.7 else {return nil}
            let path:[SIMD2<Double>]
            if bridge == .gate {
                path=(-75...73).map {
                    let d=GoldenGateBridgeMesh.section(Double($0)*q.span/144)
                    return SIMD2(d.x,d.z)
                }
            } else {path=[SIMD2(0,-q.span/2),SIMD2(0,q.span/2)]}
            let c=cos(q.angle),s=sin(q.angle)
            return (path.map { d in (p+SIMD2(d.x*c-d.y*s,d.x*s+d.y*c))*px },q.width*px)
        }
    }

    public static func bake(_ input:Data,key:String,meters:Double)throws->Result {
        guard meters.isFinite,(100...50_000_000).contains(meters) else {throw VectorSurfaceTile.Issue.invalid}
        let source=try VectorSurfaceTile.decodeSurface(input)
        let n=side,scale=Double(n)
        var rgba=[UInt8](repeating:0,count:bytes),coverage=[UInt16](repeating:0,count:n*n)
        var touched=[Int](),budget=110_000_000
        func charge(_ n:Int)throws {
            budget-=n
            guard budget>=0 else {throw VectorSurfaceTile.Issue.invalid}
        }
        func mark(_ i:Int,_ bit:UInt16) {
            if coverage[i]==0 {touched.append(i)}
            coverage[i] |= bit
        }
        func finish(_ f:(Int,Int)->Void) {
            for i in touched {f(i*4,coverage[i].nonzeroBitCount);coverage[i]=0}
            touched.removeAll(keepingCapacity:true)
        }
        func cells(_ low:Double,_ high:Double)->ClosedRange<Int>? {
            let a=max(0,Int(floor(low))),b=min(n-1,Int(floor(high)))
            return a<=b ? a...b:nil
        }
        func fill(_ rings:[[SIMD2<Double>]])throws {
            let edges=rings.flatMap { r in r.indices.map {(r[$0],r[($0+1)%r.count])} }
            guard let lo=edges.map({min($0.0.y,$0.1.y)}).min(),
                  let hi=edges.map({max($0.0.y,$0.1.y)}).max(),let rows=cells(lo,hi) else {return}
            try charge(rows.count*4*edges.count)
            for y in rows {for v in 0..<4 {
                let sy=Double(y)+(Double(v)+0.5)/4
                var crossings=[Double]()
                for (a,b) in edges where (a.y>sy) != (b.y>sy) {
                    crossings.append(a.x+(b.x-a.x)*(sy-a.y)/(b.y-a.y))
                }
                crossings.sort()
                guard crossings.count%2==0 else {continue}
                for j in stride(from:0,to:crossings.count,by:2) {
                    let lo=crossings[j],hi=crossings[j+1]
                    guard let xs=cells(lo,hi) else {continue}
                    try charge(xs.count*4)
                    for x in xs {for u in 0..<4 {
                        let sx=Double(x)+(Double(u)+0.5)/4
                        if sx>=lo && sx<hi {mark(y*n+x,UInt16(1)<<UInt16(v*4+u))}
                    }}
                }
            }}
        }
        func stroke(_ a:SIMD2<Double>,_ b:SIMD2<Double>,_ r:Double,rounded:Bool)throws {
            guard let xs=cells(min(a.x,b.x)-r,max(a.x,b.x)+r),let ys=cells(min(a.y,b.y)-r,max(a.y,b.y)+r) else {return}
            let d=b-a,len=d.x*d.x+d.y*d.y,rr=r*r
            // Scan strips rather than the whole diagonal's bounding rectangle.
            for y in ys {
                var span=xs
                if abs(d.y)>1.0 {
                    let ta=(Double(y)-r-a.y)/d.y,tb=(Double(y+1)+r-a.y)/d.y
                    let lo=max(0,min(ta,tb)),hi=min(1,max(ta,tb))
                    if lo>hi {continue}
                    let left=a.x+lo*d.x,right=a.x+hi*d.x
                    guard let clipped=cells(min(left,right)-r,max(left,right)+r) else {continue}
                    span=clipped
                }
                try charge(span.count*16)
                for x in span {for v in 0..<4 {for u in 0..<4 {
                    let q=SIMD2(Double(x)+(Double(u)+0.5)/4,Double(y)+(Double(v)+0.5)/4)-a
                    let proj=len>0 ? (q.x*d.x+q.y*d.y)/len:0
                    if !rounded && (proj<0 || proj>1) {continue}
                    let p=q-d*min(1,max(0,proj))
                    if p.x*p.x+p.y*p.y<=rr {mark(y*n+x,UInt16(1)<<UInt16(v*4+u))}
                }}}
            }
        }
        func path(_ p:[SIMD2<Double>],_ r:Double,rounded:Bool=true)throws {
            guard p.count>=2 else {return}
            for i in 1..<p.count {try stroke(p[i-1],p[i],r,rounded:rounded)}
            if !rounded && p.count>2 {for i in 1..<(p.count-1) {try stroke(p[i],p[i],r,rounded:true)}}
        }
        // Canvas dash phase starts at the first point of each independent subpath.
        func dash(_ p:[SIMD2<Double>],r:Double,gap:Double)throws {
            guard p.count>=2 else {return}
            let period=0.1+gap
            var distance=0.0
            for i in 1..<p.count {
                let a=p[i-1],d=p[i]-a,len=hypot(d.x,d.y)
                guard len>0 else {continue}
                var k=max(0,Int(floor((distance-0.1)/period)))
                let end=distance+len
                try charge(1+Int(len/period))
                while Double(k)*period<=end {
                    let lo=max(0,Double(k)*period-distance),hi=min(len,Double(k)*period+0.1-distance)
                    if hi>lo {try stroke(a+d*(lo/len),a+d*(hi/len),r,rounded:true)}
                    k+=1
                }
                distance=end
            }
        }
        for f in source.shapes where f.isWater {
            try Task.checkCancellation();try fill(f.points.map {$0.map {$0*scale}})
            finish {i,weight in
                rgba[i]=UInt8(Int(rgba[i]) + ((255-Int(rgba[i]))*weight+8)/16)
            }
        }
        for f in source.shapes where f.roadWidth>0 {
            try Task.checkCancellation()
            let r=road(width:f.roadWidth,power:f.roadPower,bridge:f.bridge,oneWay:f.oneWay,meters:meters)
            let p=f.points.map {$0.map {$0*scale}}
            for a in p {try path(a,r.width/2)}
            finish {i,w in
                rgba[i+1]=UInt8(min(255,Int(rgba[i+1])+(r.road*w+8)/16))
                rgba[i+2]=UInt8(min(255,Int(rgba[i+2])+(r.deck*w+8)/16))
            }
            for a in p {try dash(a,r:r.dotWidth/2,gap:r.gap)}
            finish {i,w in rgba[i+1]=UInt8(min(255,Int(rgba[i+1])+(r.dots*w+8)/16))}
        }
        for bridge in try bridges(key:key,meters:meters) {
            try path(bridge.path,bridge.width/2,rounded:false)
            finish {i,w in
                rgba[i+1]=UInt8((Int(rgba[i+1])*(16-w)+8)/16)
                rgba[i+2]=UInt8((Int(rgba[i+2])*(16-w)+8)/16)
            }
        }
        let shore=try VectorShoreDistance.encode(red:stride(from:0,to:rgba.count,by:4).map{rgba[$0]},size:n,meters:meters)
        for i in 0..<(n*n) {rgba[i*4+3]=shore[i]}
        return .init(rgba:Data(rgba),transportation:source.transportation)
    }
}

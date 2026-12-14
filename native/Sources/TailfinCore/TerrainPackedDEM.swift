// Felix Yang's MIT Tailfin dem-stitcher: endpoint grid, coastal chamfer shelf,
// and browser half-float lookup packing (height, normal X/Z, land coverage).
import Foundation

public enum TerrainPackedDEM {
    public static let sizes=[1024,1024,1536]
    public static func load(_ file:URL,tier:Int,span:Double)throws->[UInt16] {
        guard sizes.indices.contains(tier) else {throw TerrainBaseAtlas.Issue.layout}
        let n=sizes[tier],bytes=n*n*4
        let raw=try HangarFinishes.read(file.standardizedFileURL,cap:bytes)
        guard raw.count==bytes else {throw TerrainBaseAtlas.Issue.layout}
        let heights:[Float]=raw.withUnsafeBytes { data in
            (0..<(n*n)).map {Float(bitPattern:UInt32(littleEndian:data.loadUnaligned(fromByteOffset:$0*4,as:UInt32.self)))}
        }
        return try pack(heights,size:n,span:span)
    }

    public static func pack(_ input:[Float],size n:Int,span:Double)throws->[UInt16] {
        guard (2...1536).contains(n),input.count==n*n,span.isFinite,span>=2,span<=220001,
              input.allSatisfy({$0.isFinite && (-12000...12000).contains($0)}) else {throw TerrainBaseAtlas.Issue.layout}
        var heights=input
        let cell=span/Double(n-1),diag=cell*sqrt(2.0)
        if heights.contains(where:{$0<=0}) {
            var shelf=[Float](repeating:0,count:n*n)
            for y in 0..<n {
                if y%32==0 {try Task.checkCancellation()}
                for x in 0..<n {
                    let i=y*n+x
                    if heights[i]>0 {continue}
                    var d=x>0 ? min(1200,Double(shelf[i-1])+cell):1200
                    if y>0 {
                        d=min(d,Double(shelf[i-n])+cell)
                        if x>0 {d=min(d,Double(shelf[i-n-1])+diag)}
                        if x+1<n {d=min(d,Double(shelf[i-n+1])+diag)}
                    }
                    shelf[i]=Float(d)
                }
            }
            for y in (0..<n).reversed() {
                if y%32==0 {try Task.checkCancellation()}
                for x in (0..<n).reversed() {
                    let i=y*n+x
                    if heights[i]>0 {continue}
                    var d=Double(shelf[i])
                    if x+1<n {d=min(d,Double(shelf[i+1])+cell)}
                    if y+1<n {
                        d=min(d,Double(shelf[i+n])+cell)
                        if x>0 {d=min(d,Double(shelf[i+n-1])+diag)}
                        if x+1<n {d=min(d,Double(shelf[i+n+1])+diag)}
                    }
                    shelf[i]=Float(d)
                    heights[i]=Float(max(min(Double(heights[i]),-46),-max(0.25,(d-cell*0.5)*0.046)))
                }
            }
        }
        var out=[UInt16](repeating:0,count:n*n*4)
        let scale=1/(2*cell)
        for y in 0..<n {
            if y%32==0 {try Task.checkCancellation()}
            for x in 0..<n {
                let i=y*n+x,h=Double(heights[i])
                let dx=(Double(heights[y*n+min(x+1,n-1)])-Double(heights[y*n+max(x-1,0)]))*scale
                let dz=(Double(heights[min(y+1,n-1)*n+x])-Double(heights[max(y-1,0)*n+x]))*scale
                let inverse=1/sqrt(dx*dx+1+dz*dz)
                let hIndex=Int(floor((min(9200,max(-450,h))+450)*8+0.5))
                func index(_ v:Double)->Int {Int(floor((min(0.995,max(-0.995,v))+1)*2048+0.5))}
                out[i*4]=heightLUT[hIndex]
                out[i*4+1]=normLUT[index(-dx*inverse)]
                out[i*4+2]=normLUT[index(-dz*inverse)]
                out[i*4+3]=normLUT[h>0 ? 4096:2048]
            }
        }
        return out
    }

    // three.js's DataUtils drops lower mantissa bits (not nearest-even).
    // Every nonzero value in these particular LUTs is normal binary16.
    static func halfLUTEntry(_ value:Float)->UInt16 {
        if value==0 {return 0}
        let w=value.bitPattern
        let exp=((w>>23)&255)-112
        return UInt16((w>>16)&0x8000 | (exp<<10) | ((w>>13)&1023))
    }
    static let heightLUT=(0...77200).map {halfLUTEntry(-450+Float($0)/8)}
    static let normLUT=(0...4096).map {halfLUTEntry(Float($0)/2048-1)}
}

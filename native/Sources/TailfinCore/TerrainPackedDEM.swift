// Felix Yang's MIT Tailfin dem-stitcher: endpoint grid, coastal chamfer shelf,
// and browser half-float lookup packing (height, normal X/Z, land coverage).
import Foundation

public enum TerrainPackedDEM {
    public static let sizes=[1024,1024,1536]
    public static func load(_ file:URL,tier:Int,span:Double)throws->[UInt16] {
        guard sizes.indices.contains(tier) else {throw TerrainBaseAtlas.Issue.layout}
        let n=sizes[tier]
        return try pack(readGrid(file,size:n),size:n,span:span)
    }
    public static func loadPackedWords(_ raw:Data,tier:Int,span:Double)throws->[UInt16] {
        guard sizes.indices.contains(tier) else {throw TerrainBaseAtlas.Issue.layout}
        let n=sizes[tier]
        return try pack(decodeGrid(raw,size:n),size:n,span:span)
    }
    // Same red-channel shelf and lookup as the full RGBA packed terrain.
    public static func loadHeightWords(_ file:URL,tier:Int,span:Double)throws->[UInt16] {
        guard sizes.indices.contains(tier),span.isFinite,span>=2,span<=220001
        else {throw TerrainBaseAtlas.Issue.layout}
        let n=sizes[tier],bytes=n*n*4
        let raw=try HangarFinishes.read(file.standardizedFileURL,cap:bytes)
        return try loadHeightWords(raw,tier:tier,span:span)
    }

    public static func loadHeightWords(_ raw:Data,tier:Int,span:Double)throws->[UInt16] {
        guard sizes.indices.contains(tier),span.isFinite,span>=2,span<=220001
        else {throw TerrainBaseAtlas.Issue.layout}
        let n=sizes[tier],input=try decodeGrid(raw,size:n)
        guard input.allSatisfy({(-12000...12000).contains($0)}) else {throw TerrainBaseAtlas.Issue.layout}
        let heights=try shelfAdjusted(input,size:n,cell:span/Double(n-1))
        try Task.checkCancellation()
        return heights.map {heightWord(Double($0))}
    }
    private static func readGrid(_ file:URL,size n:Int)throws->[Float] {
        let bytes=n*n*4,raw=try HangarFinishes.read(file.standardizedFileURL,cap:bytes)
        return try decodeGrid(raw,size:n)
    }
    private static func decodeGrid(_ raw:Data,size n:Int)throws->[Float] {
        guard raw.count==n*n*4 else {throw TerrainBaseAtlas.Issue.layout}
        return raw.withUnsafeBytes { data in
            (0..<(n*n)).map {Float(bitPattern:UInt32(littleEndian:data.loadUnaligned(fromByteOffset:$0*4,as:UInt32.self)))}
        }
    }
    private static func heightWord(_ h:Double)->UInt16 {
        heightLUT[Int(floor((min(9200,max(-450,h))+450)*8+0.5))]
    }

    public static func pack(_ input:[Float],size n:Int,span:Double)throws->[UInt16] {
        guard (2...1536).contains(n),input.count==n*n,span.isFinite,span>=2,span<=220001,
              input.allSatisfy({$0.isFinite && (-12000...12000).contains($0)}) else {throw TerrainBaseAtlas.Issue.layout}
        let cell=span/Double(n-1)
        let heights=try shelfAdjusted(input,size:n,cell:cell)
        var out=[UInt16](repeating:0,count:n*n*4)
        let scale=1/(2*cell)
        for y in 0..<n {
            if y%32==0 {try Task.checkCancellation()}
            for x in 0..<n {
                let i=y*n+x,h=Double(heights[i])
                let dx=(Double(heights[y*n+min(x+1,n-1)])-Double(heights[y*n+max(x-1,0)]))*scale
                let dz=(Double(heights[min(y+1,n-1)*n+x])-Double(heights[max(y-1,0)*n+x]))*scale
                let inverse=1/sqrt(dx*dx+1+dz*dz)
                func index(_ v:Double)->Int {Int(floor((min(0.995,max(-0.995,v))+1)*2048+0.5))}
                out[i*4]=heightWord(h)
                out[i*4+1]=normLUT[index(-dx*inverse)]
                out[i*4+2]=normLUT[index(-dz*inverse)]
                out[i*4+3]=normLUT[h>0 ? 4096:2048]
            }
        }
        return out
    }

    /// Pinned atlas-buffers.ts / cascade-state.ts CPU sampling for a locked
    /// city survey point, not the render-mesh LOD or half-float texture.
    public static func cityFocusUV(_ point:SIMD2<Double>,window:CaptureTerrainPlan.Window,tier:Int)->SIMD2<Double>? {
        guard sizes.indices.contains(tier),window.span.isFinite,window.span>0 else {return nil}
        let uv=(point-window.origin)/window.span
        let edge=[0.0,0.03,0.04][tier]
        return uv.x>edge && uv.x<1-edge && uv.y>edge && uv.y<1-edge ? uv:nil
    }
    public static func cityFocusHeight(_ raw:Data,tier:Int,span:Double,uv:SIMD2<Double>)throws->Double {
        guard sizes.indices.contains(tier),span.isFinite,span>=2,span<=220001,
              uv.x>0,uv.x<1,uv.y>0,uv.y<1 else {throw TerrainBaseAtlas.Issue.layout}
        let n=sizes[tier]
        guard raw.count==n*n*4 else {throw TerrainBaseAtlas.Issue.layout}
        let p=uv*Double(n-1),x=Int(floor(p.x)),z=Int(floor(p.y))
        let nextX=min(x+1,n-1),nextZ=min(z+1,n-1)
        let indices=[z*n+x,z*n+nextX,nextZ*n+x,nextZ*n+nextX]
        func height(_ data:UnsafeRawBufferPointer,_ i:Int)->Float {
            Float(bitPattern:UInt32(littleEndian:data.loadUnaligned(fromByteOffset:i*4,as:UInt32.self)))
        }
        var values=raw.withUnsafeBytes { data in indices.map {height(data,$0)} }
        guard values.allSatisfy({(-12000...12000).contains($0)}) else {throw TerrainBaseAtlas.Issue.layout}
        // Flat dry taps are untouched by the source shelf; all-water taps
        // are nonpositive regardless of sweep and project the atlas at sea level.
        if values.allSatisfy({$0<=0}) {return 0}
        if values.contains(where:{$0<=0}) {
            let grid=raw.withUnsafeBytes { data in (0..<(n*n)).map {height(data,$0)} }
            guard grid.allSatisfy({(-12000...12000).contains($0)}) else {throw TerrainBaseAtlas.Issue.layout}
            let adjusted=try shelfAdjusted(grid,size:n,cell:span/Double(n-1))
            values=indices.map {adjusted[$0]}
        }
        func mix(_ a:Double,_ b:Double,_ t:Double)->Double {a+(b-a)*t}
        let top=mix(Double(values[0]),Double(values[1]),p.x-Double(x))
        let bottom=mix(Double(values[2]),Double(values[3]),p.x-Double(x))
        return max(0,mix(top,bottom,p.y-Double(z)))
    }

    private static func shelfAdjusted(_ input:[Float],size n:Int,cell:Double)throws->[Float] {
        var heights=input
        let diag=cell*sqrt(2.0)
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
        return heights
    }

    /// A height-only view of the same source DEM and IEEE binary16 words
    /// used by the covered terrain renderer. City anchoring needs no normals.
    public struct CityGroundTier:Sendable {
        public let origin:SIMD2<Float>,inverse:Float,size,tier:Int
        public let height:[UInt16]
        public init(file:URL,tier:Int,window:CaptureTerrainPlan.Window)throws {
            guard TerrainPackedDEM.sizes.indices.contains(tier),window.span.isFinite,(2...220001).contains(window.span),
                  Float(window.origin.x).isFinite,Float(window.origin.y).isFinite else {throw TerrainBaseAtlas.Issue.layout}
            self.tier=tier;size=TerrainPackedDEM.sizes[tier];origin=SIMD2<Float>(window.origin);inverse=Float(1/window.span)
            let physical=try TerrainPackedDEM.readGrid(file,size:size)
            guard physical.allSatisfy({(-12000...12000).contains($0)}) else {throw TerrainBaseAtlas.Issue.layout}
            let shelf=try TerrainPackedDEM.shelfAdjusted(physical,size:size,cell:window.span/Double(size-1))
            height=shelf.map {TerrainPackedDEM.heightWord(Double($0))}
        }
        private func uv(_ p:SIMD2<Float>)->SIMD2<Float> {(p-origin)*inverse}
        private func edge(_ p:SIMD2<Float>,radial:Float)->Float {
            let t=uv(p)-SIMD2(repeating:0.5)
            let x=abs(t.x)*2,y=abs(t.y)*2,m=max(x,y)
            return m+(sqrt(x*x+y*y)-m)*radial
        }
        fileprivate func supportsBase(_ p:SIMD2<Float>)->Bool {edge(p,radial:0.65)<=0.76}
        fileprivate func weight(_ p:SIMD2<Float>)->Float {
            let t=min(1,max(0,(edge(p,radial:0.5)-0.72)/(0.98-0.72)))
            return 1-t*t*(3-2*t)
        }
        fileprivate func sample(_ p:SIMD2<Float>,pad:Float)->Float {
            let q=uv(p),n=size
            let factor=Float(Double(n-1)/Double(n)),bias=Float(0.5/Double(n))
            let x=(min(1-pad,max(pad,q.x))*factor+bias)*Float(n)-0.5
            let z=(min(1-pad,max(pad,q.y))*factor+bias)*Float(n)-0.5
            let i=min(n-1,max(0,Int(floor(x)))),j=min(n-1,max(0,Int(floor(z))))
            let r=min(n-1,i+1),b=min(n-1,j+1)
            func h(_ x:Int,_ y:Int)->Float {Float(Float16(bitPattern:height[y*n+x]))}
            let a=h(i,j),right=h(r,j),bottom=h(i,b),corner=h(r,b)
            let top=a+(right-a)*(x-Float(i)),low=bottom+(corner-bottom)*(x-Float(i))
            return top+(low-top)*(z-Float(j))
        }
    }

    /// Original terrain-dem-sampler base/mid/detail texture blend at a
    /// regular footprint site. Require complete base support; the unbound
    /// outer procedural land/ocean shader is never admitted as city ground.
    public static func cityGround(at site:SIMD2<Float>,tiers:[CityGroundTier])->Float? {
        guard site.x.isFinite,site.y.isFinite,tiers.count==3,
              tiers.map(\.tier)==[0,1,2],tiers[0].supportsBase(site) else {return nil}
        let base=tiers[0].sample(site,pad:0.0005)
        let moving=tiers[1].sample(site,pad:0.0008)
        let detail=tiers[2].sample(site,pad:0.0008)
        let blended=base+(moving-base)*tiers[1].weight(site)
        return max(0,blended+(detail-blended)*tiers[2].weight(site))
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

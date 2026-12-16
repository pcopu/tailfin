// View-weighted jobs and idle pump order from Felix Yang's MIT Tailfin
// world/streaming/{tile-scheduler,atlas-streamer,cascade-pump}.ts.
import Foundation

public enum TerrainTilePriority {
    public enum Tier:Int,CaseIterable,Sendable { case far,mid,detail }
    public struct Job:Sendable {
        public let address:TerrainStream.Address
        public let dem,color:Bool
        public let weight:Double
        public var keys:[SurfaceStream.Key] {
            var keys=[SurfaceStream.Key]()
            if dem {keys.append(.init(address:address,layer:.elevation))}
            if color {keys.append(.init(address:address,layer:.imagery))}
            return keys
        }
    }

    public static func jobs(anchor:GeoAnchor,layout:AdaptiveTerrainLayout,tier:Tier,
                            center:SIMD2<Double>,forward:SIMD2<Double>,detailWindow:Double,
                            priorityFarOnly:Bool=false,available:(SurfaceStream.Key)->Bool={_ in false})->[Job] {
        guard let lat=anchor.coordinates(at:anchor.center)?.x,abs(lat)<=85.05,
              center.x.isFinite,center.y.isFinite,forward.x.isFinite,forward.y.isFinite,
              (920...28_000).contains(detailWindow) else {return []}
        var jobs=[Job](),seen=Set<TerrainStream.Address>()
        func push(_ zoom:Int,_ radius:Double,dem:Bool=true,bias:Double=0) {
            let half=SIMD2<Double>(repeating:radius)
            guard let tl=anchor.tileFraction(world:center-half,zoom:zoom),
                  let br=anchor.tileFraction(world:center+half,zoom:zoom),
                  abs(tl.x)<1e12,abs(br.x)<1e12,abs(tl.y)<1e12,abs(br.y)<1e12 else {return}
            let minX=Int(floor(tl.x)),maxX=Int(floor(br.x)),n=1<<zoom
            let minY=max(0,Int(floor(tl.y))),maxY=min(n-1,Int(floor(br.y)))
            // Fitted source layouts fit at most 23 tiles/axis. Retain a hard bound on malformed inputs.
            guard minX<=maxX,maxX-minX<=32,minY<=maxY,maxY-minY<=32 else {return}
            for y in minY...maxY {for unwrappedX in minX...maxX {
                let tile=TerrainStream.Address(zoom:zoom,x:(unwrappedX%n+n)%n,y:y)
                guard !seen.contains(tile) else {continue}
                let needDEM=dem && !available(.init(address:tile,layer:.elevation))
                let needColor = !available(.init(address:tile,layer:.imagery))
                guard needDEM || needColor,
                      let box=anchor.worldBounds(tileX:unwrappedX,tileY:y,zoom:zoom) else {continue}
                seen.insert(tile)
                let delta=(box.min+box.max)*0.5-center,d2=delta.x*delta.x+delta.y*delta.y,d=sqrt(d2)
                let distance=d<1e-3 ? 0:d2*(0.885-0.565*((delta.x*forward.x+delta.y*forward.y)/d))
                jobs.append(Job(address:tile,dem:needDEM,color:needColor,weight:distance+bias))
            }}
        }
        let cap:Int
        switch tier {
        case .far:
            push(layout.far-1,110_000)
            if !priorityFarOnly {push(layout.far,75_000,bias:1.5e9);push(layout.far,110_000,bias:4.5e9)}
            cap=priorityFarOnly ? Int.max:32
        case .mid:
            push(layout.mid,32_000);push(layout.midColor,32_000,dem:false,bias:1.1e8)
            cap=40
        case .detail:
            let half=detailWindow*0.5
            if layout.detail<=layout.detailColor {
                for z in layout.detail...layout.detailColor {
                    push(z,half,dem:z==layout.detail,bias:Double(z-layout.detail)*half*half*0.06)
                }
            }
            cap=44
        }
        return Array(jobs.sorted {$0.weight<$1.weight}.prefix(cap))
    }

    /// Mirrors the idle branch only. Movement/profile changes outrank this pass.
    public static func idleOrder(nowMS:Double,lastMS:Double,detailPending:Int,farPending:Int)->[Tier] {
        guard detailPending>=0,farPending>=0,detailPending<12,nowMS-lastMS>=260 else {return []}
        return detailPending<6 && farPending<8 ? [.detail,.mid,.far]:[.detail,.mid]
    }
}

// Original MIT Tailfin capture-coverage.ts and tile-layout.ts takeProfile.
import Foundation

public struct CaptureTerrainPlan:Sendable {
    public struct Profile:Sendable {
        public let window:Double
        public var bias:Double {0}
        public var recenter:Double {window/4}
        public var zoom:Int {19}
        public init(_ span:Double)throws {
            guard span.isFinite,(920...28000).contains(span) else {throw ShowcasePlan.Issue.detail}
            window=span
        }
    }
    public struct Window:Sendable {
        public let center:SIMD2<Double>,span:Double
        public var origin:SIMD2<Double> {center-SIMD2(repeating:span/2)}
        public func covers(_ p:SIMD2<Double>)->Bool {
            let d=p-center;return max(abs(d.x),abs(d.y))<=span/2
        }
        public init(center:SIMD2<Double>,span:Double) {self.center=center;self.span=span}
    }
    public let profile:Profile,layout:AdaptiveTerrainLayout,windows:[Window]
    public let dem:[TerrainStream.Address],imagery:[TerrainStream.Address]
    public var levels:[SurfaceStream.Level] {[
        .init(dem:layout.far,color:layout.far),
        .init(dem:layout.mid,color:layout.midColor),
        .init(dem:layout.detail,color:layout.detailColor)]}

    public init(anchor:GeoAnchor,span:Double,far:SIMD2<Double>,mid:SIMD2<Double>,target:SIMD2<Double>)throws {
        let p=try Profile(span)
        guard let lat=anchor.coordinates(at:anchor.center)?.x,let layout=AdaptiveTerrainLayout(latitude:lat,capture:p),
              [far,mid,target].allSatisfy({$0.x.isFinite && $0.y.isFinite}) else {throw ShowcasePlan.Issue.detail}
        let detail=SIMD2(floor(target.x+0.5),floor(target.y+0.5))
        let windows=[Window(center:far,span:220000),Window(center:mid,span:64000),Window(center:detail,span:span)]
        var dem=[TerrainStream.Address](),imagery=[TerrainStream.Address]()
        var seenD=Set<TerrainStream.Address>(),seenI=Set<TerrainStream.Address>()
        func inspect(_ i:Int,_ z:Int,_ elevation:Bool)throws {
            let w=windows[i]
            guard let a=anchor.tileFraction(world:w.origin,zoom:z),
                  let b=anchor.tileFraction(world:w.origin+SIMD2(repeating:w.span),zoom:z),
                  [a.x,a.y,b.x,b.y].allSatisfy({$0.isFinite && abs($0)<1e9})
            else {throw ShowcasePlan.Issue.detail}
            let x0=Int(floor(min(a.x,b.x))),x1=Int(floor(max(a.x,b.x)))
            let y0=max(0,Int(floor(min(a.y,b.y)))),y1=min((1<<z)-1,Int(floor(max(a.y,b.y))))
            guard y0<=y1,(x1-x0+1)*(y1-y0+1)<=4096,dem.count+imagery.count<32768
            else {throw ShowcasePlan.Issue.detail}
            for y in y0...y1 {for x in x0...x1 {
                let n=1<<z,t=TerrainStream.Address(zoom:z,x:(x%n+n)%n,y:y)
                if elevation,seenD.insert(t).inserted {dem.append(t)}
                if seenI.insert(t).inserted {imagery.append(t)}
            }}
        }
        try inspect(0,layout.far-1,true);try inspect(0,layout.far,true)
        try inspect(1,layout.mid,true);try inspect(1,layout.midColor,false)
        if layout.detail<=layout.detailColor {
            for z in layout.detail...layout.detailColor {try inspect(2,z,z==layout.detail)}
        }
        guard !dem.isEmpty,!imagery.isEmpty else {throw ShowcasePlan.Issue.detail}
        self.profile=p;self.layout=layout;self.windows=windows;self.dem=dem;self.imagery=imagery
    }
}

/// A frozen offline capture stage may not publish against a replaced epoch.
public actor CaptureTerrainEpoch {
    private var epoch:UInt64=0
    public init() {}
    public func begin()->UInt64 {epoch &+= 1;return epoch}
    public func ensure(_ token:UInt64)throws {
        try Task.checkCancellation()
        guard token==epoch else {throw RollingAtlasSource.Issue.stale}
    }
}

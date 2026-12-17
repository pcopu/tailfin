import Foundation

/// Provider-neutral rolling terrain assembly. Missing tiles never become sea
/// level and only a complete mesh replaces the last usable generation.
public actor TerrainStream {
    public struct Address: Hashable, Sendable {
        public let zoom:Int, x:Int, y:Int
        public init(zoom:Int,x:Int,y:Int) { (self.zoom,self.x,self.y)=(zoom,x,y) }
    }
    public typealias Provider = @Sendable (Address) async throws -> TerrariumTile?
    public struct Window: Sendable {
        public let mesh:GroundMesh
        public let addresses:[Address]
        public let generation:UInt64
        /// Analytic boundary samples, never cached or counted as provider tiles.
        public let proceduralPolarSamples:Int
    }
    public enum PolarBoundary:String,Equatable,Sendable {
        case refuse="off",originalBrowser="original-browser"
        case originalBrowserContinuation="original-browser-continuation"
        public var enabled:Bool {self != .refuse}
    }
    public enum Issue: Error, Equatable { case configuration, coverage, superseded, missing(Address) }
    private let anchor:GeoAnchor, zoom:Int, count:Int, capacity:Int
    private let spacing:Double, shift:Double
    private let provider:Provider
    private let polarBoundary:PolarBoundary
    private var generation:UInt64=0, tileOrder:[Address]=[], cache:[Address:TerrariumTile]=[:]
    public private(set) var current:Window?

    public init(anchor:GeoAnchor,zoom:Int,count:Int=129,spacing:Double=125,capacity:Int=32,
                polarBoundary:PolarBoundary = .refuse,provider:@escaping Provider) throws {
        guard (0...22).contains(zoom), (3...257).contains(count), count%2==1,
              (20...1000).contains(spacing), (1...128).contains(capacity) else { throw Issue.configuration }
        self.anchor=anchor;self.zoom=zoom;self.count=count;self.spacing=spacing;self.capacity=capacity
        self.provider=provider;self.polarBoundary=polarBoundary
        shift=Double(max(1,count/4))*spacing
    }

    /// A new orthogonal chart uses the same admitted provider and disk
    /// cache, but never inherits the previous chart's in-flight requests
    /// or assembled terrain window.
    public func reanchored(at anchor:GeoAnchor)throws->TerrainStream {
        try TerrainStream(anchor:anchor,zoom:zoom,count:count,spacing:spacing,capacity:capacity,
                          polarBoundary:polarBoundary,provider:provider)
    }

    private func footprint(around center:SIMD2<Double>) throws -> (origin:SIMD2<Double>,addresses:[Address]) {
        guard center.x.isFinite,center.y.isFinite else { throw Issue.configuration }
        let c=SIMD2(floor(center.x/shift+0.5),floor(center.y/shift+0.5))*shift
        let radius=Double(count/2)*spacing, origin=c-SIMD2(repeating:radius)
        return (origin,try Self.addresses(anchor:anchor,zoom:zoom,min:origin,max:c+SIMD2(repeating:radius),
                                          limit:capacity,polarBoundary:polarBoundary))
    }

    /// Predict the exact bilinear tile reads without opening a tile or modifying the cache.
    public func plan(around center:SIMD2<Double>) throws -> [Address] {
        try footprint(around:center).addresses
    }

    public func update(around center:SIMD2<Double>) async throws -> Window {
        let (origin,addresses)=try footprint(around:center)
        try Task.checkCancellation()
        generation &+= 1
        let request=generation
        if let current,current.mesh.origin==origin { return current }
        var tiles=[EarthElevation.Key:TerrariumTile]()
        for address in addresses {
            try Task.checkCancellation()
            let tile:TerrariumTile
            if let cached=cache[address] { tile=cached }
            else {
                let loaded=try await provider(address)
                guard generation==request else { throw Issue.superseded }
                try Task.checkCancellation()
                guard let loaded else { throw Issue.missing(address) }
                tile=loaded
            }
            touch(address,tile)
            tiles[.init(x:address.x,y:address.y)]=tile
        }
        var synthetic=0
        let isBoundary=polarBoundary.enabled,n=Double(1<<zoom)
        guard let earth=EarthElevation(zoom:zoom,tiles:tiles),
              let mesh=GroundMesh(count:count,spacing:spacing,origin:origin,sample:{ point in
                  guard let fraction=anchor.tileFraction(world:point,zoom:zoom) else {return nil}
                  if isBoundary && (fraction.y<0 || fraction.y>=n) {
                      synthetic+=1
                      return PolarTerrain.height(north:fraction.y<0,world:point)
                  }
                  return earth.height(fraction:fraction,clampPolarAperture:isBoundary).map {
                      isBoundary ? min(9_200,max(-450,$0)):$0
                  }
              })
        else { throw Issue.coverage }
        try Task.checkCancellation()
        let window=Window(mesh:mesh,addresses:addresses,generation:request,proceduralPolarSamples:synthetic)
        current=window
        return window
    }

    private func touch(_ address:Address,_ tile:TerrariumTile) {
        tileOrder.removeAll { $0==address }
        tileOrder.append(address)
        cache[address]=tile
        if tileOrder.count>capacity { cache.removeValue(forKey:tileOrder.removeFirst()) }
    }

    /// Enumerate every tile potentially sampled by bilinear filtering, including
    /// both sides of the longitude seam. Never wrap latitude through a pole.
    public static func addresses(anchor:GeoAnchor,zoom:Int,min lower:SIMD2<Double>,max upper:SIMD2<Double>,
                                 limit:Int,polarBoundary:PolarBoundary = .refuse) throws -> [Address] {
        try addressWindow(anchor:anchor,zoom:zoom,lower:lower,upper:upper,limit:limit,maximum:128,polarBoundary:polarBoundary)
    }

    /// Inventory only: enumerate a bounded local footprint without calling a
    /// provider, widening normal request admission, or materializing rasters.
    public static func localCoverageInventory(anchor:GeoAnchor,zoom:Int,min lower:SIMD2<Double>,
                                              max upper:SIMD2<Double>)throws->[Address] {
        try addressWindow(anchor:anchor,zoom:zoom,lower:lower,upper:upper,limit:512,maximum:512,polarBoundary:.refuse)
    }

    /// The source Alpine moving profile can be just under 22 tiles wide.
    /// Its fractional alignment and bilinear endpoints can occupy 24 tiles on
    /// either axis; only the sealed opt-in reader gets this bounded envelope.
    static func alpineMovingDetailInventory(anchor:GeoAnchor,zoom:Int,min lower:SIMD2<Double>,
                                            max upper:SIMD2<Double>)throws->[Address] {
        try addressWindow(anchor:anchor,zoom:zoom,lower:lower,upper:upper,limit:576,maximum:576,
                          polarBoundary:.refuse,axisLimit:24)
    }

    private static func addressWindow(anchor:GeoAnchor,zoom:Int,lower:SIMD2<Double>,upper:SIMD2<Double>,
                                      limit:Int,maximum:Int,polarBoundary:PolarBoundary,axisLimit:Int?=nil)throws->[Address] {
        guard lower.x<=upper.x,lower.y<=upper.y,(1...maximum).contains(limit),
              let a=anchor.tileFraction(world:lower,zoom:zoom),let b=anchor.tileFraction(world:upper,zoom:zoom)
        else { throw Issue.configuration }
        let n=1<<zoom,w=Double(TerrariumTile.width), width=Double(n)*w
        let rawMin=(a*w)-SIMD2(repeating:0.5),rawMax=(b*w)-SIMD2(repeating:0.5)
        let southMin,southMax:Double
        if polarBoundary.enabled {
            let continuation=polarBoundary == .originalBrowserContinuation
            if continuation {
                guard anchor.originalPolarContinuation(at:lower) != nil,
                      anchor.originalPolarContinuation(at:upper) != nil else {throw Issue.coverage}
            }
            // Only the explicit continuation may be entirely procedural.
            // An empty address list cannot enqueue or populate raster tiles.
            guard a.y<Double(n),b.y>=0 else {
                if continuation {return []}
                throw Issue.coverage
            }
            southMin=min(width-1,max(0,rawMin.y));southMax=min(width-1,max(0,rawMax.y))
            guard southMin<=southMax else {throw Issue.coverage}
        } else {
            guard rawMin.y>=0,rawMax.y<=width-1 else {throw Issue.coverage}
            southMin=rawMin.y;southMax=rawMax.y
        }
        let dx=rawMax.x-rawMin.x
        guard dx.isFinite,dx>=0,dx<=Double(limit)*w else { throw Issue.configuration }
        let x=rawMin.x.truncatingRemainder(dividingBy:width)
        guard x.isFinite else { throw Issue.coverage }
        let minX=Int(floor(floor(x)/w)),maxX=Int(floor(ceil(x+dx)/w))
        let minY=Int(floor(floor(southMin)/w)),maxY=Int(floor(ceil(southMax)/w))
        if let axisLimit,(maxX-minX+1>axisLimit || maxY-minY+1>axisLimit) {throw Issue.configuration}
        var seen=Set<Address>(),result=[Address]()
        for y in minY...maxY {
            for x in minX...maxX {
                let a=Address(zoom:zoom,x:(x%n+n)%n,y:y)
                if seen.insert(a).inserted {
                    guard result.count<limit else { throw Issue.configuration }
                    result.append(a)
                }
            }
        }
        return result
    }
}

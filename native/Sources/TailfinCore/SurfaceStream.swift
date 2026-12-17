import Foundation

/// Fully local/injected streaming contract. Sources return decoded bytes,
/// never transport credentials. An incomplete pair cannot become a surface.
public actor SurfaceStream {
    public enum Layer:String,Sendable,Hashable {case elevation,imagery}
    public struct Key:Sendable,Hashable {
        public let address:TerrainStream.Address
        public let layer:Layer
        public init(address:TerrainStream.Address,layer:Layer) {self.address=address;self.layer=layer}
    }
    public struct Level:Sendable,Equatable {
        public let dem,color:Int
        public init(dem:Int,color:Int) {self.dem=dem;self.color=color}
    }
    public struct Snapshot:Sendable {
        public let mesh:GroundMesh
        /// Sampled sRGB bytes over the same grid as mesh; rows run north to south.
        public let rgba:[UInt8]
        public var buildings:[VectorBuildingMesh.Vertex] = []
        public let level:Level
        public let generation:UInt64
        public var mixedLevels:Level? // Maximum contributing zooms; level is the guaranteed minimum.
        fileprivate var spatialDetail:SpatialDetail?
        /// Quality is evaluated in the fixed provider chart, one admitted
        /// grid sample at a time. Nil means an older caller has no source
        /// signature, not that a mixed replacement may drop actual coverage.
        func improvesDetail(over old:Snapshot)->Bool? {
            guard mesh.origin==old.mesh.origin,mesh.spacing==old.mesh.spacing,
                  mesh.count==old.mesh.count else {return false}
            guard spatialDetail != nil || old.spatialDetail != nil else {return nil}
            if let prior=old.spatialDetail,let next=spatialDetail,
               prior.location != next.location || prior.origin != next.origin {return false}
            func uniform(_ scene:Snapshot)->UInt16? {
                guard scene.mixedLevels==nil || scene.mixedLevels==scene.level,
                      (0...22).contains(scene.level.dem),(0...22).contains(scene.level.color) else {return nil}
                return SpatialDetail.code(scene.level.dem,scene.level.color,scene.level.color)
            }
            let prior=old.spatialDetail?.values,next=spatialDetail?.values
            let onePrior=uniform(old),oneNext=uniform(self)
            guard prior != nil || onePrior != nil,next != nil || oneNext != nil else {return false}
            let n=mesh.count*mesh.count
            guard (prior?.count ?? n)==n,(next?.count ?? n)==n else {return false}
            var improved=false
            for i in 0..<n {
                let a=prior?[i] ?? onePrior!,b=next?[i] ?? oneNext!
                guard b>>10 >= a>>10,(b>>5 & 31) >= (a>>5 & 31),(b & 31) >= (a & 31)
                else {return false}
                improved = improved || b != a
            }
            return improved && (rgba != old.rgba || mesh.heights != old.mesh.heights)
        }
        public init(mesh:GroundMesh,rgba:[UInt8],buildings:[VectorBuildingMesh.Vertex]=[],level:Level,
                    generation:UInt64,mixedLevels:Level?=nil) {
            self.mesh=mesh;self.rgba=rgba;self.buildings=buildings;self.level=level
            self.generation=generation;self.mixedLevels=mixedLevels
        }
    }
    fileprivate struct SpatialDetail:Sendable {
        let location,origin:SIMD2<Double>
        let values:[UInt16]
        static func code(_ dem:Int,_ base:Int,_ top:Int)->UInt16 {
            UInt16(dem<<10 | base<<5 | top)
        }
    }
    public struct Result:Sendable {
        public enum Detail:String,Sendable {case base,detail,retained}
        public let surface:Snapshot
        public let status:Detail
        public let openingRGB:OpeningRGB?
        fileprivate init(surface:Snapshot,status:Detail,openingRGB:OpeningRGB?=nil) {
            (self.surface,self.status,self.openingRGB)=(surface,status,openingRGB)
        }
    }

    /// A one-shot view of the decoded RGB already used by a fresh fixed
    /// assembly. No reader, cache callback, or mutable frame state is retained.
    public struct OpeningRGB:Sendable {
        public static let side=320
        fileprivate let owner:ObjectIdentifier
        fileprivate let anchor:GeoAnchor
        fileprivate let snapshot:Snapshot
        fileprivate let tiles:[TerrainStream.Address:Data]

        public func matches(stream:SurfaceStream,anchor:GeoAnchor,snapshot other:Snapshot)->Bool {
            let a=snapshot.mesh,b=other.mesh
            return owner==ObjectIdentifier(stream) && self.anchor==anchor &&
                snapshot.generation==other.generation && snapshot.level==other.level &&
                snapshot.mixedLevels==nil && other.mixedLevels==nil &&
                a.count==b.count && a.origin==b.origin && a.spacing==b.spacing &&
                a.heights==b.heights && snapshot.rgba==other.rgba && other.buildings.isEmpty
        }

        // In raw source pixel-center coordinates the entire contributing
        // texel occupies [index-.5,index+.5]. Equality is not positive margin.
        static func containsSourceBoxes(first:Double,last:Double,lo:Double,hi:Double)->Bool {
            let margin=0.00001 // larger than raw-coordinate rounding through zoom 22
            return [first,last,lo,hi].allSatisfy(\.isFinite) && first<=last &&
                floor(first-margin)-0.5>lo+margin && ceil(last+margin)+0.5<hi-margin
        }

        public func areaRGBA(stream:SurfaceStream,anchor:GeoAnchor,snapshot other:Snapshot)->[UInt8]? {
            guard matches(stream:stream,anchor:anchor,snapshot:other),
                  !tiles.isEmpty,tiles.count<=24,!Task.isCancelled else {return nil}
            let m=snapshot.mesh,n=Self.side,span=Double(m.count-1)*m.spacing
            guard m.count==129 || m.count==257,span.isFinite,span>0,
                  m.origin==SIMD2(repeating:-span*0.5) else {return nil}
            let zoom=snapshot.level.color,step=span/Double(n),end=m.origin+SIMD2(repeating:span)
            let offset=SIMD2(repeating:step*0.5),texel=Double(TerrariumTile.width)
            guard let low=anchor.tileFraction(world:m.origin,zoom:zoom),
                  let high=anchor.tileFraction(world:end,zoom:zoom),
                  let first=anchor.tileFraction(world:m.origin+offset,zoom:zoom),
                  let last=anchor.tileFraction(world:end-offset,zoom:zoom) else {return nil}
            let half=SIMD2(repeating:0.5),a=low*texel-half,b=high*texel-half
            let u=first*texel-half,v=last*texel-half,limit=Double(1<<zoom)*texel
            // One finite unwrapped chart only. Wrapped/polar edges, even if
            // the regular paired sampler can read them, are not this arm.
            guard a.x>=0,a.y>=0,b.x<limit-1,b.y<limit-1,
                  b.x-a.x>=Double(n),b.y-a.y>=Double(n),
                  Self.containsSourceBoxes(first:u.x,last:v.x,lo:a.x,hi:b.x),
                  Self.containsSourceBoxes(first:u.y,last:v.y,lo:a.y,hi:b.y)
            else {return nil}

            var rgba=[UInt8](repeating:255,count:n*n*4)
            for y in 0..<n {
                guard !Task.isCancelled else {return nil}
                for x in 0..<n {
                    let world=m.origin+(SIMD2(Double(x),Double(y))+half)*step
                    guard let coord=anchor.tileFraction(world:world,zoom:zoom),
                          let rgb=SurfaceStream.color(coord,zoom:zoom,tiles:tiles) else {return nil}
                    let index=(y*n+x)*4
                    rgba[index]=rgb.x;rgba[index+1]=rgb.y;rgba[index+2]=rgb.z
                }
            }
            return rgba
        }
    }
    public enum Issue:Error {case uncovered,stale,invalid,missing(Key)}
    public typealias Source=@Sendable (Key) async throws -> Data?
    let anchor:GeoAnchor,spacing:Double,count:Int,capacity:Int
    public typealias Overlay=@Sendable (GeoAnchor,GroundMesh,[UInt8]) throws->([UInt8],[VectorBuildingMesh.Vertex])
    private let source:Source
    private let overlay:Overlay?
    private let budgetFallbacks:[Level]
    private let fixedLayerLimit:Int?
    private let sealedAlpineSource:Bool
    private var generation:UInt64=0,cache=[Key:Data](),lru=[Key]()
    private struct WarmScope:Equatable {
        let layout:AdaptiveTerrainLayout,tier:TerrainTilePriority.Tier,center:SIMD2<Double>,window:Double
    }
    private var unavailable=Set<Key>(),warmOrder=[Key](),warmSeen=Set<Key>()
    private var warmScope:WarmScope?,warmSequence:UInt64=0
    public private(set) var current:Snapshot?
    public init(anchor:GeoAnchor,spacing:Double,count:Int=129,budget:Int=48,overlay:Overlay?=nil,budgetFallbacks:[Level]=[],
                fixedLayerLimit:Int?=nil,sealedAlpineSource:Bool=false,source:@escaping Source)throws {
        guard (20...1000).contains(spacing),(9...257).contains(count),count%2==1,(8...96).contains(budget),
              fixedLayerLimit.map({(1...128).contains($0)}) ?? true else {throw Issue.invalid}
        if sealedAlpineSource {
            let reference=FlightRegion.swissAlps.reference,span=Double(count-1)*spacing
            guard fixedLayerLimit==nil,overlay==nil,budgetFallbacks.isEmpty,anchor.center == .zero,
                  let center=anchor.coordinates(at:.zero),abs(center.x-reference.x)<1e-9,abs(center.y-reference.y)<1e-9,
                  [220_000.0,64_000,28_000].contains(where:{abs(span-$0)<0.01})
            else {throw Issue.invalid}
        }
        (self.anchor,self.spacing,self.count,self.capacity,self.source)=(anchor,spacing,count,budget,source)
        self.overlay=overlay;self.budgetFallbacks=budgetFallbacks;self.fixedLayerLimit=fixedLayerLimit
        self.sealedAlpineSource=sealedAlpineSource
    }
    /// A transaction can stage different coverage without replacing an actor's admitted snapshot.
    public func stagingFork()throws->SurfaceStream {
        try SurfaceStream(anchor:anchor,spacing:spacing,count:count,budget:capacity,overlay:overlay,
                          budgetFallbacks:budgetFallbacks,fixedLayerLimit:fixedLayerLimit,sealedAlpineSource:sealedAlpineSource,source:source)
    }
    public func cancelPending() {
        generation &+= 1;unavailable.removeAll();warmOrder.removeAll();warmSeen.removeAll();warmScope=nil
    }
    /// Prime selected decoded bytes only. This does not move or admit a
    /// surface, write a cache file, synthesize a tile, or enlarge the LRU.
    public func warm(layout:AdaptiveTerrainLayout,tier:TerrainTilePriority.Tier,
                     at center:SIMD2<Double>,forward:SIMD2<Double>,window:Double,limit:Int) async throws -> (reads:Int,hits:Int) {
        guard !sealedAlpineSource,(1...12).contains(limit) else {return (0,0)}
        let scope=WarmScope(layout:layout,tier:tier,center:center,window:window)
        if scope != warmScope {warmSeen.removeAll();warmScope=scope}
        warmSequence &+= 1
        let ticket=generation,sequence=warmSequence
        func verify()throws {
            try check(ticket)
            guard sequence==warmSequence else {throw Issue.stale}
        }
        let ordered=TerrainTilePriority.jobs(anchor:anchor,layout:layout,tier:tier,center:center,
            forward:forward,detailWindow:window,available:{
                cache[$0] != nil || unavailable.contains($0) || warmSeen.contains($0)
            })
        var reads=0,hits=0
        for key in ordered.lazy.flatMap(\.keys).prefix(min(limit,1024-warmSeen.count)) {
            try verify()
            reads+=1
            let bytes:Data?
            do {bytes=try await source(key)}
            catch {try verify();bytes=nil}
            try verify()
            if let bytes,bytes.count==TerrainSourceCascade.rgbBytes {
                remember(bytes,key)
                warmOrder.append(key);warmSeen.insert(key)
                hits+=1
            }
            else if unavailable.count<1024 {unavailable.insert(key)}
        }
        return (reads,hits)
    }
    private func remember(_ bytes:Data,_ key:Key) {
        cache[key]=bytes;lru.removeAll {$0==key};lru.append(key)
        if lru.count>capacity {
            let evicted=lru.removeFirst();cache.removeValue(forKey:evicted);warmOrder.removeAll {$0==evicted}
        }
        unavailable.remove(key)
    }
    private func footprint(_ point:SIMD2<Double>,snap:Double?=nil,window:Double?=nil)throws -> (SIMD2<Double>,SIMD2<Double>) {
        guard point.x.isFinite,point.y.isFinite else {throw Issue.invalid}
        let step=snap ?? Double(count/4)*spacing
        guard step.isFinite,step>=1 else {throw Issue.invalid}
        let c=snap==nil ? SIMD2((point.x/step).rounded(),(point.y/step).rounded())*step
            : SIMD2(floor(point.x/step+0.5),floor(point.y/step+0.5))*step
        let span=(window ?? Double(count-1)*spacing)*0.5
        guard span.isFinite,(4...110_000).contains(span) || window==nil else {throw Issue.invalid}
        return (c-SIMD2(repeating:span),c+SIMD2(repeating:span))
    }
    /// A local pair has one fixed-size lattice. Keep the normal snapped
    /// aircraft window if it contains the target; otherwise try a balanced,
    /// snapped placement that fits both points (and the imminent aircraft).
    /// The planner never reads a tile or expands the configured window.
    public func framingCenters(around start:SIMD2<Double>,subject:SIMD2<Double>,lead:SIMD2<Double>?=nil)->[SIMD2<Double>] {
        let points=[start,subject,lead ?? start]
        guard points.allSatisfy({$0.x.isFinite && $0.y.isFinite}) else {return []}
        let radius=Double(count/2)*spacing,step=Double(count/4)*spacing
        var lo=SIMD2<Double>(),hi=SIMD2<Double>(),mid=SIMD2<Double>()
        for i in 0..<2 {
            let lower=points.map {$0[i]}.min()!,upper=points.map {$0[i]}.max()!
            lo[i]=ceil((upper-radius)/step);hi[i]=floor((lower+radius)/step)
            guard lo[i].isFinite,hi[i].isFinite,lo[i]<=hi[i] else {return []}
            let preferred=((lower*0.5+upper*0.5)/step).rounded()
            mid[i]=min(hi[i],max(lo[i],preferred))
        }
        let nominal=SIMD2((start.x/step).rounded(),(start.y/step).rounded())
        let centered=mid*step
        guard centered.x.isFinite,centered.y.isFinite else {return []}
        let inside=(lo.x...hi.x).contains(nominal.x) && (lo.y...hi.y).contains(nominal.y)
        guard inside else {return [centered]}
        let natural=nominal*step
        return natural==centered ? [natural]:[natural,centered]
    }
    private func keys(origin:SIMD2<Double>,end:SIMD2<Double>,level:Level,fixed:Bool=true,
                      alpineDetail:SurfaceDetail.Profile?=nil)throws -> [Key] {
        // A complete explicitly authored fixed window may need more read tiles
        // than the persistent working cache. Adaptive admission stays unchanged.
        let limit=fixed ? (fixedLayerLimit ?? capacity/2):capacity/2
        if fixed,sealedAlpineSource {
            let span=Double(count-1)*spacing
            guard let layout=AdaptiveTerrainLayout(latitude:FlightRegion.swissAlps.reference.x,
                                                   profile:SurfaceDetail.profile(altitude:7000)) else {throw Issue.invalid}
            let exact:Level
            if let profile=alpineDetail {
                guard abs(span-28_000)<0.01,
                      abs((end.x-origin.x)-Double(profile.window))<1e-6,
                      abs((end.y-origin.y)-Double(profile.window))<1e-6,
                      let detail=AdaptiveTerrainLayout(latitude:FlightRegion.swissAlps.reference.x,profile:profile)
                else {throw Issue.invalid}
                exact=Level(dem:detail.detail,color:detail.detailColor)
            } else if abs(span-220_000)<0.01 {exact=Level(dem:layout.far,color:layout.far)}
            else if abs(span-64_000)<0.01 {exact=Level(dem:layout.mid,color:layout.midColor)}
            else {exact=Level(dem:layout.detail,color:layout.detailColor)}
            guard level==exact else {throw Issue.invalid}
        }
        func tiles(_ zoom:Int)throws->[TerrainStream.Address] {
            if fixed,sealedAlpineSource {
                if alpineDetail != nil {
                    return try TerrainStream.alpineMovingDetailInventory(anchor:anchor,zoom:zoom,min:origin,max:end)
                }
                return try TerrainStream.localCoverageInventory(anchor:anchor,zoom:zoom,min:origin,max:end)
            }
            return try TerrainStream.addresses(anchor:anchor,zoom:zoom,min:origin,max:end,limit:limit)
        }
        let dem=try tiles(level.dem),rgb=try tiles(level.color)
        return dem.map{Key(address:$0,layer:.elevation)}+rgb.map{Key(address:$0,layer:.imagery)}
    }
    public func plan(at point:SIMD2<Double>,level:Level)throws -> [Key] {
        let (origin,end)=try footprint(point)
        return try keys(origin:origin,end:end,level:level)
    }
    public func admittedBudgetLevel(at point:SIMD2<Double>,requested:Level)throws->Level {
        for level in [requested]+budgetFallbacks {
            if (try? plan(at:point,level:level)) != nil {return level}
        }
        throw Issue.uncovered
    }
    public func request(at point:SIMD2<Double>,base:Level,detail:Level?=nil,snap:Double?=nil,
                        retainOpeningRGB:Bool=false)async throws -> Result {
        let (origin,end)=try footprint(point,snap:snap)
        let retain=retainOpeningRGB && generation==0 && current==nil && cache.isEmpty &&
            detail==nil && snap==nil && overlay==nil && budgetFallbacks.isEmpty &&
            fixedLayerLimit==nil && !sealedAlpineSource && (point-anchor.center).x.magnitude<0.000001 && (point-anchor.center).y.magnitude<0.000001
        generation &+= 1
        let ticket=generation
        let levels:[Level]
        if budgetFallbacks.isEmpty {levels=detail.map {$0==base ? [base] : [$0,base]} ?? [base]}
        else if let admitted=try? admittedBudgetLevel(at:point,requested:detail ?? base) {levels=[admitted]}
        else {levels=[]}
        for (rank,level) in levels.enumerated() {
            do {
                if let current,current.mesh.origin==origin,current.level==level {
                    return Result(surface:current,status:detail==level && rank==0 && level != base ? .detail : .base)
                }
                let made=try await assemble(origin:origin,end:end,level:level,ticket:ticket,spacing:spacing,grid:count,
                                            retainOpeningRGB:retain)
                try check(ticket)
                current=made.surface
                return Result(surface:made.surface,status:detail==level && rank==0 && level != base ? .detail : .base,
                              openingRGB:made.openingRGB)
            } catch {
                try check(ticket)
                // Honest coarse retry on a missing or failed detail layer.
            }
        }
        if let current,current.mesh.height(at:point) != nil {return Result(surface:current,status:.retained)}
        throw Issue.uncovered
    }
    public struct ExactAlpineDetailPlan:Sendable {
        public let origin,end:SIMD2<Double>
        public let level:Level
        public let tiles:[Key]
    }
    /// Select exactly the stock highest local pair for a known optical span.
    /// This is not the shared adaptive parent/child admission or its LRU cap.
    public func planExactAlpineDetail(at point:SIMD2<Double>,snap:Double,
                                        profile:SurfaceDetail.Profile)throws->ExactAlpineDetailPlan {
        guard sealedAlpineSource,abs(Double(count-1)*spacing-28_000)<0.01,
              snap==min(500,Double(profile.recenter)*0.5),
              let layout=AdaptiveTerrainLayout(latitude:FlightRegion.swissAlps.reference.x,profile:profile)
        else {throw Issue.invalid}
        let (origin,end)=try footprint(point,snap:snap,window:Double(profile.window))
        let level=Level(dem:layout.detail,color:layout.detailColor)
        return try ExactAlpineDetailPlan(origin:origin,end:end,level:level,
            tiles:keys(origin:origin,end:end,level:level,alpineDetail:profile))
    }

    public func exactAlpineDetail(at point:SIMD2<Double>,snap:Double,
                                  profile:SurfaceDetail.Profile)async throws->Snapshot {
        let plan=try planExactAlpineDetail(at:point,snap:snap,profile:profile)
        let cell=Double(profile.window)/Double(count-1)
        generation &+= 1
        let ticket=generation
        if let current,current.mesh.origin==plan.origin,current.mesh.spacing==cell,current.level==plan.level {
            return current
        }
        let proposed=try await assemble(origin:plan.origin,end:plan.end,level:plan.level,ticket:ticket,spacing:cell,
                                        grid:count,alpineDetail:profile).surface
        try check(ticket)
        current=proposed
        return proposed
    }

    public func adaptive(at point:SIMD2<Double>,snap:Double,window:Double,levels:[Level],spatialDetail:Bool=false)async throws->Snapshot? {
        guard !sealedAlpineSource else {throw Issue.invalid}
        let (origin,end)=try footprint(point,snap:snap,window:window)
        let minimum=Int(ceil(window/1000))+1
        let grid=max(129,count,minimum+(minimum%2==0 ? 1:0))
        let sampleSpacing=window/Double(grid-1)
        generation &+= 1;let ticket=generation
        if let mixed=try await assembleCached(origin:origin,end:end,ticket:ticket,spacing:sampleSpacing,grid:grid,levels:levels,spatialDetail:spatialDetail) {
            try check(ticket)
            current=mixed
            return mixed
        }
        for level in levels.prefix(72) {
            try check(ticket)
            guard (try? keys(origin:origin,end:end,level:level,fixed:false)) != nil else {continue}
            if let current,current.mesh.origin==origin,current.mesh.spacing==sampleSpacing,current.level==level {return current}
            do {
                let staged=try await assemble(origin:origin,end:end,level:level,ticket:ticket,spacing:sampleSpacing,grid:grid,fixed:false).surface
                try check(ticket)
                current=staged
                return staged
            } catch {try check(ticket)}
        }
        return nil
    }
    private func assembleCached(origin:SIMD2<Double>,end:SIMD2<Double>,ticket:UInt64,spacing:Double,
                                grid:Int,levels:[Level],spatialDetail:Bool)async throws->Snapshot? {
        let demOrder=Array(Set(levels.prefix(72).map(\.dem))).sorted(by:>)
        let colorOrder=Array(Set(levels.prefix(72).map(\.color))).sorted()
        var dem=[TerrainStream.Address:TerrariumTile](),color=[TerrainStream.Address:Data]()
        // Reserve space separately for the two data layers; fetch coarse
        // coverage first so a large fine footprint cannot crowd out ancestry.
        for layer in [Layer.elevation,.imagery] {
            var remaining=capacity/2,calls=capacity
            let order=layer == .elevation ? demOrder.reversed().map {$0}:colorOrder
            for zoom in order {
                guard remaining>0,calls>0 else {break}
                let keys=try? TerrainStream.addresses(anchor:anchor,zoom:zoom,min:origin,max:end,limit:capacity/2)
                // A legal fine window can span more tiles than our working
                // set. Only incorporate already warmed, intersecting cells;
                // the real coarse/other pages must still cover every sample.
                let selected=keys ?? warmOrder.lazy.filter {
                    $0.layer==layer && $0.address.zoom==zoom && self.overlaps($0.address,origin:origin,end:end)
                }.map(\.address)
                for address in selected {
                    guard remaining>0,calls>0 else {break}
                    try check(ticket)
                    let key=Key(address:address,layer:layer)
                    let bytes:Data?
                    if let hit=cache[key] {bytes=hit}
                    else {
                        calls-=1
                        do {bytes=try await source(key)} catch {try check(ticket);continue}
                    }
                    try check(ticket)
                    guard let bytes,bytes.count==TerrainSourceCascade.rgbBytes else {continue}
                    remember(bytes,key)
                    remaining-=1
                    if layer == .elevation {dem[address]=TerrariumTile(rgb:Array(bytes),stride:3)}
                    else {color[address]=bytes}
                }
            }
        }
        let scene=CachedTerrainSamples(anchor:anchor,origin:origin,end:end,dem:dem,color:color,
                                       demOrder:demOrder,colorOrder:colorOrder)
        var demLow=22,demHigh=0,colorLow=22,colorHigh=0
        var samples=[UInt16]()
        if spatialDetail {samples.reserveCapacity(grid*grid)}
        guard let mesh=GroundMesh(count:grid,spacing:spacing,origin:origin,minimumSpacing:3,sample:{p in
            guard let v=scene.height(p) else {return nil}
            demLow=min(demLow,v.zoom);demHigh=max(demHigh,v.zoom)
            if spatialDetail {samples.append(SpatialDetail.code(v.zoom,0,0))}
            return v.metres
        }) else {return nil}
        var rgba=[UInt8]();rgba.reserveCapacity(grid*grid*4)
        for y in 0..<grid {
            try check(ticket)
            for x in 0..<grid {
                guard let v=scene.imagery(origin+SIMD2(Double(x),Double(y))*spacing) else {return nil}
                colorLow=min(colorLow,v.base);colorHigh=max(colorHigh,v.top)
                if spatialDetail {samples[y*grid+x] |= SpatialDetail.code(0,v.base,v.top)}
                rgba += [v.rgb.x,v.rgb.y,v.rgb.z,255]
            }
        }
        let (painted,buildings)=try overlay?(anchor,mesh,rgba) ?? (rgba,[])
        guard painted.count==rgba.count else {return nil}
        var snapshot=Snapshot(mesh:mesh,rgba:painted,buildings:buildings,level:.init(dem:demLow,color:colorLow),
                              generation:ticket,mixedLevels:.init(dem:demHigh,color:colorHigh))
        if spatialDetail,let source=anchor.coordinates(at:anchor.center) {
            snapshot.spatialDetail=SpatialDetail(location:source,origin:anchor.center,values:samples)
        }
        return snapshot
    }
    private func overlaps(_ address:TerrainStream.Address,origin:SIMD2<Double>,end:SIMD2<Double>)->Bool {
        let z=address.zoom,n=Double(1<<z)
        guard let a=anchor.tileFraction(world:origin,zoom:z),let b=anchor.tileFraction(world:end,zoom:z) else {return false}
        let center=(a.x+b.x)/2,tile=Double(address.x)+0.5
        let copy=tile+((center-tile)/n).rounded()*n,y=Double(address.y)
        return copy+0.5>=a.x && copy-0.5<=b.x && y+1>=a.y && y<=b.y
    }
    private func check(_ ticket:UInt64)throws {
        try Task.checkCancellation()
        guard generation==ticket else {throw Issue.stale}
    }
    private func assemble(origin:SIMD2<Double>,end:SIMD2<Double>,level:Level,ticket:UInt64,spacing:Double,
                          grid:Int,fixed:Bool=true,alpineDetail:SurfaceDetail.Profile?=nil,
                          retainOpeningRGB:Bool=false)async throws -> (surface:Snapshot,openingRGB:OpeningRGB?) {
        var heights=[EarthElevation.Key:TerrariumTile](),image=[TerrainStream.Address:Data]()
        for key in try keys(origin:origin,end:end,level:level,fixed:fixed,alpineDetail:alpineDetail) {
            try check(ticket)
            let bytes:Data
            if let hit=cache[key] {bytes=hit}
            else {
                let supplied=try await source(key)
                try check(ticket)
                guard let supplied,supplied.count==256*256*3 else {throw Issue.missing(key)}
                bytes=supplied
            }
            remember(bytes,key)
            if key.layer == .elevation {
                heights[.init(x:key.address.x,y:key.address.y)]=TerrariumTile(rgb:Array(bytes),stride:3)
            } else {image[key.address]=bytes}
        }
        guard let sampler=EarthElevation(zoom:level.dem,tiles:heights),
              let mesh=GroundMesh(count:grid,spacing:spacing,origin:origin,minimumSpacing:3,sample:{sampler.height(world:$0,anchor:anchor)})
        else {throw Issue.uncovered}
        var rgba=[UInt8]();rgba.reserveCapacity(grid*grid*4)
        for y in 0..<grid {for x in 0..<grid {
            let p=origin+SIMD2(Double(x),Double(y))*spacing
            guard let coord=anchor.tileFraction(world:p,zoom:level.color),
                  let color=Self.color(coord,zoom:level.color,tiles:image) else {throw Issue.uncovered}
            rgba += [color.x,color.y,color.z,255]
        }}
        let (painted,buildings)=try overlay?(anchor,mesh,rgba) ?? (rgba,[])
        guard painted.count==rgba.count else {throw Issue.invalid}
        let snapshot=Snapshot(mesh:mesh,rgba:painted,buildings:buildings,level:level,generation:ticket)
        let sealed=retainOpeningRGB && fixed && alpineDetail==nil && overlay==nil && buildings.isEmpty &&
            image.count<=24 && !image.isEmpty ? OpeningRGB(owner:ObjectIdentifier(self),anchor:anchor,
                                                           snapshot:snapshot,tiles:image):nil
        return (snapshot,sealed)
    }
    private static let linear=(0...255).map { k -> Double in
        let s=Double(k)/255
        return s<=0.04045 ? s/12.92 : pow((s+0.055)/1.055,2.4)
    }
    static func color(_ t:SIMD2<Double>,zoom:Int,tiles:[TerrainStream.Address:Data])->SIMD3<UInt8>? {
        let n=1<<zoom,w=n*256
        let px=t.x.truncatingRemainder(dividingBy:Double(n))*256-0.5,py=t.y*256-0.5
        guard px.isFinite,(0...Double(w-1)).contains(py) else {return nil}
        let x=Int(floor(px)),y=Int(floor(py)),fx=px-Double(x),fy=py-Double(y)
        func at(_ x:Int,_ y:Int)->SIMD3<Double>? {
            let i=(x%w+w)%w
            guard let v=tiles[.init(zoom:zoom,x:i/256,y:y/256)] else {return nil}
            let p=((y%256)*256+i%256)*3
            return SIMD3(linear[Int(v[p])],linear[Int(v[p+1])],linear[Int(v[p+2])])
        }
        let nx=fx==0 ? x : x+1,ny=fy==0 ? y : y+1
        guard let a=at(x,y),let b=at(nx,y),let c=at(x,ny),let d=at(nx,ny) else {return nil}
        let top=a+(b-a)*fx,bot=c+(d-c)*fx,out=top+(bot-top)*fy
        func channel(_ v:Double)->UInt8 {
            let s=v<=0.0031308 ? v*12.92 : 1.055*pow(v,1/2.4)-0.055
            return UInt8(max(0,min(255,(s*255).rounded())))
        }
        return SIMD3(channel(out.x),channel(out.y),channel(out.z))
    }
}

public enum SurfaceDetail {
    public struct Profile:Equatable,Sendable { public let window,bias,recenter,zoom:Int }
    public static func profile(altitude:Double,frameWidth:Double = .infinity)->Profile {
        switch frameWidth {
        case ...520: return Profile(window:920,bias:0,recenter:128,zoom:19)
        case ...1070: return Profile(window:1860,bias:0,recenter:260,zoom:18)
        case ...2120: return Profile(window:3850,bias:0,recenter:510,zoom:17)
        case ...3970: return Profile(window:6650,bias:0,recenter:835,zoom:17)
        default:
            return altitude<=4500 ? Profile(window:9200,bias:4200,recenter:1300,zoom:16)
                : altitude<=6500 ? Profile(window:14000,bias:6000,recenter:1900,zoom:15)
                : Profile(window:28000,bias:11000,recenter:3500,zoom:14)
        }
    }
}

/// Continuous interpolation is valid only when grid points mean the same
/// world positions. A recentered footprint is a different placement.
public struct SurfaceTransition:Sendable {
    public let from,to:SurfaceStream.Snapshot
    public init?(from:SurfaceStream.Snapshot,to:SurfaceStream.Snapshot) {
        guard from.mesh.origin==to.mesh.origin,from.mesh.spacing==to.mesh.spacing,
              from.mesh.count==to.mesh.count else {return nil}
        self.from=from;self.to=to
    }
    public static func reproject(from old:SurfaceStream.Snapshot,to new:SurfaceStream.Snapshot)->Self? {
        let a=old.mesh,b=new.mesh
        guard a.spacing==b.spacing,a.count==b.count else {return nil}
        if a.origin==b.origin {return Self(from:old,to:new)}
        let offset=(b.origin-a.origin)/b.spacing
        guard abs(offset.x)<Double(b.count),abs(offset.y)<Double(b.count),
              abs(offset.x-offset.x.rounded())<1e-6,abs(offset.y-offset.y.rounded())<1e-6,
              let mesh=GroundMesh(count:b.count,spacing:b.spacing,origin:b.origin,sample:{ a.height(at:$0) ?? b.height(at:$0) })
        else {return nil}
        let ox=Int(offset.x.rounded()),oy=Int(offset.y.rounded())
        var rgba=new.rgba
        for y in 0..<b.count {for x in 0..<b.count {
            guard (0..<a.count).contains(x+ox),(0..<a.count).contains(y+oy) else {continue}
            let src=((y+oy)*a.count+x+ox)*4,dst=(y*b.count+x)*4
            for channel in 0..<4 {rgba[dst+channel]=old.rgba[src+channel]}
        }}
        let aligned=SurfaceStream.Snapshot(mesh:mesh,rgba:rgba,level:old.level,generation:old.generation)
        return Self(from:aligned,to:new)
    }
    public static func weight(_ seconds:Double)->Double {
        let x=max(0,min(1,seconds/0.45))
        return x*x*(3-2*x)
    }
    public func height(at point:SIMD2<Double>,elapsed:Double)->Double? {
        guard let a=from.mesh.height(at:point),let b=to.mesh.height(at:point) else {return nil}
        return a+(b-a)*Self.weight(elapsed)
    }
}

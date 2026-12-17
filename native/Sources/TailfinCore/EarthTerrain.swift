// Swift port of the geographic projection and Terrarium decode in Felix Yang's MIT Tailfin.
import Foundation

public struct GeoAnchor: Sendable, Equatable {
    public let center: SIMD2<Double>
    private let origin: SIMD2<Double>
    private let normalizedPerMeter: Double

    public init?(latitude: Double, longitude: Double, center: SIMD2<Double> = .zero) {
        guard latitude.isFinite, longitude.isFinite, center.x.isFinite, center.y.isFinite else { return nil }
        let maxLatitude = 85.05112878
        let radians = min(maxLatitude, max(-maxLatitude, latitude)) * (.pi / 180)
        let residue = (longitude + 180).truncatingRemainder(dividingBy: 360)
        let wrapped = (residue + 360).truncatingRemainder(dividingBy: 360) - 180
        let lon = wrapped == -180 && longitude > 0 ? 180 : wrapped
        origin = SIMD2((lon + 180) / 360, (1 - log(tan(radians) + 1 / cos(radians)) / .pi) * 0.5)
        normalizedPerMeter = 1 / (40_075_016.685_578_49 * cos(radians))
        self.center = center
    }

    /// The original browser's transform for the pinned stock Alpine atlas.
    /// JavaScript and system libm round cos/log differently by an ulp here.
    /// Keep those source coefficients bit-locked only on the dense export
    /// path, without changing any live charts or local ordinary sampling.
    public static let originalAlpineAtlas=GeoAnchor(
        atlasOrigin:SIMD2(Double(bitPattern:0x3fe0_b596_de8c_a11c),Double(bitPattern:0x3fd6_9e99_bd40_82c5)),
        atlasScale:Double(bitPattern:0x3e63_7d93_fa63_3594))

    private init(atlasOrigin:SIMD2<Double>,atlasScale:Double) {
        center = .zero;origin=atlasOrigin;normalizedPerMeter=atlasScale
    }

    /// Prepare the local-Mercator affine basis. Deliberately refuses polar
    /// extrapolation; the supplied raster does not supply those regions.
    public func rebase(at point:SIMD2<Double>)->TerrainOriginRebase? {
        let offset=point-center
        guard hypot(offset.x,offset.y)>30_000,
              let coordinates=coordinates(at:point),abs(coordinates.x)<=85,
              let oldOrigin=coordinatesAtCenter,abs(oldOrigin.x)<=85,
              let target=GeoAnchor(latitude:coordinates.x,longitude:coordinates.y)
        else {return nil}
        let scale=normalizedPerMeter/target.normalizedPerMeter
        guard scale.isFinite,scale>0 else {return nil}
        return TerrainOriginRebase(anchor:target,origin:point,latLon:coordinates,scale:scale)
    }

    private var coordinatesAtCenter:SIMD2<Double>? {coordinates(at:center)}

    private static let webMercatorLimit=85.05112878
    private static let metersPerDegree=40_075_016.685_578_49/360

    // Original's pre-rebase Mercator chart extrapolates linearly past its
    // final raster row. It is not the separate polar tangent chart.
    public func originalPolarContinuation(latitude:Double,longitude:Double)->SIMD2<Double>? {
        guard (-90...90).contains(latitude),(-180...180).contains(longitude) else {return nil}
        let limit=Self.webMercatorLimit
        if abs(latitude)<=limit {return world(latitude:latitude,longitude:longitude)}
        let clipped=min(limit,max(-limit,latitude))
        guard let edge=world(latitude:clipped,longitude:longitude) else {return nil}
        let normY=latitude>0 ? 0.0:1.0
        return SIMD2(edge.x,center.y+(normY-origin.y)/normalizedPerMeter+(clipped-latitude)*Self.metersPerDegree)
    }

    public func originalPolarContinuation(at world:SIMD2<Double>)->SIMD2<Double>? {
        guard let normalized=tileFraction(world:world,zoom:0),
              normalized.x.isFinite,normalized.y.isFinite else {return nil}
        let rawLongitude=normalized.x*360-180
        guard rawLongitude.isFinite else {return nil}
        let residue=(rawLongitude+180).truncatingRemainder(dividingBy:360)
        let wrapped=(residue+360).truncatingRemainder(dividingBy:360)-180
        let longitude=wrapped == -180 && rawLongitude>0 ? 180:wrapped
        let latitude:Double
        if (0...1).contains(normalized.y) {
            latitude=atan(sinh(Double.pi*(1-2*normalized.y)))*180 / .pi
        } else {
            let north=normalized.y<0
            let meters=(north ? -normalized.y:normalized.y-1)/normalizedPerMeter
            latitude=(north ? 1.0 : -1.0)*(Self.webMercatorLimit+meters/Self.metersPerDegree)
        }
        // Refuse to move through the pole on an unrecentered planar chart.
        guard (-90...90).contains(latitude) else {return nil}
        return SIMD2(latitude,longitude)
    }

    /// Place a WGS84 point on the shortest wrapped side of this terrain anchor.
    /// Local Terrarium packs cannot synthesize elevation outside Mercator.
    public func world(latitude:Double,longitude:Double)->SIMD2<Double>? {
        guard (-85.05112878...85.05112878).contains(latitude),(-180...180).contains(longitude),
              let destination=GeoAnchor(latitude:latitude,longitude:longitude) else {return nil}
        var d=destination.origin-origin
        if d.x>0.5 {d.x-=1}
        if d.x < -0.5 {d.x+=1}
        return center+d/normalizedPerMeter
    }

    public func coordinates(at world:SIMD2<Double>)->SIMD2<Double>? {
        let p=origin+(world-center)*normalizedPerMeter
        guard p.x.isFinite,(0...1).contains(p.y) else {return nil}
        let y=atan(sinh(Double.pi*(1-2*p.y)))*180 / .pi
        let t=p.x.truncatingRemainder(dividingBy:1)
        let x=(t<0 ? t+1 : t)*360-180
        return SIMD2(y,x)
    }

    public func tileFraction(world: SIMD2<Double>, zoom: Int) -> SIMD2<Double>? {
        guard (0...22).contains(zoom), world.x.isFinite, world.y.isFinite else { return nil }
        return (origin + (world - center) * normalizedPerMeter) * Double(1 << zoom)
    }

    fileprivate func originalAtlasStep(metres:Double,zoom:Int)->Double? {
        guard metres.isFinite,metres>0,(0...22).contains(zoom) else {return nil}
        return metres*normalizedPerMeter*Double(1<<zoom)
    }

    public func worldBounds(tileX: Int, tileY: Int, zoom: Int) -> (min: SIMD2<Double>, max: SIMD2<Double>)? {
        guard (0...22).contains(zoom) else { return nil }
        let n = 1 << zoom
        guard (0..<n).contains(tileY), tileX > Int.min, tileX < Int.max else { return nil }
        let scale = 1 / Double(n)
        let metres = 1 / normalizedPerMeter
        return (center + (SIMD2(Double(tileX),Double(tileY))*scale-origin)*metres,
                center + (SIMD2(Double(tileX+1),Double(tileY+1))*scale-origin)*metres)
    }
}

public struct TerrariumTile: Sendable {
    public static let width = 256
    private let heights: [Float]

    // Accepts decoded, unpremultiplied RGB values untouched by colour management.
    public init?(rgb: [UInt8], stride: Int) {
        guard (stride == 3 || stride == 4), rgb.count == Self.width * Self.width * stride else { return nil }
        if stride == 4 && Swift.stride(from:3,to:rgb.count,by:4).contains(where:{ rgb[$0] != 255 }) { return nil }
        heights = Swift.stride(from:0,to:rgb.count,by:stride).map { i in
            Float(rgb[i]) * 256 + Float(rgb[i+1]) + Float(rgb[i+2]) / 256 - 32768
        }
    }

    public subscript(x: Int, y: Int) -> Float {
        precondition((0..<Self.width).contains(x) && (0..<Self.width).contains(y))
        return heights[y * Self.width + x]
    }
}

public struct EarthElevation: Sendable {
    public struct Key: Hashable, Sendable {
        public let x, y: Int
        public init(x: Int,y: Int) { (self.x,self.y) = (x,y) }
    }
    public let zoom: Int
    private let tiles: [Key:TerrariumTile]

    public init?(zoom: Int, tiles: [Key:TerrariumTile]) {
        guard (0...22).contains(zoom) else { return nil }
        let n = 1 << zoom
        guard tiles.keys.allSatisfy({ (0..<n).contains($0.x) && (0..<n).contains($0.y) }) else { return nil }
        self.zoom = zoom
        self.tiles = tiles
    }

    public func height(world: SIMD2<Double>, anchor: GeoAnchor) -> Double? {
        guard let t=anchor.tileFraction(world:world,zoom:zoom) else { return nil }
        return height(fraction:t,clampPolarAperture:false)
    }

    public enum AtlasIssue:Error {case incomplete}

    /// Pinned createDemGridSampler on a wholly present, nonpolar top layer.
    /// This is the unpacked physical input, before the packed GPU shelf
    /// transform. It never substitutes an unverified parent or procedural pixel.
    public func completeOriginalAtlas(anchor:GeoAnchor,origin:SIMD2<Double>,span:Double,side:Int)throws->[Float] {
        guard (2...1536).contains(side),(2...220_001).contains(span),
              let start=anchor.tileFraction(world:origin,zoom:zoom),
              let step=anchor.originalAtlasStep(metres:span/Double(side-1),zoom:zoom)
        else {throw AtlasIssue.incomplete}
        return try sampleOriginalGrid(start:start,step:step,side:side)
    }

    private func sampleOriginalGrid(start:SIMD2<Double>,step:Double,side:Int)throws->[Float] {
        let n=1<<zoom,w=TerrariumTile.width
        let end=start+SIMD2(repeating:Double(side-1)*step)
        guard step.isFinite,step>0,start.x>=0,start.y>=0,end.x<Double(n),end.y<Double(n)
        else {throw AtlasIssue.incomplete}
        var columns=[(tile:Int,pixel:Int,mix:Double)]()
        func axis(_ coordinate:Double)->(tile:Int,pixel:Int,mix:Double) {
            let tile=Int(floor(coordinate)),f=(coordinate-Double(tile))*Double(w)-0.5
            let pixel=Int(floor(f))
            return (tile,pixel,f-Double(pixel))
        }
        for x in 0..<side {columns.append(axis(start.x+Double(x)*step))}
        var values=[Float](repeating:0,count:side*side)
        for y in 0..<side {
            if y%16==0 {try Task.checkCancellation()}
            let row=axis(start.y+Double(y)*step)
            var lastX = -1
            var center:TerrariumTile?
            for x in 0..<side {
                let c=columns[x],z=row
                if c.tile != lastX {center=tiles[Key(x:c.tile,y:z.tile)];lastX=c.tile}
                guard let center else {throw AtlasIssue.incomplete}
                let u=c.pixel,v=z.pixel
                func tap(_ px:Int,_ py:Int)throws->Double {
                    let dx=px<0 ? -1:px>=w ? 1:0,dy=py<0 ? -1:py>=w ? 1:0
                    if dx==0,dy==0 {return Double(center[px,py])}
                    guard let adjacent=tiles[Key(x:(c.tile+dx+n)%n,y:z.tile+dy)] else {throw AtlasIssue.incomplete}
                    return Double(adjacent[px-dx*w,py-dy*w])
                }
                let a=try tap(u,v),b=try tap(u+1,v),c0=try tap(u,v+1),d=try tap(u+1,v+1)
                let top=a+(b-a)*c.mix,bottom=c0+(d-c0)*c.mix
                values[y*side+x]=Float(max(-450,min(9200,top+(bottom-top)*z.mix)))
            }
        }
        return values
    }

    /// Inside the domain, the original bilinear sampler clamps only the
    /// half-texel apron lacking a row. Beyond the outer tile edge it uses
    /// a different analytic source, selected by the streaming coordinator.
    func height(fraction t:SIMD2<Double>,clampPolarAperture:Bool)->Double? {
        let n=1<<zoom,pixels=n*TerrariumTile.width
        guard t.x.isFinite,t.y.isFinite else { return nil }
        let wrappedX=t.x.truncatingRemainder(dividingBy:Double(n))
        let rawX=wrappedX*Double(TerrariumTile.width)-0.5
        let w=TerrariumTile.width,rawY=t.y*Double(w)-0.5
        if clampPolarAperture {
            guard t.y>=0,t.y<Double(n) else { return nil }
        } else {
            guard rawY>=0,rawY<=Double(pixels-1) else { return nil }
        }
        let ix=Int(floor(rawX)),iy=Int(floor(rawY))
        let fx=rawX-Double(ix),fy=rawY-Double(iy)
        func sample(_ x:Int,_ y:Int)->Double? {
            if !(0..<pixels).contains(y) {
                guard clampPolarAperture else {return nil}
                // samplePixel falls back to its center tile when the row
                // does not exist. At a dateline corner this clamps X too,
                // not the corresponding column of a different tile.
                let centerX=Int(floor(wrappedX)),centerY=Int(floor(t.y))
                let key=Key(x:(centerX%n+n)%n,y:centerY)
                let localX=min(w-1,max(0,x-centerX*w)),localY=min(w-1,max(0,y-centerY*w))
                return tiles[key].map {Double($0[localX,localY])}
            }
            let wrapped=(x%pixels+pixels)%pixels
            return tiles[Key(x:wrapped/w,y:y/w)].map {Double($0[wrapped%w,y%w])}
        }
        guard let a=sample(ix,iy), let b=sample(fx == 0 ? ix : ix+1,iy),
              let c=sample(ix,fy == 0 ? iy : iy+1),
              let d=sample(fx == 0 ? ix : ix+1,fy == 0 ? iy : iy+1) else { return nil }
        let top=a+(b-a)*fx, bottom=c+(d-c)*fx
        return top+(bottom-top)*fy
    }
}

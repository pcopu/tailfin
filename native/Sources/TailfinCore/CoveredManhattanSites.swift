import Foundation

/// Source fixed Midtown and Lower Manhattan replacements already expanded by
/// CityLandmark's pinned recipes. Cuts do not acquire any new provider assets.
public enum CoveredManhattanSites {
    private static let models:[CityLandmark]=[.empire,.oneWorld]
    public struct Site:Sendable {
        public let model:CityLandmark,position:SIMD2<Double>
        public var id:String {model.rawValue}
    }
    public static func active(anchor:GeoAnchor,focus:SIMD2<Double>)->[Site] {
        guard focus.x.isFinite,focus.y.isFinite,let start=anchor.coordinates(at:anchor.center) else {return []}
        return models.compactMap { model in
            let loc=model.coordinates
            guard abs(loc.x-start.x)<=0.5,let point=anchor.world(latitude:loc.x,longitude:loc.y),
                  hypot(point.x-anchor.center.x,point.y-anchor.center.y)<53_000,
                  hypot(point.x-focus.x,point.y-focus.y)<20_000 else {return nil}
            return Site(model:model,position:point)
        }
    }

    /// Use tileSites' tile-corner latitude/longitude, not the flight chart's
    /// latitude. Candidate midpoint and the radius are in the source tile
    /// function's metre coordinates.
    public struct Exclusion {
        public let point:SIMD2<Double>,radius:Double
    }
    public static func footprintExclusions(tile:CaptureAncillaryPlan.City,sites:[Site])->[Exclusion] {
        let key=tile.key.split(separator:"/").compactMap{Int($0)}
        guard !sites.isEmpty,key.count==3,key[0]==14 else {return []}
        let latitude=atan(sinh(.pi*(1-2*Double(key[2])/16_384)))*180 / .pi
        guard let zero=GeoAnchor(latitude:latitude,longitude:Double(key[1])/16_384*360-180) else {return []}
        return sites.compactMap { site in
            let loc=site.model.coordinates
            guard abs(loc.x-latitude)<=0.5,let point=zero.world(latitude:loc.x,longitude:loc.y),
                  hypot(point.x,point.y)<tile.meters*1.7 else {return nil}
            return Exclusion(point:point,radius:site.model.exclusionRadius)
        }
    }
    public static func excludes(_ shape:VectorSurfaceTile.Shape,metres:Double,circles:[Exclusion])->Bool {
        guard !circles.isEmpty,let extent=shape.sourceBuildingExtent,extent>0 else {return false}
        var lo=SIMD2<Double>(repeating:.infinity),hi=SIMD2<Double>(repeating:-.infinity)
        for ring in shape.points {for p in ring {
            let x=(p.x*extent).rounded(),z=(p.y*extent).rounded()
            lo=SIMD2(min(lo.x,x),min(lo.y,z));hi=SIMD2(max(hi.x,x),max(hi.y,z))
        }}
        guard lo.x.isFinite,lo.y.isFinite,hi.x.isFinite,hi.y.isFinite else {return false}
        let midpoint=(lo+hi)*0.5*metres/extent
        return circles.contains { c in hypot(c.point.x-midpoint.x,c.point.y-midpoint.y)<c.radius }
    }
}

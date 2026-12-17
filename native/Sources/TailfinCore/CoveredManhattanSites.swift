import Foundation

/// Source fixed authored towers and bridges already expanded by the checked
/// skyline recipes. Cuts do not acquire provider assets.
public enum CoveredManhattanSites {
    public enum Model:String,CaseIterable,Sendable {
        // Keep the stock relative order for overlapping footprint exclusions.
        case towerBridge,brooklyn,empire,gate,oneWorld,harbour
        public var isBridge:Bool {
            switch self {
            case .towerBridge,.brooklyn,.gate,.harbour: true
            case .empire,.oneWorld: false
            }
        }
        public var coordinates:SIMD2<Double> {
            switch self {
            case .towerBridge: BridgeLandmark.towerBridge.placement.coordinates
            case .brooklyn: BrooklynBridgeMesh.location
            case .gate: BridgeLandmark.gate.placement.coordinates
            case .harbour: BridgeLandmark.harbour.placement.coordinates
            case .empire: CityLandmark.empire.coordinates
            case .oneWorld: CityLandmark.oneWorld.coordinates
            }
        }
        public var exclusionRadius:Double {
            switch self {
            case .towerBridge: 57
            case .brooklyn: 42
            case .gate: 0
            case .harbour: 316
            case .empire: CityLandmark.empire.exclusionRadius
            case .oneWorld: CityLandmark.oneWorld.exclusionRadius
            }
        }
        public func localMesh()->[VectorBuildingMesh.Vertex] {
            switch self {
            case .towerBridge: BridgeLandmark.towerBridge.mesh()
            case .brooklyn: BrooklynBridgeMesh.make()
            case .gate: BridgeLandmark.gate.mesh()
            case .harbour: BridgeLandmark.harbour.mesh()
            case .empire: CityLandmark.empire.localMesh()
            case .oneWorld: CityLandmark.oneWorld.localMesh()
            }
        }
    }
    public struct Site:Sendable {
        public let model:Model,position:SIMD2<Double>
        public var id:String {model.rawValue}
    }
    public static func active(anchor:GeoAnchor,focus:SIMD2<Double>,towers:Bool=true,brooklyn:Bool=false,allBridges:Bool=false)->[Site] {
        guard focus.x.isFinite,focus.y.isFinite,let start=anchor.coordinates(at:anchor.center) else {return []}
        return Model.allCases.compactMap { model in
            let requested = model.isBridge ? (allBridges || (model == .brooklyn && brooklyn)) : towers
            guard requested else {return nil}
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
        public let point:SIMD2<Double>,radius:Double,id:String
    }
    public static func footprintExclusions(tile:CaptureAncillaryPlan.City,sites:[Site])->[Exclusion] {
        let key=tile.key.split(separator:"/").compactMap{Int($0)}
        guard !sites.isEmpty,key.count==3,key[0]==14 else {return []}
        let latitude=atan(sinh(.pi*(1-2*Double(key[2])/16_384)))*180 / .pi
        guard let zero=GeoAnchor(latitude:latitude,longitude:Double(key[1])/16_384*360-180) else {return []}
        return sites.compactMap { site in
            let loc=site.model.coordinates
            guard site.model.exclusionRadius>0,abs(loc.x-latitude)<=0.5,let point=zero.world(latitude:loc.x,longitude:loc.y),
                  hypot(point.x,point.y)<tile.meters*1.7 else {return nil}
            return Exclusion(point:point,radius:site.model.exclusionRadius,id:site.id)
        }
    }
    public static func excludedSite(_ shape:VectorSurfaceTile.Shape,metres:Double,circles:[Exclusion])->String? {
        guard !circles.isEmpty,let extent=shape.sourceBuildingExtent,extent>0 else {return nil}
        var lo=SIMD2<Double>(repeating:.infinity),hi=SIMD2<Double>(repeating:-.infinity)
        for ring in shape.points {for p in ring {
            let x=(p.x*extent).rounded(),z=(p.y*extent).rounded()
            lo=SIMD2(min(lo.x,x),min(lo.y,z));hi=SIMD2(max(hi.x,x),max(hi.y,z))
        }}
        guard lo.x.isFinite,lo.y.isFinite,hi.x.isFinite,hi.y.isFinite else {return nil}
        let midpoint=(lo+hi)*0.5*metres/extent
        return circles.first { c in hypot(c.point.x-midpoint.x,c.point.y-midpoint.y)<c.radius }?.id
    }
}

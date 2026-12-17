// Pinned original new-flight recipe, not a bundled or invented Swiss map.
import Foundation
import TailfinCore

struct SourceAlpineEntry:Sendable {
    enum Issue:LocalizedError {
        case localCoverage
        var errorDescription:String? {
            "Original Alpine entry requires the source Swiss chart and three complete local RGB/DEM windows covering the startup and eight-waypoint tour."
        }
    }

    static let reference=FlightRegion.swissAlps.reference
    static let start=FlightRegion.swissAlps.spawn
    static let yaw=FlightRegion.swissAlps.yaw
    static let altitude=7000.0
    static let sun=SIMD2<Double>(12,318)
    static let coverage=0.51
    static let landmark=SIMD2<Double>(-1320,4820)
    static let landmarkHeight=4158.0,landmarkFOV=42.0
    static let destination="jungfrau-swiss-alps",label="Jungfrau"

    struct Window:Sendable {
        let center:SIMD2<Double>,snap,span:Double
    }
    // atlas-streamer.ts: default region's aircraft and forward-biased
    // source-aligned far and middle slots plus 7000m's wide detail profile.
    static var windows:[Window] {
        let forward=SIMD2(-sin(yaw),-cos(yaw)),profile=SurfaceDetail.profile(altitude:altitude)
        return [(0.0,6000.0,220000.0),(9000,1500,64000),
                (Double(profile.bias),500,Double(profile.window))].map { bias,step,span in
            let p=start+forward*bias
            return Window(center:SIMD2(floor(p.x/step+0.5),floor(p.y/step+0.5))*step,snap:step,span:span)
        }
    }

    static func admits(_ anchor:GeoAnchor)->Bool {
        guard anchor.center == .zero,let geo=anchor.coordinates(at:.zero) else {return false}
        return abs(geo.x-reference.x)<1e-9 && abs(geo.y-reference.y)<1e-9
    }

    let flight:FixedWing
    init(anchor:GeoAnchor,rings:TerrainCascade)throws {
        guard Self.admits(anchor),let middle=rings.mid,let detail=rings.detail,
              [rings.far,middle,detail].allSatisfy({$0.opacity==1}),
              detail.contains(Self.start),detail.contains(Self.landmark),
              let h=rings.flightHeight(at:Self.start),h.isFinite,
              (ScenicRoute.alpine.map(\.point)+[Self.start,Self.landmark]).allSatisfy({
                  rings.flightHeight(at:$0) != nil
              })
        else {throw Issue.localCoverage}
        let plan=Self.windows
        for (ring,window) in zip([rings.far,middle,detail],plan) {
            let center=ring.mesh.origin+SIMD2(repeating:ring.span/2)
            guard abs(ring.span-window.span)<1e-7,hypot(center.x-window.center.x,center.y-window.center.y)<1e-7
            else {throw Issue.localCoverage}
        }
        flight=FixedWing.departure(tuning:FlightAirframe.light.tuning,point:Self.start,yaw:Self.yaw,
                                   altitude:Self.altitude,waypoints:ScenicRoute.alpine,
                                   elevation:{rings.flightHeight(at:$0) ?? 0},
                                   regionalMax:{rings.flightMaximum(at:$0,radius:$1)})
        guard flight.position.y.isFinite,flight.position.y>max(0,h) else {throw Issue.localCoverage}
    }

    static func weatherPhase(_ arrival:LiveCloudCoordinates.Arrival)->LiveCloudCoordinates? {
        let style=Weather.goldenCumulus.style
        return LiveCloudCoordinates(location:reference,local:start,renderOrigin:.zero,
                                    weatherWind:SIMD2(style.windX,style.windZ),arrival:arrival,preserveSourceChart:true)
    }
}

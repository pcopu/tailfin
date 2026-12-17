// Pinned original new-flight recipe, not a bundled or invented Swiss map.
import Foundation
import TailfinCore

struct SourceAlpineEntry:Sendable {
    enum Issue:LocalizedError {
        case localCoverage,incompleteSourceTiles
        var errorDescription:String? {
            switch self {
            case .localCoverage:
                "Original Alpine entry requires the source Swiss chart and three complete local RGB/DEM windows covering the startup and eight-waypoint tour."
            case .incompleteSourceTiles:
                "The exact-local Alpine option needs all highest-tier local DEM/RGB files at the pinned startup centers. Check --plan-alpine-source before launching."
            }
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

    /// create-flight.ts submits one simulation tick before the first
    /// presentation. Reset settles weather but does not repeat this tick.
    struct OpeningStep:Sendable {
        static let seconds=1.0/60.0
        private(set) var pending:Bool
        init(initial:Bool=false) {pending=initial}
        mutating func take(paused:Bool,covered:Bool)->Double? {
            guard pending,!paused,covered else {return nil}
            pending=false
            return Self.seconds
        }
    }

    static func covers(_ flight:FixedWing,seconds:Double,rings:TerrainCascade?)->Bool {
        guard let rings else {return false}
        let point=SIMD2(flight.position.x,flight.position.z)
        let travel=SIMD2(flight.velocity.x,flight.velocity.z)
        return rings.flightHeight(at:point) != nil &&
            rings.flightHeight(at:point+travel*max(0.1,seconds)) != nil
    }

    /// The source actor probes CPU moisture before atmosphere.update, not
    /// the visible field's alpha after wind has moved for the current tick.
    static func openingDensity(at position:SIMD3<Double>,weather:Weather,raw:Double,visible:Bool,
                               offset:SIMD2<Double>,hero:SIMD2<Double>,field:CloudField,moisture:CloudMoisture)->Double {
        let style=weather.style
        let enabled=visible && weather != .skyClear && raw>0.005
        let coverage=enabled ? min(0.98,max(0.06,raw*style.coverageScale+style.coverageBias)):0
        // Initial uniforms use the preset strength, before live slider easing.
        return field.flightDensity(at:position+SIMD3(offset.x,0,offset.y),enabled:enabled,style:style,
                                  coverage:coverage,hero:hero,heroStrength:style.heroClearance,moisture:moisture)
    }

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

    /// Source atmosphere options may use the named chart only with the complete
    /// initial pair that owns flight, not an arbitrary local or partial scene.
    static func admitsLivePhase(entry:Self?,rings:TerrainCascade?,surface:SurfaceStream.Snapshot?,
                                   sealed:Bool,clipmap:Bool)->Bool {
        guard entry != nil,sealed,clipmap,let rings,let surface,
              let middle=rings.mid,let detail=rings.detail,middle.opacity==1,detail.opacity==1
        else {return false}
        let far=rings.far.surface
        return surface.level==far.level && surface.generation==far.generation &&
            surface.mesh.origin==far.mesh.origin && surface.mesh.spacing==far.mesh.spacing &&
            surface.mesh.count==far.mesh.count && surface.mesh.heights==far.mesh.heights && surface.rgba==far.rgba
    }

    /// The source queues geographic windows after the flight tick, using
    /// the current optical direction (including its steep-view clamp).
    /// The caller already mapped position/aim back to the stable source chart.
    static func terrainMovement(at point:SIMD2<Double>,camera:SIMD2<Double>,effectiveAltitude:Double,
                                lens:(SIMD2<Double>,Double)?,latitude:Double?)->RollingTerrainCascade.Movement {
        let divisor=max(0.68,hypot(camera.x,camera.y))
        return .init(position:point,forward:camera/divisor,altitude:effectiveAltitude,
                     width:lens?.1 ?? .infinity,latitude:latitude,survey:lens?.0)
    }

    static func weatherPhase(_ arrival:LiveCloudCoordinates.Arrival)->LiveCloudCoordinates? {
        let style=Weather.goldenCumulus.style
        return LiveCloudCoordinates(location:reference,local:start,renderOrigin:.zero,
                                    weatherWind:SIMD2(style.windX,style.windZ),arrival:arrival,preserveSourceChart:true)
    }
}

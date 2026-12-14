// Route and turn selection ported from Felix Yang's MIT-licensed Tailfin.
import Foundation

public struct ScenicRoute: Sendable {
    public struct Waypoint: Sendable {
        public let name: String
        public let point: SIMD2<Double>
        public init(_ name: String,_ x: Double,_ z: Double) {
            self.name=name
            point=SIMD2(x,z)
        }
    }

    public static let alpine = [
        Waypoint("BRIENZ",0,-13500), Waypoint("INTERLAKEN",-15100,-14200),
        Waypoint("KIENTAL",-20400,800), Waypoint("LOETSCHENTAL",-13000,17500),
        Waypoint("BELLALP",1500,23100), Waypoint("ALETSCH",14100,15600),
        Waypoint("FINSTERAAR",20700,500), Waypoint("ROSENLAUI",14900,-13200)
    ]

    public let waypoints: [Waypoint]
    public private(set) var index=0
    public var current: Waypoint { waypoints[index] }

    public init?(waypoints: [Waypoint], at position: SIMD2<Double>, yaw: Double, startIndex: Int? = nil) {
        guard startIndex.map(waypoints.indices.contains) ?? true, !waypoints.isEmpty,
              waypoints.allSatisfy({ $0.point.x.isFinite && $0.point.y.isFinite }) else { return nil }
        self.waypoints=waypoints
        if let startIndex { index=startIndex }
        else { selectNearest(position:position,yaw:yaw) }
    }

    public mutating func selectNearest(position: SIMD2<Double>, yaw: Double) {
        index=0
        var best=Double.infinity
        let forward=SIMD2(-sin(yaw),-cos(yaw))
        for (i,w) in waypoints.enumerated() {
            let d=w.point-position, distance=hypot(d.x,d.y)
            if distance<1800 { continue }
            let dot=(d.x*forward.x+d.y*forward.y)/max(1,distance)
            let score=distance*(1.48-dot*0.68)
            if score<best { best=score;index=i }
        }
    }

    /// The upstream controller keeps the current aim for this step even
    /// when the radius test advances the waypoint index for the next step.
    public mutating func desiredYaw(position: SIMD2<Double>, speed: Double) -> Double {
        let d=current.point-position
        let radius=speed*speed/(9.80665*tan(24 * .pi/180))
        if hypot(d.x,d.y) < max(2200,radius*0.65) { index=(index+1)%waypoints.count }
        return atan2(-d.x,-d.y)
    }
}

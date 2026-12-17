// Geographic axes from Felix Yang's MIT Tailfin geo-math.ts.
import Foundation

/// The original dedicated polar tangent chart. It is distinct from a
/// Mercator raster chart, even if its latitude extends into the same cap.
public struct PolarChart: Sendable {
    public let origin:SIMD2<Double>
    public var north:Bool {origin.x>0}
    private static let metersPerDegree=40_075_016.685_578_49/360

    public init?(latitude:Double,longitude:Double) {
        guard abs(latitude)>85.05,abs(latitude)<=90,(-180...180).contains(longitude) else {return nil}
        origin=SIMD2(latitude,longitude)
    }

    private static func wrap(_ degrees:Double)->Double {
        let x=((((degrees+180).truncatingRemainder(dividingBy:360))+360).truncatingRemainder(dividingBy:360))-180
        return x == -180 && degrees>0 ? 180:x
    }

    private static func longitudeMeters(latitude:Double)->Double {
        metersPerDegree*max(cos(latitude*(.pi/180)),0.015)
    }

    public func coordinates(at local:SIMD2<Double>)->SIMD2<Double>? {
        guard local.x.isFinite,local.y.isFinite else {return nil}
        let latitude=min(90,max(-90,origin.x-local.y/Self.metersPerDegree))
        let longitude=Self.wrap(origin.y+local.x/Self.longitudeMeters(latitude:latitude))
        return SIMD2(latitude,longitude)
    }

    /// Exact source origin threshold; leaving this analytic cap instead
    /// requires a separately admitted real-world terrain transaction.
    public func rebase(at local:SIMD2<Double>)->Self? {
        guard hypot(local.x,local.y)>30_000,let point=coordinates(at:local),
              let next=Self(latitude:point.x,longitude:point.y),next.north==north else {return nil}
        return next
    }

    public func world(latitude:Double,longitude:Double)->SIMD2<Double>? {
        guard (-90...90).contains(latitude),(-180...180).contains(longitude) else {return nil}
        return SIMD2(Self.wrap(longitude-origin.y)*Self.longitudeMeters(latitude:latitude),
                     (origin.x-latitude)*Self.metersPerDegree)
    }
}

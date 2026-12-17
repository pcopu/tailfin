// The discrete/solar invalidation policy from the pinned original atmosphere
// update. This layer neither resets the sample sequence nor moves the cloud field.
import Foundation

public struct LiveCloudHistoryConditions: Sendable {
    public struct Key: Equatable, Sendable {
        public let aircraft,weather:String
        public let camera:Int
        public let region:String?
        public let cloudActive:Bool
        public let solar:SIMD2<Double>
        public init(aircraft:String,weather:String,camera:Int,region:String?,cloudActive:Bool,solar:SIMD2<Double>) {
            self.aircraft=aircraft;self.weather=weather;self.camera=camera
            self.region=region;self.cloudActive=cloudActive;self.solar=solar
        }
    }
    public struct Change: Equatable, Sendable {
        public let sun,discrete:Bool
        public var resets:Bool {sun || discrete}
    }
    private var previous:Key?
    public init() {}

    /// Baseline observation is not counted as a second reset. The cloud
    /// texture has no valid prior frame yet. An invalid sun is never stored.
    public mutating func accept(_ key:Key)->Change? {
        guard key.solar.x.isFinite,key.solar.y.isFinite else {return nil}
        guard let old=previous else {
            previous=key
            return Change(sun:false,discrete:false)
        }
        let sun=Self.solarReset(from:old.solar,to:key.solar)
        let discrete=old.aircraft != key.aircraft || old.weather != key.weather || old.camera != key.camera ||
            old.region != key.region || old.cloudActive != key.cloudActive
        previous=key
        return Change(sun:sun,discrete:discrete)
    }

    /// Original intentionally compares the wrapped knob values directly.
    /// Crossing 360/0 can invalidate even when the physical angle is close.
    public static func solarReset(from old:SIMD2<Double>,to new:SIMD2<Double>)->Bool {
        abs(old.x-new.x)>=1 || abs(old.y-new.y)>2
    }

    /// The original source rebases a translated history camera. A
    /// Mercator scale change can alter apparent rotation and depth, so do
    /// not claim that its old camera/depth has a pure translation witness.
    public static func translatedWind(_ previous:SIMD2<Double>?,shift:SIMD2<Double>,scale:Double,
                                      resetPending:Bool)->SIMD2<Double>? {
        guard !resetPending,abs(scale-1)<1e-10,shift.x.isFinite,shift.y.isFinite,
              let previous,previous.x.isFinite,previous.y.isFinite else {return nil}
        let shifted=previous+shift
        return shifted.x.isFinite && shifted.y.isFinite ? shifted:nil
    }

    public static func admits(hdr:Bool,sourceClouds:Bool,interactive:Bool)->Bool {
        hdr && sourceClouds && interactive
    }
}

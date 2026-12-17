import Foundation
import TailfinCore

/// Consume the pinned solar discontinuity in a single admitted cloud draw.
struct StrictSolarCloudHistory {
    struct Attempt: Equatable, Sendable {
        let serial: UInt64
        let command: ObjectIdentifier
    }

    private var last: SIMD2<Double>?
    private var retry = false
    private var staged: Attempt?
    var pending: Bool { retry || staged != nil }

    /// Settings may update several times without any drawable. Use consecutive
    /// source updates, not the delta since the last successfully drawn frame.
    @discardableResult mutating func observe(_ angles: SIMD2<Double>) -> Bool {
        guard (-90...90).contains(angles.x), angles.y.isFinite,
              angles.y >= 0, angles.y < 360 else { return false }
        let reset=last.map { LiveCloudHistoryConditions.solarReset(from:$0,to:angles) } ?? false
        retry = retry || reset
        last=angles
        return reset
    }

    mutating func stage(serial:UInt64,command:ObjectIdentifier,strict:Bool,originalClouds:Bool,controlled:Bool,
                        cloudy:Bool,chart:GeoAnchor?,origin:SIMD2<Double>,phase:StrictRenderCloudPhase.CameraPhase?,
                        wind:SIMD2<Double>,hero:SIMD2<Double>,solar:SIMD2<Double>)->Attempt? {
        guard strict,originalClouds,!controlled,cloudy,retry,staged==nil,last==solar,
              let chart,let phase,phase.chart==chart,phase.origin==origin,
              phase.sample.wind==wind,phase.sample.hero==hero else {return nil}
        let attempt=Attempt(serial:serial,command:command)
        staged=attempt
        retry=false
        return attempt
    }

    @discardableResult mutating func finish(_ attempt:Attempt,serial:UInt64,command:ObjectIdentifier,
                                            gpuCompleted:Bool,samePhase:Bool)->Bool {
        guard attempt==staged,attempt.serial==serial,attempt.command==command else {return false}
        staged=nil
        let consumed=gpuCompleted && samePhase
        // A new solar event while this command is in flight stays pending.
        retry = retry || !consumed
        return consumed
    }
}
